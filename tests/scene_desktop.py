"""Desktop activation and rollback with private fixtures and no real application calls."""
from contextlib import ExitStack
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"pack"))
from adapters import desktop


class DesktopCapabilities(unittest.TestCase):
    def test_unknown_probes_are_never_launched_on_old_or_missing_host(self):
        with patch.object(subprocess,'run') as runner:
            for version,flag in [(None,'--check-skin'),((0,11,0),'--host-state'),
                                 ((0,13,0),'--login-set'),((0,15,0),'--gate-state'),
                                 ((0,15,0),'--gate-off'),((0,16,0),'--future-probe')]:
                with patch.object(desktop,'host_version',return_value=version):
                    self.assertRaises(ValueError,desktop.call,flag)
            runner.assert_not_called()
            runner.return_value=subprocess.CompletedProcess([],0,'off\n','')
            with patch.object(desktop,'host_version',return_value=(0,16,0)):
                self.assertEqual(desktop.call('--gate-state'),'off')
            self.assertEqual(runner.call_count,1)


class SceneDesktop(unittest.TestCase):
    def setUp(self):
        guard=ExitStack()
        self.addCleanup(guard.close)
        self.root=Path(guard.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.apps=self.root/"Applications"
        self.installed=self.apps/"景匣.app"
        self.moved=self.root/"another name.app"
        self.legacy=self.apps/"湖畔工坊.app/Contents/MacOS/Workshop"
        self.skins=self.root/"Skins"
        self.skins.mkdir()
        self.current=self.skins/"Active.blockskin"
        self.incoming=self.root/"new.blockskin"
        self.incoming.write_bytes(b"day night")
        self.backup=self.root/"backup"
        self.backup.mkdir()
        self.calls=[]
        self.host="stopped"
        guard.enter_context(patch.multiple(desktop, ENGINE=self.bundle(self.installed), SKINS=self.skins,
                                          ACTIVE=self.current, BUNDLED=self.root/"missing",call=self.simulate))
        guard.enter_context(patch("subprocess.Popen",side_effect=AssertionError("unexpected native process")))

    def bundle(self,app):
        executable=app/desktop.HELPER
        executable.parent.mkdir(parents=True)
        executable.touch()
        (app/desktop.ADAPTER).parent.mkdir(parents=True)
        (app/desktop.ADAPTER).touch()
        (app/"Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier":"studio.scenepack.importer"}))
        (executable.parents[1]/"Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier":"studio.blockdesk.workshop","CFBundleExecutable":"Workshop",
            "CFBundleShortVersionString":"0.12.0"}))
        return executable

    def simulate(self,*cmd):
        self.calls.append(cmd)
        if cmd[0]=="--check-skin":return "OK"
        if cmd[0]=="--host-state":return self.host
        if cmd[0]=="--apply-skin":
            self.current.write_bytes(Path(cmd[1]).read_bytes())
            return "ok"
        if cmd[0]=="--ensure-desktop":
            self.host="running"
            return "321-123456"
        if cmd[0]=="--quit-and-restore":
            self.assertEqual(cmd[1],"321-123456")
            self.host="stopped"
            return "stopped"
        self.fail(cmd)

    def test_nested_priority_fixed_fallback_and_legacy(self):
        moved=self.bundle(self.moved)
        module=self.moved/desktop.ADAPTER
        find=lambda path:desktop.find_engine(path,self.apps)
        self.assertEqual(find(module),moved)
        self.assertEqual(find(self.moved/"arbitrary/desktop.py"),self.installed/desktop.HELPER)
        (self.moved/"Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier":"foreign"}))
        self.assertEqual(find(module),self.installed/desktop.HELPER)
        (self.installed/desktop.HELPER).unlink()
        self.assertEqual(find(module),self.legacy)

    def test_launch_only_recovery_keeps_current_skin(self):
        self.current.write_bytes(self.incoming.read_bytes())
        row=desktop.plan(self.incoming)
        self.assertEqual(row["status"],"ready")
        self.assertIn("自动隐藏系统 Dock",row["detail"])
        self.assertEqual(self.host,"stopped")
        result=desktop.apply(self.incoming,self.backup)
        self.assertEqual(self.host,"running")
        self.assertEqual(result["launched"],"321-123456")
        self.assertEqual(desktop.plan(self.incoming)["status"],"same")
        desktop.undo({},self.backup)
        self.assertEqual(self.host,"stopped")
        self.assertEqual(self.current.read_bytes(),self.incoming.read_bytes())
        self.assertNotIn("--apply-skin",[cmd[0] for cmd in self.calls])

    def test_live_host_is_never_quit(self):
        self.host="running"
        self.current.write_bytes(b"old")
        receipt=desktop.apply(self.incoming,self.backup)
        desktop.undo(receipt,self.backup)
        self.assertEqual(self.host,"running")
        self.assertEqual(self.current.read_bytes(),b"old")
        self.assertNotIn("--ensure-desktop",[cmd[0] for cmd in self.calls])

    def test_previous_token_relaxed_only_during_full_removal(self):
        self.host="running"
        self.current.write_bytes(b"old")
        previous=self.skins/"Previous.blockskin"
        previous.write_bytes(b"original")
        receipt=desktop.apply(self.incoming,self.backup)
        previous.write_bytes(b"tape")
        with self.assertRaises(ValueError):desktop.undo(receipt,self.backup)
        previous.write_bytes(b"edit")
        with self.assertRaises(ValueError):desktop.undo(receipt,self.backup,retiring=True)
        previous.write_bytes(b"tape")
        changed=self.skins/"Custom.blockskin"
        changed.write_bytes(b"edit")
        with self.assertRaises(ValueError):desktop.undo(receipt,self.backup,retiring=True)
        self.assertEqual(changed.read_bytes(),b"edit")
        changed.unlink()
        desktop.undo(receipt,self.backup,retiring=True)
        self.assertEqual(previous.read_bytes(),b"original")
        self.assertEqual(self.current.read_bytes(),b"old")

    def test_conflict_does_not_quit_or_replace(self):
        self.current.write_bytes(b"old")
        receipt=desktop.apply(self.incoming,self.backup)
        self.current.write_bytes(b"user edit")
        with self.assertRaises(ValueError):desktop.undo(receipt,self.backup)
        self.assertEqual(self.host,"running")
        self.assertEqual(self.current.read_bytes(),b"user edit")

    def test_old_host_never_receives_new_control_commands(self):
        with patch.object(desktop,"host_version",return_value=(0,11)):
            self.assertEqual(desktop.plan(self.incoming)["status"],"ready")
        self.assertEqual(self.calls,[("--check-skin",str(self.incoming))])

    def test_stale_running_copy_can_be_closed_without_importing(self):
        self.host="other"
        self.assertEqual(desktop.plan(self.incoming)["status"],"manual")
        self.assertFalse(self.current.exists())

if __name__=="__main__":
    unittest.main()
