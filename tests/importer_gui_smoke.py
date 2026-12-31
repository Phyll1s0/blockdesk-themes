"""Actual GTK review screen and one-click apply in disposable native CI world."""
import json,os,sys,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"pack"));sys.path.insert(0,str(ROOT/"linux"))
import gi
gi.require_version("Gtk","3.0")
from gi.repository import Gtk,GLib
from importer_gui import Window
import importer
import world_scene
pack,result,approved=map(Path,sys.argv[1:])
config=Path(os.environ["XDG_CONFIG_HOME"])/"kitty/kitty.conf"
config.parent.mkdir();original=b"# fixture only\nfont_size 13\nforeground #113355\n"
config.write_bytes(original)
window=Window(pack)
start=time.monotonic()
state="checking"
def poll():
    global state
    if time.monotonic()-start>35:
        print(window.info.get_text(),file=sys.stderr,flush=True);os._exit(3)
    if state=="checking" and window.review and not window.busy:
        assert window.get_mapped() and window.apply.get_sensitive() and window.launch.get_sensitive()
        assert window.title.get_text()==window.review["package"]["name"]
        assert len(window.body.get_children())>=4
        for button in (window.apply,window.launch,window.undo,window.refresh):
            coords=button.translate_coordinates(window,0,0)
            assert coords is not None
            if len(coords)==3:
                success,x,y=coords
                assert success
            else:
                x,y=coords
            assert x>=0 and y>=0
            assert x+button.get_allocated_width()<=window.get_allocated_width()
            assert y+button.get_allocated_height()<=window.get_allocated_height()

        world_scene.atomic_json(result,dict(state="reviewed",selected=window.review["host"]["selected"]))
        state="reviewed"
    if state=="reviewed" and approved.exists():
        window.apply.emit("clicked");state="applying"
    if state=="applying" and not window.busy:
        assert config.read_bytes()!=original,window.info.get_text()
        receipt=importer.tx.history()["transactions"][0]
        assert receipt["state"]=="installed"
        importer.tx.undo(receipt["id"])
        world_scene.atomic_json(result,dict(state="restored",byte_exact=config.read_bytes()==original,id=receipt["id"]))
        window.destroy();return False
    return True
GLib.timeout_add(100,poll)
Gtk.main()
