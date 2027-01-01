#!/usr/bin/env python3
"""Trusted GTK3 + Wayland layer-shell hotbar and application inventory.

Only the portable skin's validated pixels and semantic colors enter CSS or
images. Actions are fixed local controls or user-selected installed desktop
entries (never a command or application path from a theme).
"""
from pathlib import Path
import argparse
import hashlib
import os
import sys
import subprocess

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"pack")); sys.path.insert(0,str(ROOT/"linux"))

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gtk, Gdk, GdkPixbuf, GLib, Gio, Pango
import world_session as session
import world_scene as scene
import component_style
import world_visual

def text_label(value,css=""):
    label=Gtk.Label(label=str(value))
    if css: label.get_style_context().add_class(css)
    return label


def btn(label, handler, css=""):
    b=Gtk.Button(label=label)
    if css: b.get_style_context().add_class(css)
    b.connect("clicked",lambda *_:handler())
    return b


def safe_action(action):
    def call():
        try: action()
        except (OSError,ValueError,RuntimeError,subprocess.SubprocessError,GLib.Error) as error:
            print("ScenePack shell action:",str(error)[:200],file=sys.stderr,flush=True)
    return call


class Style:
    def __init__(self,path):
        self.path=path
        self.doc=scene.read_document(path/"assets")
        self.report=session.read_json(path/"ecosystem.json")
        self.scenic=self.report.get("play",{}).get("format")=="scene.play/2" if isinstance(self.report.get("play"),dict) else False
        self.provider=Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),self.provider,Gtk.STYLE_PROVIDER_PRIORITY_USER+1)
        self.phase=None
        self.images=[]
        self.bar=None
        self.dock_evidence=None

    def icon_path(self,role,phase):
        root=self.path/"assets"/"bar-art"
        dark=scene.MODE[phase]=="dark"
        for name in ((role+"-dark",role) if dark else (role,)):
            p=root/(name+".png")
            if p.is_file() and not p.is_symlink(): return p
        return None

    def icon(self,role,fallback):
        image=Gtk.Image()
        self.images.append((image,role,fallback))
        self.fill_image(image,role,fallback,self.phase or "day")
        return image

    def fill_image(self,image,role,fallback,phase):
        p=self.icon_path(role,phase)
        size=40
        dock=self.report.get("native_dock",{}).get(phase,{}).get("style",{})
        if type(dock.get("size")) is int and 16<=dock["size"]<=64:size=dock["size"]
        if p:
            image.set_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(str(p),size,size,True))
        else:
            image.set_from_icon_name(fallback,Gtk.IconSize.DIALOG)
            image.set_pixel_size(size)

    def refresh(self,snap):
        phase=snap["phase"]
        if phase==self.phase: return
        colors=self.doc["phases"][phase]
        base,surface,accent,signal,ink=(colors[r] for r in scene.ROLES)
        art=self.icon_path("dock",phase)
        tile=self.icon_path("slot",phase)
        # One surface hierarchy, not a frame around a frame. Legacy pack art
        # remains available as the icon itself; v4 controls the dock material.
        css=f"""
            window {{ background-color:{base}; color:{ink}; font-family:sans-serif; font-size:13px; }}
            box, grid {{ background-color:transparent; color:{ink}; }}
            .hotbar {{ background-color:{base}; border-top:1px solid alpha({accent},.45); }}
            .inventory {{ background-color:{base}; }}
            .hotbarstrip {{ background-color:{surface}; border:1px solid alpha({accent},.35); border-radius:16px; padding:5px; }}
            .hotbarstrip .slot {{ background-image:none; background-color:transparent; border:1px solid transparent; border-radius:10px; padding:4px 12px; min-width:58px; }}
            .hotbarstrip .slot:hover, .hotbarstrip .slot:focus {{ background-color:alpha({accent},.16); border-color:alpha({accent},.55); }}
            .heading {{ color:{ink}; font-size:19px; font-weight:700; }}
            .brand {{ color:{ink}; font-size:15px; font-weight:700; }}
            .badge {{ color:{accent}; font-size:11px; font-weight:600; }}
            .small {{ color:{ink}; font-size:11px; }}
            .eyebrow {{ color:{accent}; font-size:10px; font-weight:700; }}
            .section {{ background-color:{surface}; border-radius:12px; padding:12px; }}
            .application {{ background-color:{surface}; border-radius:10px; padding:9px 11px; margin-bottom:5px; }}
            .app-name {{ font-weight:600; font-size:14px; }}
            label {{ color:{ink}; }}
            button, entry, list, row, scrolledwindow {{ background-image:none; background-color:{surface}; color:{ink}; border-color:transparent; border-radius:8px; box-shadow:none; }}
            button {{ border:1px solid alpha({accent},.35); padding:6px 10px; }}
            button:hover, button:focus {{ background-color:alpha({accent},.17); border-color:{accent}; }}
            button:disabled {{ background-color:{base}; opacity:.65; }}
            entry {{ border:1px solid alpha({accent},.4); padding:9px; }}
            .workspace {{ border-radius:8px; min-width:25px; padding:4px; }}
            .primary {{ background-color:{accent}; border-color:{accent}; color:{base}; }}
            .primary label {{ color:{base}; }}
            .active {{ background-color:{accent}; color:{base}; }}
            .active label {{ color:{base}; }}
        """
        if not self.report.get("native_dock"):
            if art: css+=f'.hotbarstrip {{ background-image:url("{art.as_uri()}"); background-size:100% 100%; border:0; }}'
            if tile: css+=f'.hotbarstrip .slot {{ background-image:url("{tile.as_uri()}"); background-size:100% 100%; border:0; }}'
        if self.report.get("native_dock"):
            custom,self.dock_evidence=component_style.css_for(self.report["native_dock"][phase],colors,self.path/"assets"/"v4-dock")
            css+=custom
        if self.scenic:
            t=world_visual.tokens(colors,self.report.get("native_dock",{}).get(phase,{}).get("style",{}))
            panel,surface,ink,accent,line,muted,onaccent=(t[k] for k in ("panel","surface","ink","accent","line","muted","onaccent"))
            css+=f"""
                window.hotbar {{background:transparent; border:none; opacity:1;}}
                .hotbar .hotbarstrip, .hotbar .world-badge {{background:alpha({panel},.92); border:1px solid {line}; border-radius:13px; padding:5px 12px;}}
                .hotbar .hotbarstrip .slot {{background:none; border:1px solid transparent; padding:3px 12px; border-radius:9px;}}
                .hotbar .hotbarstrip .slot:hover {{background:alpha({accent},.16); border-color:{accent};}}
                .hotbar label,.inventory label {{color:{ink};}}
                .hotbar .badge,.hotbar .eyebrow,.inventory .badge,.inventory .eyebrow {{color:{accent};}}
                .hotbar button,.inventory button,.inventory entry {{background:transparent; border:1px solid {line}; color:{ink};}}
                .hotbar .active,.inventory .primary {{background:{accent}; color:{onaccent};}}
                .hotbar .active label,.inventory .primary label {{color:{onaccent};}}
                window.inventory {{background:{panel}; color:{ink};}}
                .inventory .section,.inventory .application {{background:alpha({surface},.8); border-bottom:1px solid {line}; border-radius:0;}}
                .inventory .heading {{font-family:serif; font-size:26px;}}
                .inventory list,.inventory row,.inventory scrolledwindow {{background:transparent;}}
            """
        self.provider.load_from_data(css.encode())
        Gtk.Settings.get_default().set_property("gtk-icon-theme-name",self.report["generated"]["icon_themes"][scene.MODE[phase]])
        for image,role,fallback in self.images: self.fill_image(image,role,fallback,phase)
        self.phase=phase

    def snapshot(self):
        snap=session.read_json(self.path/"phase.json")
        if snap["phase"] not in scene.PHASES: raise ValueError("Invalid native shell phase.")
        return snap


class Hotbar:
    def __init__(self,path,data):
        gi.require_version("GtkLayerShell","0.1")
        from gi.repository import GtkLayerShell as layer
        if not layer.is_supported(): raise RuntimeError("This Wayland compositor does not support layer-shell.")
        self.path,self.data=path,data
        self.style=Style(path)
        win=self.win=Gtk.Window(title="ScenePack · Wayfarer hotbar")
        win.get_style_context().add_class("hotbar")
        if self.style.scenic:
            screen=win.get_screen();visual=screen.get_rgba_visual()
            if visual:win.set_visual(visual)
            win.set_app_paintable(True)
        win.set_decorated(False)
        layer.init_for_window(win)
        layer.set_namespace(win,"scenepack-hotbar")
        layer.set_layer(win,layer.Layer.TOP)
        for edge in (layer.Edge.BOTTOM,layer.Edge.LEFT,layer.Edge.RIGHT): layer.set_anchor(win,edge,True)
        layer.auto_exclusive_zone_enable(win)
        active=next((o for o in session.ipc(data["socket"],kind="get_outputs") if o.get("active")),None)
        if active and active.get("rect",{}).get("width",0)>0:
            win.set_default_size(active["rect"]["width"],62)
        if hasattr(layer,"set_keyboard_mode"): layer.set_keyboard_mode(win,layer.KeyboardMode.NONE)
        outer=Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,spacing=12)
        outer.set_margin_top(6); outer.set_margin_bottom(6); outer.set_margin_start(22); outer.set_margin_end(22)
        win.add(outer)
        brand=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=4); brand.set_valign(Gtk.Align.CENTER)
        if self.style.scenic:brand.get_style_context().add_class("world-badge")
        title=text_label(self.style.doc["name"],"brand"); title.set_xalign(0); title.set_ellipsize(Pango.EllipsizeMode.END); title.set_max_width_chars(25)
        brand.pack_start(title,False,False,0)
        self.phase_label=text_label("","badge"); self.phase_label.set_xalign(0); brand.pack_start(self.phase_label,False,False,0)
        outer.pack_start(brand,False,False,0)
        middle=Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,spacing=4); middle.set_halign(Gtk.Align.CENTER)
        middle.get_style_context().add_class("hotbarstrip")
        outer.pack_start(middle,True,True,0)
        self.actions={}
        combined=(path/"combined-world.json").is_file()
        actions=[("1","Terminal","terminal","utilities-terminal",lambda:session.open_terminal(path,data)),
                 ("2","Inventory","grid","applications-utilities",lambda:session.open_catalog(path,data)),
                 ("3","World","home","preferences-desktop",lambda:session.open_catalog(path,data)),
                 ("4","Time","mark","preferences-system",lambda:session.clock_set(path,"auto"))]
        if self.style.scenic:
            actions[2]=("3","Home","home","user-home",lambda:session.ipc(data["socket"],"workspace number 1"))
        if combined:
            actions=[("1","Apps","grid","applications-utilities",lambda:session.explore_request(path,"inventory")),
                     ("2","Quick ring","mark","system-search",lambda:session.explore_request(path,"wheel")),
                     ("3","Garden","home","user-home",lambda:session.explore_request(path,"scene")),
                     ("4","Menu","terminal","preferences-system",lambda:session.explore_request(path,"menu"))]
        for index,name,role,fallback,action in actions:
            b=Gtk.Button(); b.get_style_context().add_class("slot")
            box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=2)
            box.pack_start(self.style.icon(role,fallback),False,False,0)
            box.pack_start(text_label(name,"small"),False,False,0); b.add(box)
            b.set_tooltip_text(name)
            b.connect("clicked",lambda _,fn=safe_action(action):fn())
            middle.pack_start(b,False,False,0);self.actions[name]=b
        right=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=5); right.set_valign(Gtk.Align.CENTER)
        if self.style.scenic:right.get_style_context().add_class("world-badge")
        right.pack_start(text_label("WORKSPACES","eyebrow"),False,False,0)
        row=Gtk.Box(spacing=4); self.workspaces={}
        for n in range(1,4):
            b=btn(str(n),safe_action(lambda n=n:session.ipc(data["socket"],f"workspace number {n}")),"workspace")
            self.workspaces[n]=b; row.pack_start(b,False,False,0)
        right.pack_start(row,False,False,0); outer.pack_end(right,False,False,0)
        win.connect("destroy",Gtk.main_quit)
        win.show_all()
        self.last=None
        self.tick(); GLib.timeout_add(500,self.tick)

    def tick(self):
        try:
            snap=self.style.snapshot()
            self.style.refresh(snap)
            self.phase_label.set_text(snap["phase"].title()+"  ·  "+snap["time"]+("  ·  Preview" if snap["mode"]=="preview" else ""))
            workspaces=session.ipc(self.data["socket"],kind="get_workspaces")
            selected=[w["num"] for w in workspaces if w.get("focused")]
            for n,b in self.workspaces.items():
                ctx=b.get_style_context()
                if n in selected: ctx.add_class("active")
                else: ctx.remove_class("active")
            if self.win.get_mapped() and self.win.get_window():
                art=self.style.icon_path("terminal",snap["phase"])
                native_bg=self.win.get_style_context().get_background_color(Gtk.StateFlags.NORMAL)
                background="#%02X%02X%02X"%(round(native_bg.red*255),round(native_bg.green*255),round(native_bg.blue*255))
                visible_output=next((o for o in session.ipc(self.data["socket"],kind="get_outputs") if o.get("active")),None)
                bottom=visible_output["rect"]["height"] if visible_output else self.win.get_allocated_height()
                action_targets={}
                for name,button in self.actions.items():
                    xy=button.translate_coordinates(self.win,button.get_allocated_width()//2,button.get_allocated_height()//2)
                    if xy and len(xy)>=2:action_targets[name]=[int(xy[-2]),int(bottom-self.win.get_allocated_height()+xy[-1])]
                evidence=dict(mapped=True,phase=snap["phase"],workspace=selected[0] if selected else None,
                              action_targets=action_targets,
                              palette=self.style.doc["phases"][snap["phase"]],
                              icon_sha256=hashlib.sha256(art.read_bytes()).hexdigest() if art else None,
                              width=self.win.get_allocated_width(),height=self.win.get_allocated_height(),
                              v4_dock=self.style.dock_evidence, actual_background=background)
                if evidence!=self.last:
                    scene.atomic_json(self.path/"hotbar.json",evidence); self.last=evidence
        except (OSError,ValueError,RuntimeError,subprocess.SubprocessError):
            # compositor may have shut down; no stale host state is affected.
            return False
        return True


class Catalog:
    def __init__(self,path,data):
        self.path,self.data=path,data
        self.style=Style(path)
        win=self.win=Gtk.Window(title="ScenePack · Inventory")
        win.set_default_size(560,520)
        win.get_style_context().add_class("inventory")
        win.connect("destroy",Gtk.main_quit)
        box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=12)
        for side in ("top","bottom","start","end"): getattr(box,"set_margin_"+side)(20)
        win.add(box)
        intro=Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,spacing=8)
        heading=text_label("Inventory","heading"); heading.set_xalign(0); intro.pack_start(heading,True,True,0)
        self.phase=text_label("","badge"); intro.pack_end(self.phase,False,False,0); box.pack_start(intro,False,False,0)
        subtitle=text_label(self.style.doc["name"],"badge"); subtitle.set_xalign(0); box.pack_start(subtitle,False,False,0)
        clock=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=8);clock.get_style_context().add_class("section")
        action_title=text_label("World time","eyebrow");action_title.set_xalign(0);clock.pack_start(action_title,False,False,0)
        actions=Gtk.Box(spacing=6)
        actions.pack_start(btn("Auto",safe_action(lambda:session.clock_set(path,"auto"))),True,True,0)
        for name,start in scene.schedule_for(self.style.doc):
            when=f"{start//60:02d}:{start%60:02d}"
            actions.pack_start(btn(name.title(),safe_action(lambda when=when:session.clock_set(path,when))),True,True,0)
        clock.pack_start(actions,False,False,0);box.pack_start(clock,False,False,0)
        header=Gtk.Box(spacing=6);local=text_label("INSTALLED APPLICATIONS","eyebrow");local.set_xalign(0);header.pack_start(local,True,True,0)
        header.pack_end(btn("Open terminal",safe_action(lambda:session.open_terminal(path,data)),"primary"),False,False,0);box.pack_start(header,False,False,0)
        self.search=Gtk.SearchEntry(); self.search.set_placeholder_text("Find an installed application")
        box.pack_start(self.search,False,False,0)
        scroll=Gtk.ScrolledWindow(); self.list=Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        scroll.add(self.list); box.pack_start(scroll,True,True,0)
        self.rows=[]
        # Desktop metadata belongs to the actual host's installed app catalog,
        # not the skin. Keep D-Bus activation unsupported in isolated sessions.
        installed=sorted((a for a in Gio.AppInfo.get_all() if a.should_show() and a.get_id()),key=lambda a:(a.get_display_name().casefold(),a.get_id()))
        for app in installed[:160]:
            if not isinstance(app,Gio.DesktopAppInfo): continue
            row=Gtk.ListBoxRow(); item=Gtk.Box(spacing=12);item.get_style_context().add_class("application")
            icon=app.get_icon(); img=Gtk.Image.new_from_gicon(icon,Gtk.IconSize.DIALOG) if icon else Gtk.Image.new_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG)
            img.set_pixel_size(32); item.pack_start(img,False,False,0)
            info=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
            name=app.get_display_name()
            label=text_label(name,"app-name"); label.set_xalign(0); label.set_ellipsize(Pango.EllipsizeMode.END); info.pack_start(label,False,False,0)
            sub=text_label(app.get_id(),"small"); sub.set_xalign(0); sub.set_ellipsize(Pango.EllipsizeMode.END); info.pack_start(sub,False,False,0)
            item.pack_start(info,True,True,0)
            launch=btn("Launch",safe_action(lambda app=app: app.launch([],None)))
            if app.get_boolean("DBusActivatable") or app.get_boolean("Terminal"):
                launch.set_sensitive(False); launch.set_tooltip_text("Requires host D-Bus or terminal launch, not supported here.")
            item.pack_end(launch,False,False,0); row.add(item); self.list.add(row)
            self.rows.append((row,(name+" "+app.get_id()).casefold()))
        if not self.rows: self.list.add(text_label("No installed GUI applications discovered. Terminal and workspace controls are still available."))
        self.search.connect("search-changed",lambda *_:self.list.invalidate_filter())
        self.list.set_filter_func(lambda row: next((self.search.get_text().casefold() in value for rr,value in self.rows if rr==row),True))
        win.show_all()
        self.tick(); GLib.timeout_add(500,self.tick)
    def tick(self):
        try:
            snap=self.style.snapshot(); self.style.refresh(snap)
            self.phase.set_text(snap["phase"].title()+"  ·  "+snap["time"]+("  ·  Preview" if snap["mode"]=="preview" else ""))
        except (OSError,ValueError,RuntimeError): return False
        return True


def main():
    p=argparse.ArgumentParser(); p.add_argument("component",choices=["hotbar","catalog"]); p.add_argument("session",type=Path)
    args=p.parse_args(); path,data=session.get_session(args.session)
    GLib.set_prgname("scenepack."+args.component)
    if args.component=="hotbar": Hotbar(path,data)
    else: Catalog(path,data)
    Gtk.main()

if __name__=="__main__":
    main()
