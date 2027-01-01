"""V4 format contract: deterministic builder, loss-explicit projection and hostile inputs."""
import copy
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"pack"))
import skinpack_v4 as v4

BASE = ROOT/"tests/fixtures/Blockwild-Wayfarer.scenepack"

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag+data))

def png(w=32, h=16, pixels=None):
    raw = pixels if pixels is not None else b"".join(b"\0" + bytes((20, 92, 80, 255))*w for _ in range(h))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0)) + chunk(b"IDAT",zlib.compress(raw)) + chunk(b"IEND",b"")

def manifest():
    return {
        "format":v4.FMT, "id":"wayfarer-v4", "name":"Wayfarer Workshop", "version":"1.0.0",
        "base":v4.BASE, "phases":{"dawn":"06:15","day":"08:30","dusk":"18:00","night":"21:00"},
        "components":{
            "dock":{"required":True, "style":{"shape":"pixel","size":56,"layout":"bottom",
                    "colors":{"background":"base","foreground":"ink","border":"accent"}},
                    "assets":{"frame":"assets/rim.png","icon":"assets/rim.png"},
                    "variants":{"night":{"style":{"opacity":0.9,"colors":{"border":"signal"}},"assets":{"frame":"assets/rim-night.png"}}}},
            "notification":{"style":{"shape":"rounded","radius":8,"motion":"subtle"}},
            "greeter":{"assets":{"thumbnail":"assets/rim.png"}},
        },
    }

class SkinPackV4(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.path=Path(self.tmp.name).resolve()
        self.asset=self.path/"rim.png"; self.asset.write_bytes(png())
        self.night=self.path/"night.png"; self.night.write_bytes(png(32,16,b"".join(b"\0"+bytes((145,189,200,255))*32 for _ in range(16))))
        self.sources={v4.BASE:BASE,"assets/rim.png":self.asset,"assets/rim-night.png":self.night}
        self.pack=self.path/"sample.scenepack"
        self.m=v4.build(manifest(),self.sources,self.pack)

    def tearDown(self):
        self.tmp.cleanup()

    def rewrite(self, output, manifest=None, mutate=None, *, raw_manifest=None):
        with zipfile.ZipFile(self.pack) as original,zipfile.ZipFile(output,"w") as dest:
            for info in original.infolist():
                data=original.read(info)
                if info.filename==v4.META:
                    if raw_manifest is not None: data=raw_manifest
                    elif manifest is not None: data=json.dumps(manifest).encode()
                if mutate:
                    result=mutate(info,data)
                    if result is None: continue
                    info,data=result
                dest.writestr(info,data)

    def fail_read(self,bad):
        root=self.path/"rejected"
        root.mkdir(exist_ok=True)
        with self.assertRaises((ValueError,zipfile.BadZipFile)):v4.read(bad,root)
        self.assertFalse(list(root.iterdir()), "invalid source leaks partial output")

    def test_roundtrip_deterministic_and_projection(self):
        other=self.path/"again.scenepack"
        self.assertEqual(v4.build(manifest(),self.sources,other),self.m)
        self.assertEqual(other.read_bytes(),self.pack.read_bytes())
        self.assertEqual(v4.identify(self.pack),v4.FMT)
        self.assertEqual(v4.identify(BASE),"scene.pack/3")
        self.assertEqual(v4.identify(ROOT/"examples/orbit.blockskin"),"legacy.blockskin")
        raw=self.path/"raw";raw.mkdir()
        self.assertEqual(v4.read(self.pack,raw),self.m)
        self.assertEqual((raw/v4.BASE).read_bytes(),BASE.read_bytes())
        self.assertEqual((raw/"assets/rim.png").read_bytes(),self.asset.read_bytes())
        projected=self.path/"old.scenepack"
        report=v4.project(self.pack,projected)
        self.assertTrue(report["lossy"])
        self.assertEqual(report["required_components_lost"],["dock"])
        self.assertEqual(report["lost_components"],["dock","greeter","notification"])
        self.assertEqual(projected.read_bytes(),BASE.read_bytes())
        self.assertEqual(v4.identify(projected),"scene.pack/3")
        with self.assertRaises(ValueError):v4.project(self.pack,projected)

    def test_phase_variants_deep_semantics(self):
        d=v4.resolve_component(self.m,"dock","day")
        n=v4.resolve_component(self.m,"dock","night")
        self.assertEqual(d["style"]["colors"]["border"],"accent")
        self.assertEqual(n["style"]["colors"],{"background":"base","foreground":"ink","border":"signal"})
        self.assertEqual(n["assets"]["frame"],"assets/rim-night.png")
        self.assertEqual(n["assets"]["icon"],"assets/rim.png")
        self.assertIsNone(v4.resolve_component(self.m,"boot","night"))
        self.assertEqual(v4.phase_at(self.m,"00:01"),"night")
        self.assertEqual(v4.phase_at(self.m,"06:15"),"dawn")
        self.assertEqual(v4.phase_at(self.m,"21:00"),"night")
        self.assertEqual(v4.phase_schedule({}),v4.DEFAULT_PHASES)

    def test_strict_fields_and_paths(self):
        for edit in (
            lambda m:m.update(aliases={"assets/rim.png":"base.scenepack"}),
            lambda m:m["components"].update({"arbitrary-component":{}}),
            lambda m:m["components"]["dock"]["style"].update(command="sh evil"),
            lambda m:m["components"]["dock"]["style"].update(size=True),
            lambda m:m["components"]["dock"]["style"].update(opacity=float("inf")),
            lambda m:m["components"]["dock"]["style"]["colors"].update(background="url(https://bad.invalid)"),
            lambda m:m["components"]["dock"]["assets"].update(frame="../evil.png"),
            lambda m:m["components"]["dock"]["assets"].update(frame="/etc/passwd"),
            lambda m:m["components"]["dock"]["assets"].update(frame="assets/good.svg"),
            lambda m:m["components"]["dock"].update(required=1),
            lambda m:m["components"]["dock"]["variants"].update(rain={}),
            lambda m:m["components"]["dock"]["variants"]["night"].update(required=True),
            lambda m:m["phases"].update(day="24:00"),
            lambda m:m["phases"].update(day="05:00"),
        ):
            m=manifest();edit(m)
            with self.assertRaises(ValueError):v4.inventory(m)

    def test_duplicate_key_manifest(self):
        bad=self.path/"duplicate.scenepack"
        m=json.dumps(self.m).encode().replace(b'"format":',b'"format":"scene.pack/4","format":',1)
        self.rewrite(bad,raw_manifest=m)
        self.fail_read(bad)

    def test_duplicate_and_unregistered_members(self):
        for name in ("../escape","assets/../escape.png","/tmp/escape.png","assets/rim.png","assets/new.png"):
            bad=self.path/"duplicate.scenepack"
            self.rewrite(bad)
            with warnings.catch_warnings():
                warnings.simplefilter("ignore")
                with zipfile.ZipFile(bad,"a") as z:z.writestr(name,b"not authorized")
            self.fail_read(bad);bad.unlink()

    def test_symlink_compression_and_corruption(self):
        for kind in ("symlink","compressed","corrupt","remove"):
            bad=self.path/(kind+".scenepack")
            def mutate(info,data):
                if info.filename!="assets/rim.png":return info,data
                if kind=="symlink":info.create_system=3;info.external_attr=0o120777<<16
                elif kind=="compressed":info.compress_type=zipfile.ZIP_DEFLATED
                elif kind=="corrupt":data=data[:-1]+bytes([data[-1]^1])
                else:return None
                return info,data
            self.rewrite(bad,mutate=mutate);self.fail_read(bad)

    def test_local_symlink(self):
        # NTFS file links can require Developer Mode or a privilege that
        # standard accounts lack. ZIP symlinks above are always tested.
        link=self.path/"linked.scenepack"
        try:
            link.symlink_to(self.pack)
        except OSError as exc:
            if sys.platform=='win32' and getattr(exc,'winerror',None)==1314:
                self.skipTest('Current Windows account cannot create a file symlink (1314)')
            raise
        with self.assertRaises(ValueError):v4.identify(link)

    def test_nonmatching_inventory(self):
        bad=self.path/"digest.scenepack"
        m=copy.deepcopy(self.m);m["files"]["assets/rim.png"]["sha256"]="0"*64
        self.rewrite(bad,m);self.fail_read(bad)
        bad.unlink()
        m=copy.deepcopy(self.m);m["files"]["assets/rim.png"]["bytes"]=v4.LIMIT_ASSET+1
        self.rewrite(bad,m);self.fail_read(bad)

    def test_png_content_credentials_are_bounded_opaque_and_preserved(self):
        image = png()
        before, pixels = image[:33], image[33:]
        uuid = bytes.fromhex("6332706100110010800000aa00389b71")
        def credentials(extra=b""):
            return struct.pack(">I4sI4s", 33+len(extra), b"jumb", 25, b"jumd") + uuid + b"\x00" + extra
        payload = credentials()
        box = chunk(b"caBX", payload)
        valid = before + box + pixels
        self.asset.write_bytes(valid)
        dest = self.path/"credentials.scenepack"
        v4.build(manifest(), self.sources, dest)
        with zipfile.ZipFile(dest) as bundle:
            self.assertEqual(bundle.read("assets/rim.png"), valid)
        for body in (payload[:-1], payload.replace(uuid, bytes(16)), payload.replace(b"jumb", b"free"),
                     credentials(bytes(128*1024)), payload[:8]+struct.pack(">I", 99)+payload[12:]):
            self.asset.write_bytes(before+chunk(b"caBX", body)+pixels)
            with self.assertRaises(ValueError):v4._png(self.asset)
        for data in (before+box+box+pixels, image[:-12]+box+image[-12:], before+chunk(b"caBX",payload[:-1])+pixels,
                     before+chunk(b"tEXt", b"not allowed")+pixels, before+box+chunk(b"IDAT",zlib.compress(b"x"))+image[-12:]):
            self.asset.write_bytes(data)
            with self.assertRaises(ValueError):v4._png(self.asset)

    def test_invalid_png_bombs_and_animation(self):
        for data in (png(5000,16),png(32,16,b"x"*400_000),
                     png()[:-12]+chunk(b"acTL",struct.pack(">II",1,0))+png()[-12:],
                     png()+b"trailing"):
            self.asset.write_bytes(data)
            dest=self.path/"broken.scenepack"
            with self.assertRaises(ValueError):v4.build(manifest(),self.sources,dest)
            self.assertFalse(dest.exists())

    def test_nested_invalid_base(self):
        bad_base=self.path/"bad-base.scenepack"
        # A nested v4 is not a compatible legacy package.
        bad_base.write_bytes(self.pack.read_bytes())
        sources=dict(self.sources,**{v4.BASE:bad_base})
        with self.assertRaises(ValueError):v4.build(manifest(),sources,self.path/"nested.scenepack")

    def test_cli(self):
        src=self.path/"source";src.mkdir();(src/"assets").mkdir()
        for key,source in self.sources.items():(src/key).write_bytes(source.read_bytes())
        m=self.path/"manifest.json";m.write_text(json.dumps(manifest()))
        cli=[sys.executable,"-I","-B",str(ROOT/"pack/skinpack_v4.py")]
        p=self.path/"cli.scenepack"
        out=subprocess.run(cli+["build",str(m),str(src),str(p)],capture_output=True,text=True,check=True)
        self.assertEqual(json.loads(out.stdout),self.m)
        out=subprocess.run(cli+["validate",str(p)],capture_output=True,text=True,check=True)
        self.assertEqual(json.loads(out.stdout),self.m)
        out=subprocess.run(cli+["project",str(p),str(self.path/"compat.scenepack")],capture_output=True,text=True,check=True)
        self.assertEqual(json.loads(out.stdout)["required_components_lost"],["dock"])

if __name__=="__main__":unittest.main()
