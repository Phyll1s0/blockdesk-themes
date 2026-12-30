"""Small native GTK importer. No AI, shell evaluation, or permission prompts."""
import json
from pathlib import Path
import subprocess
import sys
import threading
import gi
gi.require_version("Gtk","3.0")
from gi.repository import Gtk, GLib
import importer

class Window(Gtk.Window):
    def __init__(self,file=None):
        super().__init__(title="ScenePack · Import a world")
        self.set_default_size(900,690)
        self.connect("destroy",Gtk.main_quit)
        root=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=12,margin=18)
        self.add(root)
        title=Gtk.Label(); title.set_markup("<span size='xx-large' weight='bold'>Import a world</span>"); title.set_xalign(0)
        root.pack_start(title,False,False,0)
        label=Gtk.Label(label="Choose a portable pack. Nothing changes until you choose Launch or Apply.");label.set_xalign(0)
        root.pack_start(label,False,False,0)
        controls=Gtk.Box(spacing=9);root.pack_start(controls,False,False,0)
        self.file=Gtk.FileChooserButton(title="Choose ScenePack",action=Gtk.FileChooserAction.OPEN)
        filt=Gtk.FileFilter();filt.set_name("ScenePack and Blockskin");filt.add_pattern("*.scenepack");filt.add_pattern("*.blockskin");self.file.add_filter(filt)
        controls.pack_start(self.file,True,True,0)
        self.phase=Gtk.ComboBoxText()
        for name in importer.scene.PHASES:self.phase.append_text(name)
        self.phase.set_active(1);controls.pack_end(self.phase,False,False,0)
        self.text=Gtk.TextView(editable=False,cursor_visible=False,wrap_mode=Gtk.WrapMode.WORD_CHAR,monospace=True)
        scroll=Gtk.ScrolledWindow();scroll.add(self.text);root.pack_start(scroll,True,True,0)
        self.info=Gtk.Label(label="Pick a file to inspect its compatibility.");self.info.set_xalign(0);self.info.set_line_wrap(True)
        root.pack_start(self.info,False,False,0)
        actions=Gtk.Box(spacing=8);root.pack_start(actions,False,False,0)
        self.refresh=Gtk.Button(label="Review")
        self.apply=Gtk.Button(label="Apply to my apps")
        self.undo=Gtk.Button(label="Undo last application")
        self.launch=Gtk.Button(label="Launch isolated world")
        self.launch.get_style_context().add_class("suggested-action")
        for widget in (self.refresh,self.apply,self.undo,self.launch):actions.pack_start(widget,True,True,0)
        self.review=None;self.serial=0;self.path=None;self.busy=False;self.world=None
        self.buttons()
        self.file.connect("file-set",lambda *_:self.inspect())
        self.phase.connect("changed",lambda *_:self.inspect())
        self.refresh.connect("clicked",lambda *_:self.inspect())
        self.apply.connect("clicked",lambda *_:self.apply_review())
        self.launch.connect("clicked",lambda *_:self.launch_world())
        self.undo.connect("clicked",lambda *_:self.undo_last())
        self.show_all()
        if file: self.file.set_filename(str(Path(file).absolute()));self.inspect()

    def buttons(self):
        active=self.review and not self.busy
        self.refresh.set_sensitive(not self.busy)
        self.apply.set_sensitive(bool(active and self.review["host"]["selected"] and not self.review["session"]["required_unsupported"]))
        self.launch.set_sensitive(bool(active and self.world is None and not self.review["session"]["required_unsupported"]
                                       and not self.review["session"]["capabilities"]["missing"]))
        self.undo.set_sensitive(not self.busy)
        self.file.set_sensitive(not self.busy);self.phase.set_sensitive(not self.busy)

    def run_bg(self,work,finish):
        self.busy=True;self.buttons()
        def worker():
            try: value=work();error=None
            except Exception as exc:value=None;error=str(exc)[:500]
            def done():
                self.busy=False
                if error:self.info.set_text(error)
                else:finish(value)
                self.buttons();return False
            GLib.idle_add(done)
        threading.Thread(target=worker,daemon=True).start()

    def inspect(self):
        file=self.file.get_filename()
        if self.busy or not file:return
        self.path=Path(file);phase=self.phase.get_active_text()
        self.review=None;self.text.get_buffer().set_text("Validating package and checking known apps…")
        def done(review):
            self.review=review;self.text.get_buffer().set_text(importer.summary(review))
            self.info.set_text("Review the coverage and exact target paths. Launch keeps your ordinary config untouched.")
        self.run_bg(lambda:importer.inspect(self.path,phase)[0],done)

    def apply_review(self):
        if not self.review:return
        phase=self.review["phase"];expected=self.review["digest"];path=self.path
        count=len(self.review["host"]["selected"])
        self.info.set_text(f"Applying one reviewed transaction across {count} app profiles…")
        def done(result):
            transaction=result.get("transaction") or {}
            self.review=None
            self.info.set_text(result["message"]+" "+str(transaction.get("id","")))
            self.text.get_buffer().set_text(json.dumps(transaction,ensure_ascii=False,indent=2))
        self.run_bg(lambda:importer.apply_host(path,phase,[],[],expected),done)

    def launch_world(self):
        if self.world or not self.review:return
        # Bind the selected portable bytes while copying; a changed file must
        # be reviewed again rather than silently replacing a reviewed theme.
        import tempfile
        holder=tempfile.TemporaryDirectory(prefix="scene-ui-import-")
        path=Path(holder.name)/("source"+self.path.suffix.lower())
        expected=self.review["source_sha256"]
        try:
            if importer.ecosystem.snapshot_file(self.path,path)!=expected:raise ValueError("File changed; review again.")
            self.world=subprocess.Popen([str(importer.CLI),"import",str(path)],stdout=subprocess.DEVNULL,
                                         stderr=subprocess.DEVNULL)
        except Exception as exc:
            holder.cleanup();self.info.set_text(str(exc));return
        self.info.set_text("Opening independent native world. Close its compositor to return.")
        self.buttons()
        def check():
            if self.world.poll() is None:return True
            result=self.world.returncode;self.world=None;holder.cleanup();self.buttons()
            self.info.set_text("World closed." if result==0 else "World could not start. Run the CLI import for diagnostics.")
            return False
        GLib.timeout_add(400,check)

    def undo_last(self):
        def find():
            active=[r for r in importer.tx.history()["transactions"] if r["state"] not in ("restored","rolled-back","unprepared")]
            if not active:return None
            return active[0]
        try:record=find()
        except Exception as exc:self.info.set_text(str(exc));return
        if not record:self.info.set_text("No outstanding app transaction.");return
        dialog=Gtk.MessageDialog(transient_for=self,modal=True,message_type=Gtk.MessageType.QUESTION,
            buttons=Gtk.ButtonsType.OK_CANCEL,text="Restore the last theme transaction?")
        dialog.format_secondary_text("\n".join(t["target"] for t in record["targets"])+"\nLater conflicting edits are preserved by refusing.")
        choice=dialog.run();dialog.destroy()
        if choice!=Gtk.ResponseType.OK:return
        self.run_bg(lambda:importer.tx.undo(record["id"]),lambda r:self.info.set_text(r["message"]))

def run(file=None):
    ready,_=Gtk.init_check()
    if not ready: raise ValueError("GUI needs an ordinary graphical Linux session. Use import --plan for headless review.")
    Window(file)
    Gtk.main()
    return 0
