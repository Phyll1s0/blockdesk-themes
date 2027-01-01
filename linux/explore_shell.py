#!/usr/bin/env python3
"""A real private GTK/Sway exploration desktop for any validated v3/v4 theme.

Pack art is inert PNG and bounded semantic styling. All controls below are
trusted host code; installed application IDs never enter the portable archive.
"""
import argparse
import hashlib
import math
import os
from pathlib import Path
import sys
import time
import subprocess

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"),str(ROOT/"pack")]
sys.dont_write_bytecode=True
import gi
gi.require_version("Gtk","3.0")
gi.require_version("Gdk","3.0")
# Without the foreign cairo bridge GTK silently cannot marshal draw contexts.
gi.require_foreign("cairo")
from gi.repository import Gdk,GdkPixbuf,Gio,GLib,Gtk,Pango
import explore_model as model
import world_scene as scene
import world_session as session
import palette
import world_visual

def label(text="",cls=None):
    w=Gtk.Label(label=str(text));w.set_xalign(0)
    if cls:w.get_style_context().add_class(cls)
    return w

def button(text,fn,cls=""):
    b=Gtk.Button(label=text)
    if cls:b.get_style_context().add_class(cls)
    b.connect("clicked",lambda *_:fn())
    return b

def image_icon(app,size):
    icon=app.get_icon() if app else None
    w=Gtk.Image.new_from_gicon(icon,Gtk.IconSize.DIALOG) if icon else Gtk.Image.new_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG)
    w.set_pixel_size(size)
    return w

def css(colors,part):
    t=world_visual.tokens(colors,part.get("style",{}))
    panel,surface,ink,accent,line,muted,signal,onaccent,radius,font=(t[k] for k in ("panel","surface","ink","accent","line","muted","signal","onaccent","radius","font"))
    ui_font="monospace" if font=="monospace" else "sans-serif"
    pixel=part.get("style",{}).get("shape")=="pixel"
    frame=ink if pixel else line
    return f"""
    window.scene-explorer {{ background:{panel}; color:{ink}; font-family:{ui_font}; font-size:13px; }}
    .scene-explorer box, .scene-explorer viewport, .scene-explorer grid, .scene-explorer scrolledwindow {{ background:transparent; }}
    .scene-explorer label {{color:{ink};}}
    .scene-explorer .sheet {{background:alpha({panel},.91); border:1px solid alpha({line},.85); border-radius:{radius}px; padding:18px;}}
    .scene-explorer .hud {{background:alpha({panel},.89); border:1px solid alpha({line},.65); border-radius:{radius}px; padding:8px 12px;}}
    .scene-explorer .header {{font-size:30px; font-family:serif; font-weight:600; color:#FFF8E9; text-shadow:0 1px 3px #0A1519;}}
    .scene-explorer .eyebrow {{font-size:10px; font-weight:700; color:{accent}; letter-spacing:1.6px;}}
    .scene-explorer .muted {{font-size:12px; font-weight:400; color:{muted};}}
    .scene-explorer .title {{font-size:21px; font-family:serif; font-weight:600;}}
    .scene-explorer .rule {{background:alpha({line},.7); min-height:1px;}}
    .scene-explorer button {{background-image:none; background:transparent; color:{ink}; border:1px solid transparent; border-radius:{max(2,radius-4)}px; padding:8px 12px; box-shadow:none; text-shadow:none;}}
    .scene-explorer button label {{color:{ink};}}
    .scene-explorer button:hover, .scene-explorer button:focus {{background:alpha({accent},.11); border-color:{accent};}}
    .scene-explorer .accent {{background:{accent}; border-color:{accent}; color:{onaccent}; font-weight:700;}}
    .scene-explorer .accent label {{color:{onaccent};}}
    .scene-explorer .accent:hover, .scene-explorer .accent:focus {{background:{accent}; border-color:{ink};}}
    .scene-explorer button:disabled {{opacity:.4;}}
    .scene-explorer entry {{background:alpha({surface},.96); color:{ink}; border:1px solid {line}; border-radius:{radius}px; padding:9px;}}
    .scene-explorer entry:focus {{border-color:{accent}; box-shadow:none;}}
    .scene-explorer combobox button {{padding:6px 9px; border-color:{line};}}
    .scene-explorer .hotspot {{background:transparent; border:1px solid transparent; box-shadow:none; padding:0;}}
    .scene-explorer .hotspot:hover, .scene-explorer .hotspot:focus {{background:alpha({panel},.50); border:1px solid {accent};}}
    .scene-explorer .tile {{background:transparent; border:1px solid transparent; border-radius:{radius}px; padding:5px;}}
    .scene-explorer .tile:hover {{background:alpha({accent},.10); border-color:{line};}}
    .scene-explorer .tile:selected {{background:alpha({accent},.22); border-color:{accent};}}
    .scene-explorer .tile:focus {{border-color:{signal};}}
    .scene-explorer flowbox {{background:transparent;}}
    .scene-explorer .wheel-slot {{border-radius:38px; background:alpha({panel},.93); border:1px solid {line};}}
    .scene-explorer .wheel-selected {{background:alpha({surface},.98); border:2px solid {accent};}}
    .scene-explorer .wheel-selected label {{color:{accent};}}
    .scene-explorer .wheel-center {{background:alpha({panel},.96); border:1px solid {line}; border-radius:{radius}px; padding:12px;}}
    .scene-explorer .pixel-slot {{ background:{surface}; border:2px solid {frame}; border-radius:0; padding:4px 6px; min-width:37px; }}
    .scene-explorer .pixel-slot:hover, .scene-explorer .pixel-slot:focus {{border-color:{accent};background:{panel};}}
    .scene-explorer .menu-item {{border-bottom:1px solid alpha({line},.55); border-radius:0; padding:11px 0;}}
    """

class Art(Gtk.DrawingArea):
    def __init__(self,contain=False,shade=0,wheel=False):
        super().__init__();self.pix=None;self.contain=contain;self.shade=shade;self.wheel=wheel;self.tokens=None;self.connect_after("draw",self.draw_art)
    def set_file(self,p):
        self.pix=GdkPixbuf.Pixbuf.new_from_file(str(p));self.queue_draw()
    def draw_art(self,_,cr):
        if self.pix:
            w,h=self.get_allocated_width(),self.get_allocated_height()
            self.render(cr,w,h,self.pix,self.contain)
            if self.shade:
                import cairo
                # A directional cinematic scrim; art remains visible around
                # controls and behind their transparent edges.
                color=palette.rgb(self.tokens["panel"]) if self.tokens else (15,24,30)
                r,g,b=(v/255 for v in color)
                grad=cairo.LinearGradient(0,0,w,h*.6)
                for stop,alpha in ((0,min(.92,self.shade+.09)),(.52,self.shade*.72),(1,self.shade*.29)):
                    grad.add_color_stop_rgba(stop,r,g,b,alpha)
                cr.set_source(grad);cr.paint()
            if self.wheel:
                r,g,b=(v/255 for v in palette.rgb(self.tokens["accent"] if self.tokens else "#D9C38D"))
                cx,cy=w/2,h/2
                cr.set_source_rgba(r,g,b,.5);cr.set_line_width(1)
                for radius in (184,193):
                    cr.arc(cx,cy,radius,0,2*math.pi);cr.stroke()
                for i in range(32):
                    a=i*math.pi/16
                    start=198 if i%4==0 else 195
                    cr.move_to(cx+start*math.cos(a),cy+start*math.sin(a));cr.line_to(cx+203*math.cos(a),cy+203*math.sin(a));cr.stroke()
        return False
    @staticmethod
    def render(cr,w,h,pix,contain=False):
        iw,ih=pix.get_width(),pix.get_height()
        if contain:
            s=min(w/iw,h/ih);x=(w-iw*s)/2;y=(h-ih*s)/2
        else:
            x,y,rw,rh=model.cover_rect(w,h,iw,ih);s=rw/iw
        cr.save();cr.rectangle(0,0,w,h);cr.clip();cr.translate(x,y);cr.scale(s,s)
        Gdk.cairo_set_source_pixbuf(cr,pix,0,0);cr.paint();cr.restore()

class Explorer:
    def __init__(self,path,data):
        self.path=path;self.data=data;self.doc=scene.read_document(path/"assets")
        self.spec=session.read_json(path/"assets/explore.json")
        self.combined=(path/"combined-world.json").is_file();self.pixel=False
        self.phase=None;self.mode="scene";self.hidden=False;self.pending=False
        self.last_request=None;self.last_evidence=None;self.last_launch=None;self.return_workspace=None
        self.icon_size=42;self.tile_icons=[]
        self.visible_apps=[];self.selected_id=None;self.page=0;self.wheel_index=0;self.pick_slot=None
        self.apps={}
        for app in sorted(Gio.AppInfo.get_all(),key=lambda a:(a.get_display_name().casefold(),a.get_id() or "")):
            if len(self.apps)==400:break
            if not isinstance(app,Gio.DesktopAppInfo) or not app.should_show() or not model.DESKTOP_ID.fullmatch(app.get_id() or ""):continue
            if app.get_boolean("DBusActivatable") or app.get_boolean("Terminal"):continue
            self.apps.setdefault(app.get_id(),app)
        self.slotfile=path/"explore-slots.json"
        pref=path/"explore-preferences.json"
        if pref.exists():
            self.slotfile=model.prefs_file(Path(session.read_json(pref)["directory"]),self.spec["theme_id"])
        self.slots=model.read_slots(self.slotfile,self.apps)
        # Do not create or change local prefs just by opening a theme.
        self.preference_error=None
        self.win=Gtk.Window(title="ScenePack Explorer");self.win.set_decorated(False);self.win.set_default_size(1160,660);self.win.fullscreen()
        self.win.get_style_context().add_class("scene-explorer")
        self.win.connect("delete-event",self.close_view);self.win.connect("key-press-event",self.key)
        self.provider=Gtk.CssProvider();Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),self.provider,Gtk.STYLE_PROVIDER_PRIORITY_USER+2)
        self.stack=Gtk.Stack();self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE);self.stack.set_transition_duration(120)
        self.win.add(self.stack);self.art=Art();self.page_arts=[];self.hot_buttons=[];self.hud_widgets=[]
        self.build_scene();self.build_inventory();self.build_wheel();self.build_map();self.build_menu()
        self.win.show_all();self.stack.set_visible_child_name("scene")
        if self.combined:self.win.hide()
        self.tick();GLib.timeout_add(200,self.tick)
    def overlay(self,art):
        o=Gtk.Overlay();o.add(art);return o
    def panel(self,cls="sheet",spacing=8,vertical=True):
        w=Gtk.Box(orientation=Gtk.Orientation.VERTICAL if vertical else Gtk.Orientation.HORIZONTAL,spacing=spacing)
        w.get_style_context().add_class(cls);return w
    def heading(self,eyebrow,title):
        box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=2)
        box.pack_start(label(eyebrow,"eyebrow"),False,False,0);box.pack_start(label(title,"header"),False,False,0)
        return box
    def margins(self,w,n):
        for side in ("top","bottom","start","end"):getattr(w,"set_margin_"+side)(n)
    def make_frame(self,title,mode,shade=.72):
        art=Art(shade=shade);self.page_arts.append(art)
        root=self.overlay(art)
        box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=14);self.margins(box,30)
        header=Gtk.Box(spacing=12)
        header.pack_start(self.heading("W O R L D   /   "+mode.upper(),title),True,True,0)
        self.phase_labels.append(label("","eyebrow"));phase_badge=self.panel("hud",0);phase_badge.pack_start(self.phase_labels[-1],False,False,0);header.pack_start(phase_badge,False,False,0)
        header.pack_end(button("Esc   Return",lambda:self.show("scene"),"hud"),False,False,0)
        box.pack_start(header,False,False,0)
        root.add_overlay(box);self.stack.add_named(root,mode)
        return box
    @staticmethod
    def rule():
        rule=Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL);rule.get_style_context().add_class("rule");return rule
    def build_scene(self):
        self.phase_labels=[]
        root=self.overlay(self.art);self.hot=root
        self.art.connect("size-allocate",lambda *_:self.place_hotspots())
        title=self.panel("hud");title.set_halign(Gtk.Align.START);title.set_valign(Gtk.Align.START);self.margins(title,18)
        title.pack_start(label("W O R L D   /   E X P L O R E","eyebrow"),False,False,0)
        world_name=label(self.doc["name"],"title");world_name.set_max_width_chars(32);world_name.set_ellipsize(Pango.EllipsizeMode.END);title.pack_start(world_name,False,False,0)
        self.scene_clock=label("","muted");title.pack_start(self.scene_clock,False,False,0)
        root.add_overlay(title);self.hud_widgets.append(title)
        self.rail=self.panel("hud",6);self.rail.set_halign(Gtk.Align.END);self.rail.set_valign(Gtk.Align.CENTER);self.rail.set_margin_end(18)
        root.add_overlay(self.rail);self.hud_widgets.append(self.rail);self.refresh_rail()
        hint=self.hint=self.panel("hud",3,False);hint.set_halign(Gtk.Align.CENTER);hint.set_valign(Gtk.Align.END);hint.set_margin_bottom(18)
        for text,view in (("B  Apps","inventory"),("Tab  Wheel","wheel"),("M  Map","map"),("Esc  Menu","menu")):
            hint.pack_start(button(text,lambda view=view:self.show(view)),False,False,0)
        hint.pack_start(button("H  Hide",self.toggle_hud),False,False,0)
        root.add_overlay(hint);self.hud_widgets.append(hint)
        self.stack.add_named(root,"scene")
    def refresh_rail(self):
        for old in self.rail.get_children():self.rail.remove(old)
        for index in range(8 if self.pixel else 4):
            key=self.slots[index];app=self.apps.get(key)
            b=button("",lambda i=index:self.activate_slot(i),"pixel-slot" if self.pixel else "")
            b.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
            b.connect("button-press-event",lambda _,event,i=index:self.replace_slot(event,i))
            b.set_tooltip_text((app.get_display_name() if app else "Assign shortcut")+" · "+str(index+1))
            b.set_label(str(index+1));box=Gtk.Box(spacing=5)
            box.pack_start(label(str(index+1),"eyebrow"),False,False,0)
            box.pack_start(image_icon(app,32) if app else label("+","title"),False,False,0)
            b.remove(b.get_child());b.add(box);self.rail.pack_start(b,False,False,0)
        if self.pixel:
            apps=button("9  Apps",lambda:self.show("inventory"),"pixel-slot");self.rail.pack_start(apps,False,False,0)
        self.rail.show_all()
        if self.hidden:self.rail.hide()
    def replace_slot(self,event,index):
        if event.button==3:self.assign(index);return True
        return False
    def rail_layout(self,pixel):
        if self.pixel==pixel:return
        self.pixel=pixel
        self.rail.set_orientation(Gtk.Orientation.HORIZONTAL if pixel else Gtk.Orientation.VERTICAL)
        self.rail.set_halign(Gtk.Align.CENTER if pixel else Gtk.Align.END)
        self.rail.set_valign(Gtk.Align.END if pixel else Gtk.Align.CENTER)
        self.rail.set_margin_end(0 if pixel else 18);self.rail.set_margin_bottom(18 if pixel else 0)
        self.hint.set_margin_bottom(96 if pixel else 18)
        self.refresh_rail()
    def place_hotspots(self):
        if not self.art.pix or not self.phase:return
        rows=self.spec["phases"][self.phase]["hotspots"]
        if rows!=getattr(self,"hot_rows",None):
            self.hot_rows=rows
            for w in self.hot_buttons:self.hot.remove(w)
            self.hot_buttons=[]
            for row in rows:
                known=model.ACTIONS.get(row["action"])
                b=button("",lambda a=row["action"]:self.hot_action(a),"hotspot")
                b.set_tooltip_text(known[1] if known else "Unavailable in Linux: "+row["action"])
                b.set_halign(Gtk.Align.START);b.set_valign(Gtk.Align.START)
                self.hot.add_overlay(b);self.hot.reorder_overlay(b,0);self.hot_buttons.append(b)
        w,h=self.art.get_allocated_width(),self.art.get_allocated_height()
        if w<12 or h<12:return
        for row,b in zip(rows,self.hot_buttons):
            pos=model.visible_rect(row["rect"],w,h,self.art.pix.get_width(),self.art.pix.get_height())
            if pos:
                x,y,ww,hh=pos
                if (b.get_allocated_width(),b.get_allocated_height())!=(ww,hh):b.set_size_request(ww,hh)
                self.move_overlay(b,x,y);b.set_visible(not self.hidden)
            else:b.hide()
    def toggle_hud(self):
        self.hidden=not self.hidden
        for widget in self.hud_widgets+self.hot_buttons:widget.set_visible(not self.hidden)
    def build_inventory(self):
        page=self.make_frame("The application album","inventory")
        controls=self.panel("hud",8,False)
        self.search=Gtk.SearchEntry();self.search.set_placeholder_text("Find installed application");controls.pack_start(self.search,True,True,0)
        self.category=Gtk.ComboBoxText()
        for name in model.CATEGORIES:self.category.append_text(name)
        self.category.set_active(0);controls.pack_start(self.category,False,False,0)
        self.sort=Gtk.ComboBoxText()
        for name in ("Favorites / running","Name A–Z","Name Z–A","Category"):self.sort.append_text(name)
        self.sort.set_active(0);controls.pack_start(self.sort,False,False,0)
        self.page_label=label("","muted");controls.pack_start(self.page_label,False,False,0)
        controls.pack_end(button("Next ›",lambda:self.turn(1)),False,False,0);controls.pack_end(button("‹ Previous",lambda:self.turn(-1)),False,False,0)
        page.pack_start(controls,False,False,0)
        body=Gtk.Box(spacing=18);body.set_valign(Gtk.Align.START);page.pack_start(body,True,True,0)
        grid_panel=self.panel("sheet",14);grid_panel.set_valign(Gtk.Align.START);body.pack_start(grid_panel,True,True,0)
        grid_panel.pack_start(label("YOUR COLLECTION","eyebrow"),False,False,0)
        grid_panel.pack_start(self.rule(),False,False,0)
        self.flow=Gtk.FlowBox(selection_mode=Gtk.SelectionMode.SINGLE)
        self.flow.set_activate_on_single_click(False);self.flow.set_column_spacing(6);self.flow.set_row_spacing(6)
        self.flow.set_valign(Gtk.Align.START);self.flow.set_homogeneous(True);self.flow.set_min_children_per_line(3);self.flow.set_max_children_per_line(6);self.flow.set_halign(Gtk.Align.START)
        scroll=Gtk.ScrolledWindow();scroll.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC);scroll.add(self.flow);scroll.set_propagate_natural_height(True);scroll.set_max_content_height(344);self.album_scroll=scroll;grid_panel.pack_start(scroll,False,True,0)
        grid_panel.pack_start(label("Double-click to open  ·  Search to narrow your collection","muted"),False,False,0)
        self.details=self.panel("sheet",12);self.details.set_size_request(272,-1);self.details.set_valign(Gtk.Align.START);body.pack_start(self.details,False,False,0)
        self.selection_hint=label("","eyebrow");self.details.pack_start(self.selection_hint,False,False,0)
        self.details.pack_start(self.rule(),False,False,0)
        self.detail_icon=Gtk.Image();self.detail_icon.set_halign(Gtk.Align.START);self.details.pack_start(self.detail_icon,False,False,6)
        self.detail_name=label("","title");self.detail_name.set_max_width_chars(25);self.detail_name.set_ellipsize(Pango.EllipsizeMode.END);self.details.pack_start(self.detail_name,False,False,0)
        self.detail_desc=label();self.detail_desc.set_line_wrap(True);self.detail_desc.set_max_width_chars(28);self.details.pack_start(self.detail_desc,False,False,0)
        self.detail_id=label("","muted");self.detail_id.set_max_width_chars(28);self.detail_id.set_ellipsize(Pango.EllipsizeMode.END);self.details.pack_start(self.detail_id,False,False,0)
        self.detail_run=label("","muted");self.details.pack_start(self.detail_run,False,False,0)
        self.launch_button=button("Open selected",self.use_selected,"accent");self.details.pack_start(self.rule(),False,False,0);self.details.pack_start(self.launch_button,False,False,0)
        self.pin_button=button("Pin in first free slot",self.pin_selected);self.details.pack_start(self.pin_button,False,False,0)
        self.flow.connect("selected-children-changed",self.changed_selection)
        self.flow.connect("child-activated",lambda *_:self.use_selected())
        self.search.connect("search-changed",lambda *_:self.filter_apps(True))
        self.search.connect("activate",lambda *_:self.use_selected())
        self.category.connect("changed",lambda *_:self.filter_apps(True))
        self.sort.connect("changed",lambda *_:self.filter_apps(True))
        self.filter_apps()
    def filter_apps(self,reset=False):
        if reset:self.page=0
        term=self.search.get_text().casefold();cat=self.category.get_active_text()
        self.filtered=[key for key,app in self.apps.items() if (cat=="All" or model.category(app.get_categories())==cat) and term in (app.get_display_name()+" "+key).casefold()]
        # Pinned first; real installed desktop IDs, never synthetic app names.
        def name(k):return (self.apps[k].get_display_name().casefold(),k)
        order=self.sort.get_active()
        if order in (1,2):self.filtered.sort(key=name,reverse=order==2)
        elif order==3:self.filtered.sort(key=lambda k:(model.category(self.apps[k].get_categories()),*name(k)))
        else:self.filtered.sort(key=lambda k:(k not in self.slots,self.slots.index(k) if k in self.slots else 8,k not in getattr(self,"running",set()),*name(k)))
        self.page=max(0,min(self.page,max(0,(len(self.filtered)-1)//40)))
        self.visible_apps=self.filtered[self.page*40:(self.page+1)*40];self.selected_id=None
        for child in self.flow.get_children():self.flow.remove(child)
        self.tile_icons=[]
        for key in self.visible_apps:
            app=self.apps[key];tile=Gtk.FlowBoxChild();tile.get_style_context().add_class("tile");tile.set_size_request(110,86)
            box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
            icon=image_icon(app,self.icon_size);self.tile_icons.append(icon);box.pack_start(icon,False,False,0)
            text=label(app.get_display_name(),"muted");text.set_xalign(.5);text.set_max_width_chars(11);text.set_ellipsize(Pango.EllipsizeMode.END)
            box.pack_start(text,False,False,0);tile.add(box);tile.set_tooltip_text(app.get_display_name());self.flow.add(tile)
        self.flow.show_all()
        # A tiny application set is a shelf, not a sprawling empty dashboard.
        # It can still scroll when the output is narrow.
        self.album_scroll.set_max_content_height(min(344,max(98,98*math.ceil(len(self.visible_apps)/6))))
        self.page_label.set_text(f"{self.page+1} / {max(1,(len(self.filtered)+39)//40)}   ·   {len(self.filtered)} apps")
        if self.visible_apps:self.flow.select_child(self.flow.get_child_at_index(0))
        else:self.detail()
    def turn(self,amount):
        self.page+=amount;self.filter_apps()
    def changed_selection(self,*_):
        children=self.flow.get_selected_children()
        self.selected_id=self.visible_apps[children[0].get_index()] if children and 0<=children[0].get_index()<len(self.visible_apps) else None
        self.detail()
    def detail(self):
        app=self.apps.get(self.selected_id)
        self.selection_hint.set_text("ASSIGN SLOT "+str(self.pick_slot+1) if self.pick_slot is not None else "SELECTED APPLICATION")
        self.detail_name.set_text(app.get_display_name() if app else "No matching application")
        self.detail_desc.set_text((app.get_description() or model.category(app.get_categories()))[:300] if app else "Try another category or query.")
        self.detail_id.set_text(model.category(app.get_categories()) if app else "")
        self.detail_icon.set_from_gicon(app.get_icon(),Gtk.IconSize.DIALOG) if app and app.get_icon() else self.detail_icon.set_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG)
        self.detail_icon.set_pixel_size(64)
        self.detail_run.set_text("●  Running" if self.selected_id in getattr(self,"running",set()) else "○  Installed on this device")
        self.launch_button.set_label("Assign shortcut (no launch)" if self.pick_slot is not None else "Open selected")
        self.launch_button.set_sensitive(app is not None);self.pin_button.set_visible(self.pick_slot is None);self.pin_button.set_sensitive(app is not None and None in self.slots and self.selected_id not in self.slots)
    def pin_selected(self):
        if self.selected_id and self.selected_id not in self.slots and None in self.slots:
            self.set_slot(self.slots.index(None),self.selected_id);self.detail()
    def set_slot(self,index,key):
        if key is not None and key not in self.apps:return
        updated=model.assign_slot(self.slots,index,key)
        try:model.save_slots(self.slotfile,updated)
        except (OSError,ValueError) as err:
            self.preference_error="Shortcut not saved: "+str(err);return
        self.slots=updated;self.preference_error=None
        self.refresh_rail();self.refresh_wheel()
    def use_selected(self):
        if self.selected_id not in self.apps:return
        if self.pick_slot is not None:
            self.set_slot(self.pick_slot,self.selected_id)
            if self.preference_error:self.selection_hint.set_text(self.preference_error[:90]);return
            self.pick_slot=None;self.show("wheel");return
        self.launch(self.selected_id)
    def build_wheel(self):
        self.wheel_art=Art(shade=.5,wheel=True);root=self.overlay(self.wheel_art)
        shade=Gtk.Fixed();shade.set_size_request(466,466)
        shade.set_halign(Gtk.Align.CENTER);shade.set_valign(Gtk.Align.CENTER)
        root.add_overlay(shade);self.wheel_area=shade
        self.wheel_buttons=[]
        self.center=self.panel("wheel-center",6);self.center.set_size_request(190,166)
        self.wheel_title=label("","title");self.wheel_title.set_max_width_chars(16);self.wheel_title.set_ellipsize(Pango.EllipsizeMode.END);self.center.pack_start(self.wheel_title,False,False,0)
        self.center.pack_start(label("Arrows select · Enter opens","muted"),False,False,0)
        self.center.pack_start(button("Open / assign",lambda:self.activate_slot(self.wheel_index),"accent"),False,False,0)
        edits=Gtk.Box(spacing=3)
        edits.pack_start(button("Replace",lambda:self.assign(self.wheel_index)),True,True,0)
        edits.pack_start(button("Clear",lambda:self.set_slot(self.wheel_index,None)),True,True,0)
        self.center.pack_start(edits,False,False,0);shade.put(self.center,138,150)
        for i in range(8):
            b=button("",lambda i=i:self.activate_slot(i),"wheel-slot")
            b.set_size_request(76,76)
            a=i*math.pi/4-math.pi/2
            shade.put(b,round(233+184*math.cos(a)-38),round(233+184*math.sin(a)-38))
            b.connect("enter-notify-event",lambda _,__,i=i:self.select_wheel(i))
            self.wheel_buttons.append(b)
        heading=self.heading("W O R L D   /   S H O R T C U T S","The quick ring")
        heading.set_halign(Gtk.Align.START);heading.set_valign(Gtk.Align.START);self.margins(heading,30);root.add_overlay(heading)
        back=button("Esc  Return",lambda:self.show("scene"),"hud")
        back.set_halign(Gtk.Align.END);back.set_valign(Gtk.Align.START);self.margins(back,30);root.add_overlay(back)
        self.stack.add_named(root,"wheel");self.refresh_wheel()
    @staticmethod
    def move_overlay(child,x,y):
        if child.get_margin_start()!=x:child.set_margin_start(x)
        if child.get_margin_top()!=y:child.set_margin_top(y)
    def refresh_wheel(self):
        for i,b in enumerate(self.wheel_buttons):
            if b.get_child():b.remove(b.get_child())
            app=self.apps.get(self.slots[i]);box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=2)
            if app:box.pack_start(image_icon(app,35),False,False,0)
            else:
                plus=label("+","title");plus.set_xalign(.5);box.pack_start(plus,False,False,0)
            t=label(str(i+1),"muted");t.set_xalign(.5);box.pack_start(t,False,False,0);b.add(box);b.show_all()
        self.select_wheel(self.wheel_index)
    def select_wheel(self,i):
        self.wheel_index=i%8
        for j,b in enumerate(self.wheel_buttons):
            ctx=b.get_style_context()
            if j==self.wheel_index:ctx.add_class("wheel-selected")
            else:ctx.remove_class("wheel-selected")
        app=self.apps.get(self.slots[self.wheel_index]);self.wheel_title.set_text(app.get_display_name() if app else f"Empty slot {self.wheel_index+1}")
    def assign(self,i):
        self.pick_slot=i;self.show("inventory",keep_pick=True)
    def activate_slot(self,i):
        self.select_wheel(i)
        if self.slots[i]:self.launch(self.slots[i])
        else:self.assign(i)
    def build_map(self):
        root=self.make_frame("The world atlas","map",.88)
        split=Gtk.Box(spacing=14);root.pack_start(split,True,True,0)
        self.map_art=Art(contain=True);self.map_art.set_size_request(320,230)
        picture=self.overlay(self.map_art);self.map_fixed=picture
        split.pack_start(picture,True,True,0)
        self.map_panel=self.panel("sheet",10);self.map_panel.set_valign(Gtk.Align.START)
        side_scroll=Gtk.ScrolledWindow();side_scroll.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC)
        side_scroll.set_size_request(270,-1);side_scroll.add(self.map_panel);split.pack_start(side_scroll,False,False,0)
        self.map_art.connect("size-allocate",lambda *_:self.place_map())
        self.map_buttons=[]
    def refresh_map(self):
        rows=self.spec["phases"][self.phase]["hotspots"]
        for row,child in self.map_buttons:self.map_fixed.remove(child)
        for child in self.map_panel.get_children():self.map_panel.remove(child)
        chart=self.spec["phases"][self.phase].get("launcher",{}).get("assets",{}).get("map")
        if chart:
            pic=Gtk.Image.new_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(str(self.path/"assets"/"explore-art"/Path(chart).name),220,160,True))
            self.map_panel.pack_start(pic,False,False,0)
            self.map_panel.pack_start(label("AUTHORED CHART  ·  REFERENCE","eyebrow"),False,False,0)
        self.map_panel.pack_start(label("VISIBLE WORLD ENTRIES","eyebrow"),False,False,0)
        self.map_buttons=[]
        for i,row in enumerate(rows):
            known=model.ACTIONS.get(row["action"])
            action,labelstr=known if known else ("unsupported",row["action"]+" · unavailable")
            a=button(f"{i+1:02d}   {labelstr}",lambda a=row["action"]:self.hot_action(a))
            a.set_sensitive(action!="unsupported");self.map_panel.pack_start(a,False,False,0)
            b=button(str(i+1),lambda a=row["action"]:self.hot_action(a),"accent")
            b.set_sensitive(action!="unsupported");b.set_halign(Gtk.Align.START);b.set_valign(Gtk.Align.START);self.map_fixed.add_overlay(b);self.map_buttons.append((row,b))
        self.map_panel.show_all();self.map_fixed.show_all();self.place_map()
    def place_map(self):
        if not self.map_art.pix:return
        w,h=self.map_art.get_allocated_width(),self.map_art.get_allocated_height()
        if w<20 or h<20:return
        for row,b in self.map_buttons:
            pos=model.visible_rect(row["rect"],w,h,self.map_art.pix.get_width(),self.map_art.pix.get_height(),contain=True)
            if pos:x,y,rw,rh=pos;self.move_overlay(b,max(0,x+rw//2-14),max(0,y+rh//2-14));b.show()
            else:b.hide()
    def build_menu(self):
        root=self.make_frame("A moment of quiet","menu",.72)
        body=Gtk.Box(spacing=24);root.pack_start(body,True,True,0)
        side=self.panel("sheet",12);side.set_size_request(340,-1);side.set_valign(Gtk.Align.START);body.pack_start(side,False,False,0)
        identity=Gtk.Box(spacing=12);self.menu_icon=Gtk.Image();identity.pack_start(self.menu_icon,False,False,0)
        info=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
        info.pack_start(label("CURRENT WORLD","eyebrow"),False,False,0)
        world_name=label(self.doc["name"],"title");world_name.set_max_width_chars(21);world_name.set_ellipsize(Pango.EllipsizeMode.END);info.pack_start(world_name,False,False,0)
        identity.pack_start(info,True,True,0);side.pack_start(identity,False,False,0);side.pack_start(self.rule(),False,False,0)
        for icon,title,key,view in (("▦","Application album","B","inventory"),("◉","Quick ring","Tab","wheel"),("◇","World atlas","M","map"),("↶","Return to world","Esc","scene")):
            b=button("",lambda view=view:self.show(view),"menu-item")
            row=Gtk.Box(spacing=12);row.pack_start(label(icon,"title"),False,False,0);row.pack_start(label(title),True,True,0);row.pack_end(label(key,"muted"),False,False,0)
            b.remove(b.get_child());b.add(row);side.pack_start(b,False,False,0)
        side.pack_start(label("WORLD TIME","eyebrow"),False,False,0)
        row=Gtk.Box(spacing=2);side.pack_start(row,False,False,0)
        row.pack_start(button("Auto",lambda:session.clock_set(self.path,"auto")),True,True,0)
        for name,start in scene.schedule_for(self.doc):
            row.pack_start(button(name.title(),lambda start=start:session.clock_set(self.path,f"{start//60:02d}:{start%60:02d}")),True,True,0)
        side.pack_start(button("Leave the scene / use apps",self.hide_view,"accent"),False,False,0)
        side.pack_start(label("Private session · Super+Shift+E exits","muted"),False,False,0)
        # Keep the scenic right-hand side as deliberate negative space.
        self.menu_art=self.page_arts[-1]
    def hot_action(self,action):
        row=model.ACTIONS.get(action)
        if not row:return
        target=row[0]
        if target=="terminal":self.launch(None)
        elif target=="light":
            start=self.doc["schedule"]["night" if self.phase=="day" else "day"]
            session.clock_set(self.path,f"{start//60:02d}:{start%60:02d}")
        elif target in model.LOCAL_ROLES:
            kind,value,category=model.LOCAL_ROLES[target]
            app=None
            try:
                if kind=="mime":app=Gio.AppInfo.get_default_for_type(value,False)
                elif kind=="scheme":app=Gio.AppInfo.get_default_for_uri_scheme(value)
            except GLib.Error:pass
            # A click on a known file/browser/book hotspot can open the
            # locally registered eligible default. If there is no safe
            # matching default, show choices instead of guessing an executable.
            if app and app.get_id() in self.apps:self.launch(app.get_id())
            else:
                self.show("inventory")
                self.category.set_active(model.CATEGORIES.index(category))
        else:self.show(target)
    def hide_view(self):
        self.pending=False;self.win.hide()
    def close_view(self,*_):
        self.hide_view();return True
    def show(self,mode,keep_pick=False,activate=True):
        if mode not in model.VIEWS:return
        if self.combined and mode=="scene":
            self.mode="scene";self.pick_slot=None;self.hide_view()
            try:session.ipc(self.data["socket"],"workspace number 1")
            except (RuntimeError,ValueError,OSError):pass
            return
        if not keep_pick:self.pick_slot=None
        self.mode=mode;self.stack.set_visible_child_name(mode)
        if mode=="inventory":
            self.category.set_active(0);self.search.set_text("");self.filter_apps(True)
        if mode=="wheel":self.refresh_wheel()
        if mode=="map" and self.phase:self.refresh_map()
        if not self.win.get_visible():self.win.show()
        if activate:
            self.win.present()
            # Only the fixed trusted window identifier is sent to Sway.
            try:session.ipc(self.data["socket"],'[app_id="^scenepack.explorer$"] focus')
            except (RuntimeError,ValueError,OSError):pass
        if mode=="inventory":self.search.grab_focus()
        else:self.win.set_focus(None)
    def key(self,_,ev):
        key=Gdk.keyval_name(ev.keyval) or ""
        if key=="Escape":self.show("menu" if self.mode=="scene" else "scene");return True
        if self.mode=="inventory":
            if key in ("Up","Down","Left","Right") and not isinstance(self.win.get_focus(),Gtk.Entry):
                children=self.flow.get_selected_children();i=children[0].get_index() if children else 0
                # Actual GTK tile row allocations, not an assumed eight columns.
                tiles=self.flow.get_children()
                columns=sum(1 for w in tiles if tiles and abs(w.get_allocation().y-tiles[0].get_allocation().y)<5) or 1
                offs={"Left":-1,"Right":1,"Up":-columns,"Down":columns}[key]
                if self.visible_apps:
                    c=self.flow.get_child_at_index(max(0,min(len(self.visible_apps)-1,i+offs)));self.flow.select_child(c);c.grab_focus()
                return True
            if key in ("Return","KP_Enter") and not isinstance(self.win.get_focus(),Gtk.Button):self.use_selected();return True
            return False
        if key.lower()=="b" or self.pixel and key.lower() in ("e","9"):self.show("inventory");return True
        if self.pixel and self.mode=="scene" and key in tuple("12345678"):
            self.activate_slot(int(key)-1);return True
        if key=="Tab":self.show("wheel" if self.mode!="wheel" else "scene");return True
        if key.lower()=="m":self.show("map");return True
        if key.lower()=="h" and self.mode=="scene":self.toggle_hud();return True
        if self.mode=="wheel":
            if key in ("Right","Down","Left","Up"):self.select_wheel(self.wheel_index+(1 if key in ("Right","Down") else -1));return True
            if key in ("Return","KP_Enter") and not isinstance(self.win.get_focus(),Gtk.Button):self.activate_slot(self.wheel_index);return True
        return False
    def launch(self,key):
        if key is not None and key not in self.apps:return
        try:
            ws=session.ipc(self.data["socket"],kind="get_workspaces");self.return_workspace=next((w["num"] for w in ws if w["focused"]),None)
            self.launch_workspace=self.return_workspace
            if self.combined and self.return_workspace==1:
                self.launch_workspace=2
                session.ipc(self.data["socket"],"workspace number 2")
            self.before_launch={w["id"] for w in session.status(self.path,self.data)["windows"]}
            if key is None:session.open_terminal(self.path,self.data)
            elif not self.apps[key].launch([],None):raise RuntimeError("Installed application launch was refused")
        except (GLib.Error,RuntimeError,ValueError,OSError,subprocess.SubprocessError) as exc:
            print("Local app launch failed:",str(exc)[:200],file=sys.stderr,flush=True)
            if self.combined and self.return_workspace==1:
                try:session.ipc(self.data["socket"],"workspace number 1")
                except (OSError,ValueError,RuntimeError):pass
            return
        self.last_launch=key or "builtin-terminal";self.pending=True;self.launch_started=time.monotonic();self.observed_app=False
        self.win.hide()
    def update_phase(self,snap):
        p=snap["phase"];part=self.spec["phases"][p];assets=part.get("launcher",{}).get("assets",{})
        path=self.path/"assets";bg=path/(p+".png")
        for art in (self.art,self.wheel_art,self.map_art,*self.page_arts):art.set_file(bg)
        menu_file=path/"explore-art"/Path(assets.get("background","missing")).name
        if menu_file.is_file():
            # An author can provide a wide close-up for the cinematic menu.
            # For portrait artwork use the main backdrop instead of extreme cropping.
            pix=GdkPixbuf.Pixbuf.new_from_file(str(menu_file))
            self.menu_art.set_file(menu_file if pix.get_width()/pix.get_height()>=1.5 else bg)
        else:self.menu_art.set_file(bg)
        icon_file=path/"explore-art"/Path(assets.get("icon","missing")).name
        if icon_file.is_file():self.menu_icon.set_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(str(icon_file),52,52,True))
        else:self.menu_icon.set_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG);self.menu_icon.set_pixel_size(52)
        style=part.get("launcher",{}).get("style",{})
        self.icon_size=max(28,min(52,style.get("size",42)))
        for icon in self.tile_icons:icon.set_pixel_size(self.icon_size)
        t=world_visual.tokens(self.doc["phases"][p],style)
        for art in (self.art,self.wheel_art,self.map_art,*self.page_arts):art.tokens=t;art.queue_draw()
        self.provider.load_from_data(css(self.doc["phases"][p],part.get("launcher",{})).encode())
        self.phase=p;self.rail_layout(model.pixel_hotbar(style,self.spec.get("interface")));self.place_hotspots();self.refresh_map()
    def tick(self):
        try:
            snap=session.read_json(self.path/"phase.json")
            if snap["phase"]!=self.phase:self.update_phase(snap)
            time_text=snap["phase"].title()+"  ·  "+snap["time"]+("  /  Preview" if snap["mode"]=="preview" else "")
            self.scene_clock.set_text(time_text)
            for w in self.phase_labels:w.set_text(time_text)
            request=session.read_json(self.path/"explore-request.json")
            if request.get("id")!=self.last_request:
                self.last_request=request.get("id")
                if request.get("view") in model.VIEWS:
                    self.pending=False;self.show(request["view"])
            status=session.status(self.path,self.data)
            windows=[w for w in status["windows"] if w.get("app_id") not in ("scenepack.explorer",None) and w.get("name")!="ScenePack Explorer"]
            ids={w["app_id"] for w in windows};self.running={k for k in self.apps if k.removesuffix(".desktop") in ids}
            if self.mode=="inventory":self.detail()
            if self.mode=="map":self.place_map()
            if self.mode=="scene":self.place_hotspots()
            if self.pending:
                if not self.combined:self.observed_app=self.observed_app or bool(windows)
                current=next((w["num"] for w in status["workspaces"] if w["focused"]),None)
                if self.combined:
                    # Track only windows newly mapped on the workspace opened
                    # by this launch. A deliberate workspace change cancels
                    # automatic return, even if the app later closes elsewhere.
                    launched=[w for w in windows if w["workspace"]==self.launch_workspace and w["id"] not in self.before_launch]
                    self.observed_app=self.observed_app or bool(launched)
                    if current!=self.launch_workspace:self.pending=False
                    elif not launched and (self.observed_app or time.monotonic()-self.launch_started>6):
                        self.pending=False
                        if self.return_workspace==1 and not any(w["workspace"]==current for w in windows):self.show("scene")
                elif not windows and (self.observed_app or time.monotonic()-self.launch_started>6):
                    self.pending=False
                    if current==self.return_workspace and not self.win.get_visible():self.show("scene")
            def geometry(w):
                a=w.get_allocation();return [a.x,a.y,a.width,a.height]
            launch_target=[]
            if self.mode=="inventory" and self.win.get_mapped() and self.launch_button.get_mapped():
                a=self.launch_button.get_allocation()
                xy=self.launch_button.translate_coordinates(self.win,a.width//2,a.height//2)
                if xy:launch_target=list(xy[-2:])
            record=dict(launch_target=launch_target,mapped=self.win.get_mapped(),mode=self.mode,phase=self.phase,hidden=self.hidden,
                        combined=self.combined,pixel_hotbar=self.pixel,scene_slots=len(self.rail.get_children()),
                        selected=self.selected_id,slot_selection=self.wheel_index,slots=self.slots,
                        pick_slot=self.pick_slot,visible_count=len(self.visible_apps),last_launch=self.last_launch,
                        wheel_slots=[geometry(b) for b in self.wheel_buttons] if self.mode=="wheel" else [],
                        tile_geometry=[geometry(b) for b in self.flow.get_children()] if self.mode=="inventory" else [],
                        pending_return=self.pending,hotspots=len(self.hot_buttons),window_count=len(windows),preference_error=self.preference_error)
            if self.last_evidence!=record:scene.atomic_json(self.path/"explore-evidence.json",record);self.last_evidence=record
        except (OSError,ValueError,KeyError,GLib.Error,RuntimeError,subprocess.SubprocessError) as exc:
            print("ScenePack explorer:",str(exc)[:200],file=sys.stderr,flush=True);return False
        return True

def main():
    p=argparse.ArgumentParser();p.add_argument("session",type=Path);a=p.parse_args()
    path,data=session.get_session(a.session);GLib.set_prgname("scenepack.explorer");Explorer(path,data);Gtk.main()
if __name__=="__main__":main()
