#!/usr/bin/env python3
"""Data-driven native GTK3 layout shell; no theme-provided executable or CSS.

Every tree node, binding and action is validated by pack/layout_schema.py.
Only the trusted process maps semantic actions to local installed apps or the
private nested compositor. No host configuration is read/written by the pack.
"""
import argparse
import fcntl
import os
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"),str(ROOT/"pack")]
sys.dont_write_bytecode=True
import gi
gi.require_version("Gtk","3.0")
gi.require_version("Gdk","3.0")
from gi.repository import Gtk,Gdk,GLib,Gio,GdkPixbuf,Pango
import layout_schema
import palette
import world_scene as scene
import world_session as session

ALIGN={"start":Gtk.Align.START,"center":Gtk.Align.CENTER,"end":Gtk.Align.END,"fill":Gtk.Align.FILL}

def accessible(widget,name):
    obj=widget.get_accessible()
    if obj is not None: obj.set_name(name)

def short(text,n=80):
    return "".join(c if c.isprintable() else " " for c in str(text))[:n]

def css_for(surface,colors):
    """Only schema-bounded literals are interpolated; no arbitrary CSS."""
    style=surface.get("style",{})
    slots=style.get("colors",{})
    def color(key,default):
        v=slots.get(key,default);return colors.get(v,v)
    bg=color("background","base");fg=color("foreground","ink")
    accent=color("accent","accent");line=color("border","surface")
    indicator=color("indicator","signal");sub=colors["surface"]
    if palette.contrast(palette.rgb(fg),palette.rgb(bg))<4.5:
        fg=max(("#000000","#FFFFFF"),key=lambda x:palette.contrast(palette.rgb(x),palette.rgb(bg)))
    if palette.contrast(palette.rgb(fg),palette.rgb(sub))<4.5:sub=bg
    if palette.contrast(palette.rgb(accent),palette.rgb(bg))<3:accent=fg
    onaccent=max(("#000000","#FFFFFF"),key=lambda x:palette.contrast(palette.rgb(x),palette.rgb(accent)))
    onindicator=max(("#000000","#FFFFFF"),key=lambda x:palette.contrast(palette.rgb(x),palette.rgb(indicator)))
    shape=style.get("shape","rounded")
    radius=style.get("radius",12) if shape=="rounded" else 0
    border=style.get("border",1)
    pixel=shape=="pixel"
    font="monospace" if pixel else "sans-serif"
    tile_radius=0 if pixel else min(radius,16)
    tile_border=2 if pixel else 1
    pad=6 if surface["presentation"]=="edge" else 12
    return f"""
      window.scene-layout {{ background:{bg}; color:{fg}; font-family:{font}; font-size:13px; }}
      .scene-layout label {{color:{fg}; background:transparent;}}
      .scene-layout box, .scene-layout grid, .scene-layout viewport, .scene-layout scrolledwindow {{background:transparent;}}
      .scene-layout .chrome {{background:{bg}; padding:{pad}px; border:{border}px solid {line}; border-radius:{radius}px;}}
      .scene-layout .host-hint {{font-size:10px; color:{fg}; font-weight:600;}}
      .scene-layout .role-title {{font-size:22px; font-weight:800; color:{fg};}}
      .scene-layout .role-eyebrow {{font-size:10px; font-weight:700; color:{accent};}}
      .scene-layout .role-muted {{font-size:11px; color:{fg};}}
      .scene-layout .role-surface {{background:{sub}; border:1px solid {line}; border-radius:{tile_radius}px;}}
      .scene-layout button {{background-image:none; background:{sub}; border:{tile_border}px solid {line};
          border-radius:{tile_radius}px; box-shadow:none; color:{fg}; min-height:28px; padding:5px 8px; font-weight:600;}}
      .scene-layout button label {{color:{fg};}}
      .scene-layout button:hover, .scene-layout button:focus {{border-color:{accent}; box-shadow:inset 0 0 0 1px {accent};}}
      .scene-layout button.role-accent {{background:{accent}; border-color:{accent}; color:{onaccent};}}
      .scene-layout button.role-accent label {{color:{onaccent};}}
      .scene-layout button.current {{background:{indicator}; border-color:{indicator}; color:{onindicator};}}
      .scene-layout button.current label {{color:{onindicator};}}
      .scene-layout entry {{background:{sub}; color:{fg}; border:1px solid {line}; border-radius:{tile_radius}px; padding:9px;}}
      .scene-layout entry:focus {{border-color:{accent}; box-shadow:inset 0 0 0 1px {accent};}}
      .scene-layout flowbox, .scene-layout list {{background:transparent;}}
      .scene-layout flowboxchild, .scene-layout row {{background:{sub}; border:{tile_border}px solid {line};
          border-radius:{tile_radius}px; padding:8px; color:{fg};}}
      .scene-layout flowboxchild:selected, .scene-layout row:selected {{background:{indicator}; color:{onindicator}; border-color:{indicator};}}
      .scene-layout flowboxchild:selected label, .scene-layout row:selected label {{color:{onindicator};}}
      .scene-layout flowboxchild:focus, .scene-layout row:focus {{border-color:{accent}; box-shadow:inset 0 0 0 2px {accent};}}
      .scene-layout .app-name {{font-size:14px; font-weight:700;}}
      .scene-layout .app-id {{font-size:10px;}}
    """

class Renderer:
    def __init__(self,path,data,ui,surface_id):
        self.path,self.data,self.ui=path,data,ui
        self.sid=surface_id;self.spec=ui["surfaces"][surface_id]
        self.edge=self.spec["presentation"]=="edge"
        self.doc=scene.read_document(path/"assets")
        self.report=session.read_json(path/"ecosystem.json")
        self.bindings=[]; self.workspace_buttons=[]; self.search=None
        self.collection=None;self.arrangement=None;self.items=[];self.selected=None
        self.phase=None;self.last=None;self.last_launch=None;self.closing=False;self.error=None
        self.evidence=path/("layout-edge.json" if self.edge else "layout-window.json")
        self.win=Gtk.Window(title="ScenePack layout · "+self.spec["title"])
        self.win.get_style_context().add_class("scene-layout")
        self.provider=Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),self.provider,Gtk.STYLE_PROVIDER_PRIORITY_USER+2)
        self.win.connect("destroy",self.closed)
        if not self.edge:self.win.connect("key-press-event",self.key)
        active=next((o for o in session.ipc(data["socket"],kind="get_outputs") if o.get("active")),None)
        rect=(active or {}).get("rect",{"width":1280,"height":720})
        self.output_width=rect.get("width",1280);self.output_height=rect.get("height",720)
        self.configure_window()
        chrome=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=7)
        chrome.get_style_context().add_class("chrome")
        if not self.edge:
            # Unskinnable host identity and emergency exit instructions.
            trusted=Gtk.Label(label="SCENEPACK · PRIVATE WORLD   /   Esc closes · Super+Shift+E exits")
            trusted.set_xalign(0);trusted.set_ellipsize(Pango.EllipsizeMode.END)
            trusted.get_style_context().add_class("host-hint");chrome.pack_start(trusted,False,False,0)
        root=self.render(self.spec["root"])
        if self.edge:
            # Bounded viewport: oversized untrusted trees scroll in the private
            # surface rather than increasing the compositor's exclusive zone.
            clip=Gtk.ScrolledWindow();clip.set_policy(Gtk.PolicyType.AUTOMATIC,Gtk.PolicyType.AUTOMATIC)
            clip.add(root);chrome.pack_start(clip,True,True,0)
        else:
            # Compact layouts reflow or scroll instead of trapping controls outside the viewport.
            clip=Gtk.ScrolledWindow();clip.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC)
            clip.add(root);chrome.pack_start(clip,True,True,0)
        self.status=Gtk.Label()
        self.status.get_style_context().add_class("host-hint")
        self.status.set_xalign(0);self.status.set_ellipsize(Pango.EllipsizeMode.END)
        if not self.edge:
            self.status.set_text("Choose an installed app · Enter opens · Esc closes")
            chrome.pack_end(self.status,False,False,0)
        self.win.add(chrome)
        if self.search:
            self.search.connect("search-changed",self.changed_query)
            self.search.connect("activate",lambda *_:self.launch_selected())
        self.win.show_all()
        if self.collection:self.select(0,False)
        self.tick()
        GLib.timeout_add(350,self.tick)
        if not self.edge:GLib.idle_add(self.initial_focus)
    def configure_window(self):
        width,height=self.spec["width"],self.spec["height"]
        if self.edge:
            gi.require_version("GtkLayerShell","0.1")
            from gi.repository import GtkLayerShell as layer
            if not layer.is_supported():raise RuntimeError("Wayland layer-shell unavailable")
            self.side=self.spec["edge"]
            self.win.set_decorated(False)
            layer.init_for_window(self.win);layer.set_namespace(self.win,"scenepack-layout-edge")
            layer.set_layer(self.win,layer.Layer.TOP)
            edges={s:getattr(layer.Edge,s.upper()) for s in ("left","right","top","bottom")}
            anchors=([self.side,"left","right"] if self.side in ("top","bottom") else [self.side,"top","bottom"])
            for side in anchors:layer.set_anchor(self.win,edges[side],True)
            if self.side in ("left","right","top"):
                # Always leave the trusted top status bar visible.
                layer.set_margin(self.win,layer.Edge.TOP,30)
            width,height=((self.output_width,min(height,self.output_height//3)) if self.side in ("top","bottom")
                          else (min(width,self.output_width//3),max(240,self.output_height-30)))
            # The authored thickness is a real compositor reservation, not just a
            # transient initial Gtk default allocation.
            self.win.set_size_request(-1,height) if self.side in ("top","bottom") else self.win.set_size_request(width,-1)
            layer.auto_exclusive_zone_enable(self.win)
            if hasattr(layer,"set_keyboard_mode"):layer.set_keyboard_mode(self.win,layer.KeyboardMode.NONE)
        else:
            self.side=None
            width=max(240,min(width,self.output_width-60));height=max(180,min(height,self.output_height-120))
        self.win.set_default_size(width,height)
    def style_node(self,w,n):
        if "role" in n:w.get_style_context().add_class("role-"+n["role"])
        if "align" in n:w.set_halign(ALIGN[n["align"]])
        return w
    def text(self,value,role=None,wrap=False):
        w=Gtk.Label(label=short(value,160))
        w.set_xalign(0)
        if wrap:w.set_line_wrap(True)
        else:w.set_ellipsize(Pango.EllipsizeMode.END)
        if role:w.get_style_context().add_class(role)
        return w
    def png(self,asset,width,height):
        path=self.path/"assets"/"layout-art"/Path(asset).name
        if not path.is_file() or path.is_symlink():raise ValueError("missing verified layout image")
        pix=GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path),width,height,True)
        return Gtk.Image.new_from_pixbuf(pix)
    def render(self,n):
        kind=n["type"]
        if kind in ("row","column"):
            box=Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL if kind=="row" else Gtk.Orientation.VERTICAL,
                        spacing=n.get("gap",0))
            for side in ("top","bottom","start","end"):getattr(box,"set_margin_"+side)(n.get("padding",0))
            for child in n["children"]:
                w=self.render(child);expand=child.get("expand",child["type"] in ("spacer","collection"))
                box.pack_start(w,expand,expand,0)
            return self.style_node(box,n)
        if kind=="label":
            w=self.text(n.get("text",""),wrap=not self.edge)
            if "bind" in n:self.bindings.append((w,n["bind"]))
            return self.style_node(w,n)
        if kind=="button":
            w=Gtk.Button()
            if n.get("icon"):
                size=n.get("icon_size",28)
                vertical=self.edge and self.side in ("bottom","top")
                group=Gtk.Box(orientation=Gtk.Orientation.VERTICAL if vertical else Gtk.Orientation.HORIZONTAL,spacing=6)
                group.pack_start(self.png(n["icon"],size,size),False,False,0)
                label=self.text(n["label"]);label.set_xalign(.5 if vertical else 0)
                group.pack_start(label,True,True,0);w.add(group)
            else:
                label=self.text(n["label"]);label.set_xalign(.5);w.add(label)
            accessible(w,n["label"]);w.set_tooltip_text(n["label"])
            action=n["action"]
            w.connect("clicked",lambda *_:self.dispatch(action))
            if action["id"]=="workspace":self.workspace_buttons.append((w,action["number"]))
            return self.style_node(w,n)
        if kind=="image":return self.style_node(self.png(n["asset"],n["width"],n["height"]),n)
        if kind=="spacer":return self.style_node(Gtk.Box(),n)
        if kind=="search":
            w=Gtk.SearchEntry();w.set_max_length(160);w.set_placeholder_text(n["label"]);accessible(w,n["label"])
            self.search=w;w.connect("key-press-event",self.key);return self.style_node(w,n)
        if kind=="collection":return self.style_node(self.make_collection(n),n)
        raise ValueError("Invalid layout node type")

    def make_collection(self,n):
        # The pack never supplies an app ID, filename, argument, or desktop command.
        # Candidate identities are host-provided inside the private XDG session.
        apps=sorted((a for a in Gio.AppInfo.get_all() if isinstance(a,Gio.DesktopAppInfo) and a.get_id()
                     and a.should_show() and not a.get_boolean("DBusActivatable") and not a.get_boolean("Terminal")),
                    key=lambda a:(a.get_display_name().casefold(),a.get_id()))
        self.arrangement=n["arrangement"];self.columns=n.get("columns",4)
        self.items=[]
        if self.arrangement=="grid":
            f=Gtk.FlowBox();f.set_selection_mode(Gtk.SelectionMode.SINGLE);f.set_activate_on_single_click(False)
            f.set_homogeneous(True);f.set_min_children_per_line(1);f.set_max_children_per_line(self.columns)
            f.set_column_spacing(10);f.set_row_spacing(10)
            f.connect("child-activated",lambda _w,child:self.launch_child(child))
            f.connect("selected-children-changed",lambda w:self.sync_selection(w.get_selected_children()))
        else:
            f=Gtk.ListBox();f.set_selection_mode(Gtk.SelectionMode.SINGLE);f.set_activate_on_single_click(False)
            f.connect("row-activated",lambda _w,child:self.launch_child(child))
            f.connect("row-selected",lambda _w,child:self.sync_selection([child] if child else []))
        accessible(f,n["label"]);self.collection=f
        f.connect("key-press-event",self.key)
        for app in apps[:100]:
            child=Gtk.FlowBoxChild() if self.arrangement=="grid" else Gtk.ListBoxRow()
            row=Gtk.Box(orientation=Gtk.Orientation.VERTICAL if self.arrangement=="grid" else Gtk.Orientation.HORIZONTAL,spacing=8)
            icon=app.get_icon()
            image=Gtk.Image.new_from_gicon(icon,Gtk.IconSize.DIALOG) if icon else Gtk.Image.new_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG)
            image.set_pixel_size(44 if self.arrangement=="grid" else 30);row.pack_start(image,False,False,0)
            info=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
            name=self.text(app.get_display_name(),"app-name");detail=self.text(app.get_id(),"app-id")
            for label in (name,detail):
                label.set_xalign(.5 if self.arrangement=="grid" else 0);info.pack_start(label,False,False,0)
            row.pack_start(info,True,True,0);child.add(row)
            child.set_can_focus(True);child.connect("key-press-event",self.key);accessible(child,short(app.get_display_name())+" · "+short(app.get_id()))
            child.set_tooltip_text("Open "+short(app.get_display_name()))
            f.add(child);self.items.append((child,app))
        # Real native collection geometry and keyboard selection.
        lookup={child:app for child,app in self.items}
        def visible(child):
            q=self.query().casefold();a=lookup[child]
            return q in (a.get_display_name()+" "+a.get_id()).casefold()
        f.set_filter_func(visible)
        scroller=Gtk.ScrolledWindow();scroller.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC)
        scroller.set_min_content_height(110)
        scroller.add(f)
        return scroller
    def query(self):return self.search.get_text() if self.search else ""
    def visible_items(self):
        q=self.query().casefold()
        return [(child,app) for child,app in self.items if q in (app.get_display_name()+" "+app.get_id()).casefold()]
    def sync_selection(self,children):
        visible={child for child,_ in self.visible_items()}
        self.selected=next((child for child in children if child in visible),None)
    def select(self,index,focus):
        choices=self.visible_items()
        if not choices:
            self.selected=None
            self.collection.unselect_all();return
        child,_=choices[max(0,min(index,len(choices)-1))]
        if self.arrangement=="grid":self.collection.select_child(child)
        else:self.collection.select_row(child)
        self.selected=child
        if focus:
            self.win.set_focus(child)
            child.grab_focus()
    def changed_query(self,*_):
        self.collection.invalidate_filter() if self.collection else None
        if self.collection:self.select(0,False)
        if not self.edge:self.status.set_text(str(len(self.visible_items()))+" matching apps · ↓ choose · Enter opens")
        self.publish()
    def initial_focus(self):
        if self.search:self.search.grab_focus()
        elif self.collection:self.select(0,True)
        self.publish()
        return False
    def selected_app(self):
        return next((app for child,app in self.visible_items() if child==self.selected),None)
    def in_collection(self,focus):
        while focus is not None:
            if focus==self.collection:return True
            focus=focus.get_parent()
        return False
    def focused_app(self,focus):
        while focus is not None:
            app=next((a for child,a in self.visible_items() if child==focus),None)
            if app:return app
            focus=focus.get_parent()
        return None
    def move_selection(self,delta):
        choices=self.visible_items();index=next((i for i,(child,_) in enumerate(choices) if child==self.selected),0)
        self.select(index+delta,True);self.publish()
    def key(self,widget,event):
        key=Gdk.keyval_name(event.keyval);focus=self.win.get_focus()
        if os.getenv("SCENEPACK_NATIVE_TEST_KEYS")=="1":
            print("native key:",key,"focus:",type(focus).__name__,"state:",int(event.state),file=sys.stderr,flush=True)
        if key=="Escape":self.win.destroy();return True
        if event.state&(Gdk.ModifierType.CONTROL_MASK|Gdk.ModifierType.MOD1_MASK|Gdk.ModifierType.SUPER_MASK):return False
        if self.collection and self.search and focus==self.search and key in ("Down","Up"):
            self.select(0 if key=="Down" else len(self.visible_items())-1,True);self.publish();return True
        if self.collection and self.in_collection(focus):
            step=self.columns if self.arrangement=="grid" else 1
            if key in ("Right","Left","Up","Down"):
                self.move_selection({"Right":1,"Left":-1,"Up":-step,"Down":step}[key]);return True
            if key in ("Return","KP_Enter","space"):
                self.launch_selected();return True
        return False
    def launch_child(self,child):
        app=next((a for c,a in self.visible_items() if c==child),None)
        if app:self.launch(app)
    def launch_selected(self):
        app=self.selected_app()
        if app is not None:self.launch(app)
    def launch(self,app):
        try:
            if app not in [a for _,a in self.visible_items()]:raise ValueError("App is not in this visible catalog")
            # The DesktopAppInfo selected from the real installed list owns the command.
            if app.get_id()=="foot.desktop":
                # Use our existing, phase-specific trusted terminal profile
                # for the one real discovered Foot launcher. All other apps
                # use their own installed desktop entry through GIO.
                session.open_terminal(self.path,self.data)
            elif not app.launch([],None):raise RuntimeError("App launch returned false")
            self.last_launch=short(app.get_id(),160)
            self.publish()
            self.win.destroy()
        except (OSError,ValueError,RuntimeError,GLib.Error) as error:
            self.status.set_text("Unable to open this app: "+short(error,100))
    def dispatch(self,action):
        try:
            act=action["id"]
            if act=="open":session.open_catalog(self.path,self.data,action["surface"])
            elif act=="close" and not self.edge:self.win.destroy()
            elif act=="terminal":session.open_terminal(self.path,self.data)
            elif act=="follow_clock":session.clock_set(self.path,"auto")
            elif act=="preview_phase":
                minute=dict(scene.schedule_for(self.doc))[action["phase"]];session.clock_set(self.path,f"{minute//60:02d}:{minute%60:02d}")
            elif act=="workspace":session.ipc(self.data["socket"],f"workspace number {action['number']}")
            else:raise ValueError("Unavailable semantic action")
        except (OSError,ValueError,RuntimeError,subprocess.SubprocessError,GLib.Error) as error:
            print("ScenePack layout action failed:",short(error,150),file=sys.stderr,flush=True)
            if not self.edge:self.status.set_text("Action unavailable: "+short(error,100))
    def tick(self):
        try:
            snap=session.read_json(self.path/"phase.json")
            phase=snap["phase"]
            if phase not in scene.PHASES:raise ValueError("Invalid phase")
            if phase!=self.phase:
                self.provider.load_from_data(css_for(self.spec,self.doc["phases"][phase]).encode())
                Gtk.Settings.get_default().set_property("gtk-icon-theme-name",self.report["generated"]["icon_themes"][scene.MODE[phase]])
                self.phase=phase
            selected=next((w["num"] for w in session.ipc(self.data["socket"],kind="get_workspaces") if w.get("focused")),1)
            data={"world.name":self.report["package"]["name"],"world.phase":phase.title(),"clock.local":snap["time"],
                  "workspace.active":"Workspace "+str(selected)}
            for label,key in self.bindings:label.set_text(data[key])
            for button,number in self.workspace_buttons:
                context=button.get_style_context()
                (context.add_class if number==selected else context.remove_class)("current")
            self.publish()
        except (OSError,ValueError,RuntimeError,subprocess.SubprocessError,GLib.Error) as error:
            print("ScenePack layout refresh stopped:",short(error,150),file=sys.stderr,flush=True)
            return False
        return not self.closing
    def publish(self,mapped=None):
        mapped=self.win.get_mapped() if mapped is None else mapped
        if self.edge and not mapped:return
        info=dict(id=self.sid,mapped=mapped,phase=self.phase,width=self.win.get_allocated_width(),
                  height=self.win.get_allocated_height(),renderer="scene.layout/1-gtk3",side=self.side)
        if not self.edge:
            app=self.selected_app();focus=self.win.get_focus();focused=self.focused_app(focus)
            info.update(collection=self.arrangement,visible_count=len(self.visible_items()),query=self.query(),
                        selected_app=app.get_id() if app else None,
                        focus_id="search" if focus is not None and focus==self.search else
                                 focused.get_id() if focused else None,
                        last_launch=self.last_launch)
        if info!=self.last:
            scene.atomic_json(self.evidence,info);self.last=info
    def closed(self,*_):
        self.closing=True
        if not self.edge and self.last:
            scene.atomic_json(self.evidence,dict(self.last,mapped=False,last_launch=self.last_launch))
        Gtk.main_quit()

def main(argv=None):
    p=argparse.ArgumentParser();p.add_argument("mode",choices=["edge","window"]);p.add_argument("session",type=Path)
    p.add_argument("--surface");args=p.parse_args(argv)
    path,data=session.get_session(args.session)
    layout=path/"assets"/"layout.json"
    if layout.stat().st_size>64*1024:raise ValueError("compiled layout exceeds manifest bound")
    ui=session.read_json(layout)
    layout_schema.validate(ui)
    if args.mode=="edge":
        sid=next(k for k,v in ui["surfaces"].items() if v["presentation"]=="edge")
    else:
        sid=args.surface or ui["entry"]
        if sid not in ui["surfaces"] or ui["surfaces"][sid]["presentation"]!="window":raise ValueError("not a declared window")
    # At most one ordinary launcher window; persistent control surface doesn't steal focus.
    with (path/("layout-"+args.mode+".lock")).open("a") as lock:
        try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:return 0
        GLib.set_prgname("scenepack.layout-"+args.mode)
        renderer=Renderer(path,data,ui,sid)
        Gtk.main()
    return 0

if __name__=="__main__":sys.exit(main())

