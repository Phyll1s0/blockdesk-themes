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

# Fixed, trusted installer design. Imported packs cannot inject GTK CSS.
CSS = b"""
.scene-import { background: #f5f6fa; color: #202536; font-family: sans-serif; font-size: 13px; }
.scene-import box, .scene-import viewport, .scene-import grid { background-color: transparent; }
.scene-import label { color: #202536; }
.scene-import .hero { background: #192339; border-radius: 16px; padding: 16px; }
.scene-import .hero label { color: #f6f8ff; }
.scene-import .hero .muted { color: #bdc9e0; }
.scene-import .title { font-size: 23px; font-weight: 700; }
.scene-import .eyebrow { font-size: 10px; font-weight: 700; color: #5367a7; }
.scene-import .muted { color: #5b6478; font-size: 12px; }
.scene-import .card { background: #ffffff; border: 1px solid #e3e7ee; border-radius: 12px; padding: 12px; }
.scene-import .card-title { font-size: 14px; font-weight: 700; }
.scene-import .number { font-size: 23px; font-weight: 700; color: #465cb1; }
.scene-import .status-ok { color:#17674b; font-size:11px; font-weight:700; }
.scene-import .status-partial { color:#8c560a; font-size:11px; font-weight:700; }
.scene-import .status-unavailable { color:#62677a; font-size:11px; font-weight:700; }
.scene-import button, .scene-import combobox button {background-image:none; background-color:#ffffff; color:#26314b; border:1px solid #dbe1ed; border-radius:9px; padding:8px; box-shadow:none; }
.scene-import button:hover, .scene-import button:focus {border-color:#5367a7; background-color:#eef0f8; }
.scene-import button.suggested-action {background-color:#4256a0; color:#ffffff; border-color:#4256a0; }
.scene-import button.suggested-action label {color:#ffffff;}
.scene-import button:disabled {opacity:.45;}
.scene-import textview, .scene-import textview text {background-color:#ffffff; color:#34425e;}
"""

def label(text, style="", wrap=False):
    widget=Gtk.Label(label=str(text));widget.set_xalign(0)
    if wrap:
        from gi.repository import Pango
        widget.set_line_wrap(True);widget.set_line_wrap_mode(Pango.WrapMode.WORD_CHAR)
        widget.set_max_width_chars(52)
    if style:widget.get_style_context().add_class(style)
    return widget

def section(style="card",spacing=6):
    box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=spacing)
    if style:box.get_style_context().add_class(style)
    return box

class Window(Gtk.Window):
    def __init__(self,file=None):
        super().__init__(title="ScenePack · Import a world")
        self.set_default_size(720,640)
        self.set_size_request(460,430)
        self.connect("destroy",Gtk.main_quit)
        self.get_style_context().add_class("scene-import")
        css=Gtk.CssProvider();css.load_from_data(CSS)
        from gi.repository import Gdk
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),css,Gtk.STYLE_PROVIDER_PRIORITY_USER+2)
        self._css=css
        root=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=10,margin=14)
        self.add(root)
        hero=section("hero",4)
        hero.pack_start(label("SCENEPACK   /   WORLD LIBRARY","eyebrow"),False,False,0)
        self.title=label("Import a world","title",True);hero.pack_start(self.title,False,False,0)
        self.subtitle=label("One pack. A whole new place to work.","muted",True)
        hero.pack_start(self.subtitle,False,False,0)
        root.pack_start(hero,False,False,0)
        controls=Gtk.Box(spacing=8);root.pack_start(controls,False,False,0)
        self.file=Gtk.FileChooserButton(title="Choose ScenePack",action=Gtk.FileChooserAction.OPEN)
        filt=Gtk.FileFilter();filt.set_name("ScenePack and Blockskin");filt.add_pattern("*.scenepack");filt.add_pattern("*.blockskin");self.file.add_filter(filt)
        controls.pack_start(self.file,True,True,0)
        self.phase=Gtk.ComboBoxText()
        for name in importer.scene.PHASES:self.phase.append_text(name)
        self.phase.set_active(1);controls.pack_end(self.phase,False,False,0)
        # Scroll a structured review so tiled / small windows do not clip buttons.
        scroller=Gtk.ScrolledWindow();scroller.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC)
        self.body=section("",10);scroller.add(self.body);root.pack_start(scroller,True,True,0)
        self.text=Gtk.TextView(editable=False,cursor_visible=False,wrap_mode=Gtk.WrapMode.WORD_CHAR,monospace=True)
        self.text.set_left_margin(10);self.text.set_right_margin(10)
        self.body.pack_start(label("Choose a local file to see its supported components and exact app changes.","muted",True),False,False,0)
        self.info=label("Nothing has changed on this computer.","muted",True)
        root.pack_start(self.info,False,False,0)
        actions=Gtk.Grid(column_spacing=8,row_spacing=6,column_homogeneous=True)
        root.pack_start(actions,False,False,0)
        self.refresh=Gtk.Button(label="Review again")
        self.apply=Gtk.Button(label="Apply to my apps")
        self.undo=Gtk.Button(label="Undo last apply")
        self.launch=Gtk.Button(label="Launch world")
        self.launch.get_style_context().add_class("suggested-action")
        for n,widget in enumerate((self.refresh,self.undo,self.apply,self.launch)):
            actions.attach(widget,n%2,n//2,1,1)
        self.play=Gtk.CheckButton(label="Enable interactive world (local gameplay)");self.play.set_no_show_all(True);self.play.hide()
        root.pack_start(self.play,False,False,0);self.play.connect("toggled",lambda *_:self.buttons())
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

    def clear_body(self):
        for child in self.body.get_children():self.body.remove(child)

    def render_review(self,review):
        self.clear_body()
        p=review["package"]
        spec=review["session"].get("play")
        self.play.set_label("Enable required local gameplay" if spec and spec.get("required") else "Enable optional local gameplay")
        self.play.set_active(False);self.play.set_visible(bool(spec))
        self.title.set_text(p["name"])
        self.subtitle.set_text(p["format"]+"   ·   "+review["phase"].title()+" preview")
        rows=[r for r in review["session"]["components"] if r["status"]!="not-requested"]
        native=[r for r in rows if r["status"] in ("native-session","partial-native-session")]
        host=review["host"];selected=host["selected"]
        summary=Gtk.Grid(column_spacing=8,column_homogeneous=True)
        for index,(number,caption) in enumerate([(len(native),"Native surfaces*"),(len(selected),"App profiles"),(len(rows)-len(native),"Manual / other")]):
            card=section();card.pack_start(label(number,"number"),False,False,0)
            card.pack_start(label(caption,"muted",True),False,False,0);summary.attach(card,index,0,1,1)
        self.body.pack_start(summary,False,False,0)
        note=label("* Includes partly supported components; inspect coverage below.","muted",True)
        self.body.pack_start(note,False,False,0)
        world=section();world.pack_start(label("01   Preview the world","card-title"),False,False,0)
        world.pack_start(label("A separate desktop session. Close it to return. No host settings are written.","muted",True),False,False,0)
        missing=review["session"]["capabilities"]["missing"]
        required=review["session"]["required_unsupported"]
        if missing or required:
            world.pack_start(label("Blocked: "+", ".join(missing+required),"status-partial",True),False,False,0)
        exp=Gtk.Expander(label="Component coverage")
        coverage=section("",8)
        for r in rows:
            status=r["status"]
            row=section("",3)
            row.pack_start(label(r["component"].replace("v4:","V4 · ").replace("-"," ").title()+"  ·  "+status.replace("-"," "),
                "status-ok" if status=="native-session" else "status-partial" if "partial" in status else "status-unavailable",True),False,False,0)
            row.pack_start(label(r["detail"],"muted",True),False,False,0);coverage.pack_start(row,False,False,0)
        exp.add(coverage);world.pack_start(exp,False,False,0);self.body.pack_start(world,False,False,0)
        apps=section();apps.pack_start(label("02   Apply to existing apps","card-title"),False,False,0)
        apps.pack_start(label("Optional. Apply only the reviewed files below; unrelated settings remain untouched.","muted",True),False,False,0)
        tx=host["transaction"]
        if tx:
            for r in tx["rows"]:
                apps.pack_start(label(r["id"]+"  ·  "+r["status"].title()+"  ·  "+str(len(r["changes"]))+" managed fields","status-ok",True),False,False,0)
                apps.pack_start(label(r["target"],"muted",True),False,False,0)
        else:apps.pack_start(label("No compatible configured apps found.","muted",True),False,False,0)
        if host["skipped"] or host["unmapped_count"]:
            apps.pack_start(label(str(len(host["skipped"]))+" skipped · "+str(host["unmapped_count"])+" unmapped apps. No changes to these.","status-partial",True),False,False,0)
        self.body.pack_start(apps,False,False,0)
        details=Gtk.Expander(label="Exact paths, fingerprints and limitations")
        self.text.get_buffer().set_text(importer.summary(review))
        parent=self.text.get_parent()
        if parent:parent.remove(self.text)
        details.add(self.text);self.body.pack_start(details,False,False,0)
        self.body.show_all()

    def buttons(self):
        active=self.review and not self.busy
        self.refresh.set_sensitive(not self.busy)
        required_play=bool(active and self.review["session"].get("play",{}).get("required"))
        self.apply.set_sensitive(bool(active and self.review["host"]["selected"] and not self.review["session"]["required_unsupported"] and not required_play))
        self.launch.set_sensitive(bool(active and self.world is None and not self.review["session"]["required_unsupported"]
                                       and not self.review["session"]["capabilities"]["missing"] and (not required_play or self.play.get_active())))
        self.play.set_sensitive(bool(active and self.world is None))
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
        self.review=None;self.clear_body();self.body.pack_start(label("Validating package and checking known apps…","muted",True),False,False,0);self.body.show_all()
        def done(review):
            self.review=review;self.render_review(review)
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
            self.clear_body()
            card=section();card.pack_start(label("App profiles updated","card-title"),False,False,0)
            card.pack_start(label("Your previous settings can be restored with Undo last apply.","muted",True),False,False,0)
            card.pack_start(label(str(transaction.get("id","")),"muted",True),False,False,0)
            self.body.pack_start(card,False,False,0);self.body.show_all()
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
            phase=self.review["phase"];when=self.review["session"]["schedule"][phase]
            if isinstance(when,int):when=f"{when//60:02d}:{when%60:02d}"
            args=[str(importer.CLI),"import",str(path),"--time",when]
            if self.play.get_visible() and self.play.get_active():args.append("--play")
            self.world=subprocess.Popen(args,stdout=subprocess.DEVNULL,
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
