#!/usr/bin/env python3
"""A real private GTK/Sway exploration desktop for any validated v3/v4 theme.

Pack art is inert PNG and bounded semantic styling. All controls below are
trusted host code; installed application IDs never enter the portable archive.
"""
import argparse
import hashlib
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
    # Author fields known to the v4 validator; don't accept selector text.
    style=part.get("style",{}); slots=style.get("colors",{})
    def col(key,fallback):
        v=slots.get(key,fallback);return colors.get(v,v)
    bg=col("background","base");ink=col("foreground","ink")
    accent=col("accent","accent");line=col("border","accent");signal=col("indicator","signal")
    surface=colors["surface"];base=colors["base"]
    # High contrast across both background surfaces; preserve authored role otherwise.
    if palette.contrast(palette.rgb(ink),palette.rgb(bg))<4.5:
        ink=max(("#000000","#FFFFFF"),key=lambda v:palette.contrast(palette.rgb(v),palette.rgb(bg)))
    if palette.contrast(palette.rgb(ink),palette.rgb(surface))<4.5:surface=bg
    if palette.contrast(palette.rgb(accent),palette.rgb(bg))<3:accent=ink
    onaccent=max(("#000000","#FFFFFF"),key=lambda v:palette.contrast(palette.rgb(v),palette.rgb(accent)))
    radius=style.get("radius",12) if style.get("shape","rounded")=="rounded" else 0
    radius=min(24,radius)
    font={"mono":"monospace","serif":"serif","pixel":"monospace"}.get(style.get("font"),"sans-serif")
    border=min(3,max(1,style.get("border",1)))
    return f"""
    window.scene-explorer {{ background:{base}; color:{ink}; font-family:{font}; font-size:13px; }}
    .scene-explorer box, .scene-explorer viewport, .scene-explorer grid {{ background:transparent; }}
    .scene-explorer label {{color:{ink};}}
    .scene-explorer .chip, .scene-explorer .sheet {{background:{bg}; border:{border}px solid alpha({line},.58); border-radius:{radius}px; padding:12px;}}
    .scene-explorer .hud {{background:alpha({bg},.95); border:1px solid alpha({line},.65); border-radius:{radius}px; padding:9px 12px;}}
    .scene-explorer .header {{font-size:26px; font-weight:700;}}
    .scene-explorer .eyebrow {{font-size:10px; font-weight:700; color:{accent}; letter-spacing:1px;}}
    .scene-explorer .muted {{font-size:11px; font-weight:400;}}
    .scene-explorer .title {{font-size:19px; font-weight:700;}}
    .scene-explorer button {{background-image:none; background:{surface}; color:{ink}; border:1px solid alpha({line},.45); border-radius:{radius}px; padding:7px 10px; box-shadow:none; text-shadow:none;}}
    .scene-explorer button label {{color:{ink};}}
    .scene-explorer button:hover, .scene-explorer button:focus {{border-color:{accent}; box-shadow:inset 0 0 0 1px {accent};}}
    .scene-explorer .accent {{background:{accent}; border-color:{accent}; color:{onaccent};}}
    .scene-explorer .accent label {{color:{onaccent};}}
    .scene-explorer button:disabled {{opacity:.5;}}
    .scene-explorer entry {{background:{surface}; color:{ink}; border:1px solid alpha({line},.6); border-radius:{radius}px; padding:6px;}}
    .scene-explorer combobox button {{padding:5px 9px;}}
    .scene-explorer .hotspot {{background:transparent; border:1px solid transparent; box-shadow:none; padding:0;}}
    .scene-explorer .hotspot:hover, .scene-explorer .hotspot:focus {{background:alpha({bg},.70); border:1px solid {accent};}}
    .scene-explorer .tile {{background:{surface}; border:1px solid alpha({line},.36); border-radius:{radius}px; padding:4px;}}
    .scene-explorer .tile:selected {{background:{accent}; border-color:{accent};}}
    .scene-explorer .tile:selected label {{color:{onaccent};}}
    .scene-explorer .tile:focus {{border:2px solid {signal};}}
    .scene-explorer flowbox {{background:transparent;}}
    .scene-explorer .wheel-slot {{border-radius:40px; background:{bg}; border:2px solid alpha({line},.65);}}
    .scene-explorer .wheel-selected {{background:{accent}; border-color:{accent};}}
    .scene-explorer .wheel-selected label {{color:{onaccent};}}
    """

class Art(Gtk.DrawingArea):
    def __init__(self,contain=False):
        super().__init__();self.pix=None;self.contain=contain;self.connect_after("draw",self.draw_art)
    def set_file(self,p):
        self.pix=GdkPixbuf.Pixbuf.new_from_file(str(p));self.queue_draw()
    def draw_art(self,_,cr):
        if self.pix:
            self.render(cr,self.get_allocated_width(),self.get_allocated_height(),self.pix,self.contain)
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
        self.win.add(self.stack);self.art=Art();self.hot_buttons=[];self.hud_widgets=[]
        self.build_scene();self.build_inventory();self.build_wheel();self.build_map();self.build_menu()
        self.win.show_all();self.stack.set_visible_child_name("scene")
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
    def make_frame(self,title):
        box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=13);self.margins(box,20)
        header=Gtk.Box(spacing=12)
        header.pack_start(self.heading("SCENEPACK / PRIVATE WORLD",title),True,True,0)
        self.phase_labels.append(label("","eyebrow"));header.pack_end(self.phase_labels[-1],False,False,0)
        header.pack_end(button("Esc   Return",lambda:self.show("scene")),False,False,0)
        box.pack_start(header,False,False,0)
        return box
    def build_scene(self):
        self.phase_labels=[]
        root=self.overlay(self.art);self.hot=root
        self.art.connect("size-allocate",lambda *_:self.place_hotspots())
        title=self.panel("hud");title.set_halign(Gtk.Align.START);title.set_valign(Gtk.Align.START);self.margins(title,18)
        title.pack_start(label("SCENEPACK  /  EXPLORATION","eyebrow"),False,False,0)
        world_name=label(self.doc["name"],"title");world_name.set_max_width_chars(32);world_name.set_ellipsize(Pango.EllipsizeMode.END);title.pack_start(world_name,False,False,0)
        self.scene_clock=label("","muted");title.pack_start(self.scene_clock,False,False,0)
        root.add_overlay(title);self.hud_widgets.append(title)
        self.rail=self.panel("hud",6);self.rail.set_halign(Gtk.Align.END);self.rail.set_valign(Gtk.Align.CENTER);self.rail.set_margin_end(18)
        root.add_overlay(self.rail);self.hud_widgets.append(self.rail);self.refresh_rail()
        hint=self.panel("hud",9,False);hint.set_halign(Gtk.Align.CENTER);hint.set_valign(Gtk.Align.END);hint.set_margin_bottom(18)
        for text,view in (("B  Apps","inventory"),("Tab  Wheel","wheel"),("M  Map","map"),("Esc  Menu","menu")):
            hint.pack_start(button(text,lambda view=view:self.show(view)),False,False,0)
        hint.pack_start(button("H  Hide",self.toggle_hud),False,False,0)
        root.add_overlay(hint);self.hud_widgets.append(hint)
        self.stack.add_named(root,"scene")
    def refresh_rail(self):
        for old in self.rail.get_children():self.rail.remove(old)
        for index in range(4):
            key=self.slots[index];app=self.apps.get(key)
            b=button("",lambda i=index:self.activate_slot(i),"")
            b.set_tooltip_text((app.get_display_name() if app else "Assign shortcut")+" · "+str(index+1))
            b.set_label(str(index+1));box=Gtk.Box(spacing=5)
            box.pack_start(label(str(index+1),"eyebrow"),False,False,0)
            box.pack_start(image_icon(app,32) if app else label("+","title"),False,False,0)
            b.remove(b.get_child());b.add(box);self.rail.pack_start(b,False,False,0)
        self.rail.show_all()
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
        page=self.make_frame("Application album")
        controls=Gtk.Box(spacing=12)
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
        body=Gtk.Box(spacing=16);page.pack_start(body,True,True,0)
        grid_panel=self.panel();body.pack_start(grid_panel,True,True,0)
        self.flow=Gtk.FlowBox(selection_mode=Gtk.SelectionMode.SINGLE)
        self.flow.set_activate_on_single_click(False);self.flow.set_column_spacing(6);self.flow.set_row_spacing(6)
        self.flow.set_valign(Gtk.Align.START);self.flow.set_homogeneous(True);self.flow.set_min_children_per_line(4);self.flow.set_max_children_per_line(8)
        scroll=Gtk.ScrolledWindow();scroll.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC);scroll.add(self.flow);grid_panel.pack_start(scroll,True,True,0)
        self.details=self.panel();self.details.set_size_request(245,-1);body.pack_start(self.details,False,False,0)
        self.selection_hint=label("","eyebrow");self.details.pack_start(self.selection_hint,False,False,0)
        self.detail_icon=Gtk.Image();self.details.pack_start(self.detail_icon,False,False,15)
        self.detail_name=label("","title");self.detail_name.set_max_width_chars(25);self.detail_name.set_ellipsize(Pango.EllipsizeMode.END);self.details.pack_start(self.detail_name,False,False,0)
        self.detail_desc=label();self.detail_desc.set_line_wrap(True);self.detail_desc.set_max_width_chars(28);self.details.pack_start(self.detail_desc,False,False,0)
        self.detail_id=label("","muted");self.detail_id.set_max_width_chars(28);self.detail_id.set_ellipsize(Pango.EllipsizeMode.END);self.details.pack_start(self.detail_id,False,False,0)
        self.detail_run=label("","muted");self.details.pack_start(self.detail_run,False,False,0)
        self.launch_button=button("Open selected",self.use_selected,"accent");self.details.pack_end(self.launch_button,False,False,0)
        self.pin_button=button("Pin in first free slot",self.pin_selected);self.details.pack_end(self.pin_button,False,False,0)
        self.flow.connect("selected-children-changed",self.changed_selection)
        self.flow.connect("child-activated",lambda *_:self.use_selected())
        self.search.connect("search-changed",lambda *_:self.filter_apps(True))
        self.search.connect("activate",lambda *_:self.use_selected())
        self.category.connect("changed",lambda *_:self.filter_apps(True))
        self.sort.connect("changed",lambda *_:self.filter_apps(True))
        self.stack.add_named(page,"inventory");self.filter_apps()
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
            app=self.apps[key];tile=Gtk.FlowBoxChild();tile.get_style_context().add_class("tile");tile.set_size_request(-1,82)
            box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
            icon=image_icon(app,self.icon_size);self.tile_icons.append(icon);box.pack_start(icon,False,False,0)
            text=label(app.get_display_name(),"muted");text.set_xalign(.5);text.set_max_width_chars(11);text.set_ellipsize(Pango.EllipsizeMode.END)
            box.pack_start(text,False,False,0);tile.add(box);tile.set_tooltip_text(app.get_display_name());self.flow.add(tile)
        self.flow.show_all()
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
        self.detail_id.set_text(self.selected_id or "")
        self.detail_icon.set_from_gicon(app.get_icon(),Gtk.IconSize.DIALOG) if app and app.get_icon() else self.detail_icon.set_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG)
        self.detail_icon.set_pixel_size(82)
        self.detail_run.set_text("Opened in this session" if self.selected_id in getattr(self,"running",set()) else "Local application")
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
        self.wheel_art=Art();root=self.overlay(self.wheel_art)
        shade=Gtk.Grid(column_spacing=17,row_spacing=12)
        shade.set_halign(Gtk.Align.CENTER);shade.set_valign(Gtk.Align.CENTER)
        root.add_overlay(shade);self.wheel_area=shade
        self.wheel_buttons=[]
        self.center=self.panel("sheet");self.center.set_size_request(246,184)
        self.wheel_title=label("","title");self.wheel_title.set_max_width_chars(24);self.wheel_title.set_ellipsize(Pango.EllipsizeMode.END);self.center.pack_start(self.wheel_title,False,False,0)
        self.center.pack_start(label("Arrows select · Enter opens","muted"),False,False,0)
        self.center.pack_start(button("Open / assign",lambda:self.activate_slot(self.wheel_index),"accent"),False,False,0)
        edits=Gtk.Box(spacing=5)
        edits.pack_start(button("Replace",lambda:self.assign(self.wheel_index)),True,True,0)
        edits.pack_start(button("Clear",lambda:self.set_slot(self.wheel_index,None)),True,True,0)
        self.center.pack_start(edits,False,False,0);self.center.set_valign(Gtk.Align.CENTER);shade.attach(self.center,1,1,1,1)
        for i in range(8):
            b=button("",lambda i=i:self.activate_slot(i),"wheel-slot")
            b.set_size_request(80,80)
            b.set_halign(Gtk.Align.CENTER);b.set_valign(Gtk.Align.CENTER)
            # Native allocation in a centered 3×3 grid, not coordinates guessed
            # from a Gtk.Fixed that has not been mapped in the stack yet.
            col,row=((1,0),(2,0),(2,1),(2,2),(1,2),(0,2),(0,1),(0,0))[i]
            shade.attach(b,col,row,1,1)
            b.connect("enter-notify-event",lambda _,__,i=i:self.select_wheel(i))
            self.wheel_buttons.append(b)
        back=button("Esc  Return",lambda:self.show("scene"))
        back.set_halign(Gtk.Align.END);back.set_valign(Gtk.Align.START);self.margins(back,18);root.add_overlay(back)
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
            else:box.pack_start(label("+","title"),False,False,0)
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
        root=self.make_frame("World map")
        split=Gtk.Box(spacing=14);root.pack_start(split,True,True,0)
        self.map_art=Art(contain=True);self.map_art.set_size_request(320,230)
        picture=self.overlay(self.map_art);self.map_fixed=picture
        split.pack_start(picture,True,True,0)
        self.map_panel=self.panel()
        side_scroll=Gtk.ScrolledWindow();side_scroll.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC)
        side_scroll.set_size_request(270,-1);side_scroll.add(self.map_panel);split.pack_start(side_scroll,False,False,0)
        self.map_art.connect("size-allocate",lambda *_:self.place_map())
        self.map_buttons=[];self.stack.add_named(root,"map")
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
        root=self.make_frame("World menu")
        body=Gtk.Box(spacing=18);root.pack_start(body,True,True,0)
        side=self.panel();side.set_size_request(295,-1);body.pack_start(side,False,False,0)
        self.menu_icon=Gtk.Image();side.pack_start(self.menu_icon,False,False,10)
        world_name=label(self.doc["name"],"title");world_name.set_max_width_chars(28);world_name.set_ellipsize(Pango.EllipsizeMode.END);side.pack_start(world_name,False,False,0)
        for text,view in (("Application album    B","inventory"),("Quick wheel            Tab","wheel"),("World map                M","map"),("Return to world          Esc","scene")):
            side.pack_start(button(text,lambda view=view:self.show(view)),False,False,0)
        side.pack_start(label("WORLD TIME","eyebrow"),False,False,0)
        row=Gtk.Box(spacing=5);side.pack_start(row,False,False,0)
        row.pack_start(button("Auto",lambda:session.clock_set(self.path,"auto")),True,True,0)
        for name,start in scene.schedule_for(self.doc):
            row.pack_start(button(name.title(),lambda start=start:session.clock_set(self.path,f"{start//60:02d}:{start%60:02d}")),True,True,0)
        side.pack_end(button("Use apps / leave the scene",self.hide_view),False,False,0)
        side.pack_end(label("Private session only · Super+Shift+E exits","muted"),False,False,0)
        self.menu_art=Art();body.pack_start(self.menu_art,True,True,0)
        self.stack.add_named(root,"menu")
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
                offs={"Left":-1,"Right":1,"Up":-8,"Down":8}[key]
                if self.visible_apps:
                    c=self.flow.get_child_at_index(max(0,min(len(self.visible_apps)-1,i+offs)));self.flow.select_child(c);c.grab_focus()
                return True
            if key in ("Return","KP_Enter") and not isinstance(self.win.get_focus(),Gtk.Button):self.use_selected();return True
            return False
        if key.lower()=="b":self.show("inventory");return True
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
            if key is None:session.open_terminal(self.path,self.data)
            elif not self.apps[key].launch([],None):return
        except (GLib.Error,RuntimeError,ValueError,OSError,subprocess.SubprocessError) as exc:
            print("Local app launch failed:",str(exc)[:200],file=sys.stderr,flush=True);return
        self.last_launch=key or "builtin-terminal";self.pending=True;self.launch_started=time.monotonic();self.observed_app=False
        self.win.hide()
    def update_phase(self,snap):
        p=snap["phase"];part=self.spec["phases"][p];assets=part.get("launcher",{}).get("assets",{})
        path=self.path/"assets";bg=path/(p+".png")
        for art in (self.art,self.wheel_art,self.map_art):art.set_file(bg)
        menu_file=path/"explore-art"/Path(assets.get("background","missing")).name
        self.menu_art.set_file(menu_file if menu_file.is_file() else bg)
        icon_file=path/"explore-art"/Path(assets.get("icon","missing")).name
        if icon_file.is_file():self.menu_icon.set_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(str(icon_file),100,100,True))
        else:self.menu_icon.set_from_icon_name("applications-utilities",Gtk.IconSize.DIALOG);self.menu_icon.set_pixel_size(80)
        style=part.get("launcher",{}).get("style",{})
        self.icon_size=max(28,min(52,style.get("size",42)))
        for icon in self.tile_icons:icon.set_pixel_size(self.icon_size)
        self.provider.load_from_data(css(self.doc["phases"][p],part.get("launcher",{})).encode())
        self.phase=p;self.place_hotspots();self.refresh_map()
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
                self.observed_app=self.observed_app or bool(windows)
                current=next((w["num"] for w in status["workspaces"] if w["focused"]),None)
                if not windows and (self.observed_app or time.monotonic()-self.launch_started>6):
                    self.pending=False
                    if current==self.return_workspace and not self.win.get_visible():self.show("scene")
            def geometry(w):
                a=w.get_allocation();return [a.x,a.y,a.width,a.height]
            record=dict(mapped=self.win.get_mapped(),mode=self.mode,phase=self.phase,hidden=self.hidden,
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
