"""CLI integration tests of a portable pack; no real user config or desktop."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile

ROOT=Path(__file__).resolve().parents[1]
CLI=ROOT/"linux/scenepack"

class Ecosystem(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory(prefix="scene-ecosystem-test-")
        cls.root=Path(cls.temp.name)
        cls.pack=cls.root/"world.scenepack"
        cls.env=os.environ.copy()
        for key,stem in (("XDG_CONFIG_HOME","config"),("XDG_STATE_HOME","state"),("XDG_CACHE_HOME","cache"),("XDG_DATA_HOME","data")):
            path=cls.root/stem; path.mkdir(mode=0o700); cls.env[key]=str(path)
        cls.run_cli("ecosystem","demo",cls.pack)
    @classmethod
    def tearDownClass(cls): cls.temp.cleanup()

    @classmethod
    def run_cli(cls,*args,fail=False):
        out=subprocess.run([str(CLI),*map(str,args)],env=cls.env,capture_output=True,text=True,timeout=50)
        result=json.loads(out.stdout)
        if fail:
            assert out.returncode!=0 and result.get("error"),(out.stdout,out.stderr)
        else:
            assert out.returncode==0 and not result.get("error"),(out.stdout,out.stderr)
        return result

    def test_01_portable_pack_contract_and_authored_colors(self):
        result=self.run_cli("check",self.pack)
        with zipfile.ZipFile(self.pack) as z:
            m=json.loads(z.read("manifest.json")); authored=json.loads(z.read("apps/palette.json"))
        self.assertEqual(m["format"],"scene.pack/3")
        self.assertIn("bars",m["components"])
        self.assertEqual(set(m["components"]),{"desktop","apps","bars","finder","terminal","chrome","items"})
        plan=self.run_cli("ecosystem","plan",self.pack,"--phase","day")
        self.assertEqual(plan["phase_palette"],authored["light"])
        self.assertEqual(plan["palette_source"],"authored apps/palette.json")
        self.assertEqual(plan["source_sha256"],hashlib.sha256(self.pack.read_bytes()).hexdigest())
        self.assertTrue(all(not list(Path(self.env[key]).iterdir()) for key in ("XDG_CONFIG_HOME","XDG_STATE_HOME","XDG_CACHE_HOME","XDG_DATA_HOME")))

    def test_02_single_import_exports_and_hash_manifest(self):
        out=self.root/"prepared"
        report=self.run_cli("ecosystem","prepare",self.pack,out)
        manifest=json.loads((out/"ecosystem.json").read_text())
        self.assertEqual(report,manifest)
        self.assertEqual((out/"source.scenepack").read_bytes(),self.pack.read_bytes())
        for f,digest in report["generated_files"].items():
            self.assertEqual(hashlib.sha256((out/f).read_bytes()).hexdigest(),digest)
        doc=json.loads((out/"assets/world.json").read_text())
        self.assertEqual(doc["phases"]["day"],report["phase_palette"])
        exported=json.loads((out/"app-themes/palette.json").read_text())
        self.assertEqual(exported["light"],doc["phases"]["day"])
        self.assertEqual(exported["dark"],doc["phases"]["night"])
        self.assertIn(doc["phases"]["day"]["base"][1:],(out/"assets/day.ini").read_text())
        self.assertTrue((out/"assets/bar-art/terminal.png").is_file())
        self.assertTrue((out/"assets/bar-art/terminal-dark.png").is_file())
        self.assertTrue((out/"chrome/theme/manifest.json").is_file())
        self.assertTrue((out/"native").is_dir())
        self.run_cli("ecosystem","prepare",self.pack,out,fail=True)
        self.assertTrue((out/"ecosystem.json").is_file())

    def test_03_hostile_pack_and_symlink_rejected(self):
        bad=self.root/"bad.scenepack"
        with zipfile.ZipFile(self.pack) as original,zipfile.ZipFile(bad,"w") as dest:
            for info in original.infolist(): dest.writestr(info,original.read(info))
            dest.writestr("../attack.sh","echo not allowed")
        self.run_cli("ecosystem","plan",bad,fail=True)
        out=self.root/"failed"
        self.run_cli("ecosystem","prepare",bad,out,fail=True)
        self.assertFalse(out.exists())
        link=self.root/"link.scenepack"; link.symlink_to(self.pack)
        self.run_cli("ecosystem","plan",link,fail=True)

    def test_04_existing_tidal_radio_and_legacy(self):
        old=self.root/"tidal.scenepack"
        self.run_cli("demo",old)
        report=self.run_cli("ecosystem","plan",old)
        self.assertEqual(report["package"]["id"],"tidal-radio")
        self.assertEqual(report["palette_source"],"derived from validated artwork")
        legacy=self.run_cli("ecosystem","plan",ROOT/"examples/orbit.blockskin")
        self.assertTrue(legacy["package"]["id"].startswith("legacy-"))
        self.assertNotEqual(legacy["source_sha256"],legacy["normalized_sha256"])

    def test_05_app_transaction_explicit_and_reversible(self):
        config=Path(self.env["XDG_CONFIG_HOME"])/"kitty"; config.mkdir()
        file=config/"kitty.conf"
        original=b"# keep this comment\nfont_size 13\nforeground #123456\n"
        file.write_bytes(original)
        plan=self.run_cli("ecosystem","plan",self.pack,"--phase","night","--apps","kitty")
        self.assertTrue(plan["apps"]["ready"])
        self.assertEqual(file.read_bytes(),original)
        self.run_cli("ecosystem","apply-apps",self.pack,"--phase","night","--apps","kitty","--expect","0"*64,fail=True)
        self.assertEqual(file.read_bytes(),original)
        applied=self.run_cli("ecosystem","apply-apps",self.pack,"--phase","night","--apps","kitty","--expect",plan["digest"])
        self.assertIn(b"font_size 13",file.read_bytes())
        self.assertIn(plan["phase_palette"]["ink"].encode().lower(),file.read_bytes().lower())
        self.run_cli("apps","undo",applied["transaction"]["id"])
        self.assertEqual(file.read_bytes(),original)

if __name__=="__main__": unittest.main()
