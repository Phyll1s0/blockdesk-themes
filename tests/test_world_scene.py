import json
import os
from datetime import datetime, timezone
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"pack")); sys.path.insert(0,str(ROOT/"linux"))
import world_scene as scene
import world_session as session
import palette

class Clock(unittest.TestCase):
    def test_boundaries_and_midnight(self):
        for values,phase in [((0,329,1200,1439),"night"),((330,479),"dawn"),((480,1019),"day"),((1020,1199),"dusk")]:
            for minute in values: self.assertEqual(scene.phase_at(minute),phase)
    def test_invalid_times(self):
        for invalid in ("2:00","24:00","10:60","00:00\n","-1:10",None):
            with self.assertRaises(ValueError): scene.parse_time(invalid)
    def test_now_and_override(self):
        now=datetime(2027,1,1,17,30,tzinfo=timezone.utc)
        self.assertEqual(scene.snapshot(now=now),{"mode":"auto","time":"17:30","phase":"dusk"})
        self.assertEqual(scene.snapshot({"mode":"preview","time":"07:00"},now)["phase"],"dawn")
        self.assertEqual(scene.snapshot(now=now.replace(hour=1))["phase"],"night")
        with self.assertRaises(ValueError): scene.snapshot({"mode":"auto","time":"12:00"},now)
    def test_monotonic_not_required(self):
        # Clock jumps/suspend/DST are evaluated from wall time, not elapsed ticks.
        for hour,expected in ((23,"night"),(8,"day"),(17,"dusk"),(6,"dawn")):
            self.assertEqual(scene.snapshot(now=datetime(2027,1,1,hour,tzinfo=timezone.utc))["phase"],expected)

class Material(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=Path(self.tmp.name)
    def tearDown(self): self.tmp.cleanup()
    def test_art_and_native_colors(self):
        from PIL import Image
        doc=scene.materialize(self.path/"assets")
        self.assertEqual(doc["format"],"scene.world/1")
        hashes=[]
        for phase,c in doc["phases"].items():
            path=self.path/"assets"/(phase+".png")
            with Image.open(path) as pic: self.assertEqual(pic.size,(1280,720))
            hashes.append(path.read_bytes())
            for role in ("ink","accent","signal"):
                for background in ("base","surface"):
                    self.assertGreaterEqual(palette.contrast(palette.rgb(c[role]),palette.rgb(c[background])),4.5)
            self.assertIn("[colors]",(self.path/"assets"/(phase+".ini")).read_text())
        self.assertEqual(len(set(hashes)),4)
    def test_no_overwrite_and_atomic_clock(self):
        dest=self.path/"assets"; scene.materialize(dest)
        original=(dest/"world.json").read_bytes()
        with self.assertRaises(FileExistsError): scene.materialize(dest)
        self.assertEqual((dest/"world.json").read_bytes(),original)
        path=self.path/"clock.json"; scene.atomic_json(path,{"mode":"auto"}); scene.atomic_json(path,{"mode":"preview","time":"13:42"})
        self.assertEqual(json.loads(path.read_text())["time"],"13:42")
        self.assertEqual(path.stat().st_mode&0o777,0o600)
    def test_real_pack_entry(self):
        pack=self.path/"tidal.scenepack"
        cmd=[str(ROOT/"linux/scenepack"),"demo",str(pack)]
        result=subprocess.run(cmd,capture_output=True,text=True,check=True)
        self.assertTrue(pack.exists(),result.stdout)
        doc=scene.materialize(self.path/"real",pack)
        self.assertEqual(doc["name"],"潮汐电台")
        self.assertEqual(set(doc["phases"]),set(scene.PHASES))
    def test_config_closed_not_host(self):
        c=scene.world_palette("night")
        config=session.config(self.path,"night",c,"1280x720")
        self.assertIn("xwayland disable",config)
        self.assertIn("bar {",config)
        self.assertIn("id scene",config)
        self.assertIn("client.focused",config)
        self.assertIn("workspace number 1",config)
        self.assertNotIn("include /etc",config)
        self.assertNotIn("sudo",config)
        self.assertNotIn("systemctl",config)
        self.assertNotIn("exec_always",config)
    def test_optional_battery_status(self):
        power=self.path/"power"; power.mkdir()
        self.assertIsNone(session.battery_label(power))
        bat=power/"BAT0"; bat.mkdir()
        (bat/"type").write_text("Battery")
        (bat/"capacity").write_text("87")
        (bat/"status").write_text("Charging")
        self.assertEqual(session.battery_label(power),"BAT 87% +")
        (bat/"capacity").write_text("999")
        self.assertIsNone(session.battery_label(power))
    def test_session_requires_private_path(self):
        unsafe=self.path/"not private"; unsafe.mkdir()
        with self.assertRaises(ValueError): session.path_ok(unsafe)
        public=self.path/"public"; public.mkdir(mode=0o755); public.chmod(0o755)
        with self.assertRaises(ValueError): session.private_dir(public)
        symlink=self.path/"link"; symlink.symlink_to(public)
        with self.assertRaises(ValueError): session.path_ok(symlink)

if __name__=="__main__": unittest.main()
