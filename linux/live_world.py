#!/usr/bin/env python3
"""Trusted local interactive garden: genuine Wayland background layer, no WebView."""
from pathlib import Path
import sys
import time
import math

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"),str(ROOT/"pack")]
sys.dont_write_bytecode=True
import gi
gi.require_version("Gtk","3.0");gi.require_version("GtkLayerShell","0.1")
gi.require_foreign("cairo")
from gi.repository import Gtk,Gdk,GLib,GtkLayerShell,GdkPixbuf
import world_session as session
import world_scene
import world_visual
import palette
import play_model,play_schema

def rgb(h):return tuple(int(h[i:i+2],16)/255 for i in (1,3,5))
def rect(cr,x,y,w,h,color,r=0,alpha=1):
    cr.new_path();cr.set_source_rgba(*rgb(color),alpha)
    if not r:cr.rectangle(x,y,w,h)
    else:
        for a,b,start in ((x+w-r,y+r,-90),(x+w-r,y+h-r,0),(x+r,y+h-r,90),(x+r,y+r,180)):
            cr.arc(a,b,r,math.radians(start),math.radians(start+90))
        cr.close_path()
    cr.fill()
def label(cr,x,y,text,size=18,color="#F5EACF",weight=0,font="DejaVu Sans"):
    cr.new_path();cr.set_source_rgb(*rgb(color));cr.select_font_face(font,0,weight);cr.set_font_size(size)
    cr.move_to(x,y);cr.show_text(text)

class Garden:
    def __init__(self,path):
        self.path=path;self.data=session.read_json(path/"session.json")
        cfg=session.read_json(path/"play-config.json");self.spec=play_schema.validate(cfg["spec"]);self.anchored=self.spec["format"]==play_schema.ANCHORED_FORMAT
        self.doc=world_scene.read_document(path/"assets");self.hover=None;self.notice=None
        self.dock_theme=session.read_json(path/"ecosystem.json").get("native_dock",{})
        self.sprites=[[GdkPixbuf.Pixbuf.new_from_file(str(path/"assets"/"play-art"/Path(asset).name)) for asset in row] for row in self.spec.get("sprites",[])]
        self.file=play_model.save_path(Path(cfg["save_dir"]),cfg["theme_id"])
        self.state=play_model.load(self.file,self.spec);self.paused=False
        self.win=Gtk.Window(title="ScenePack Living Garden");self.win.set_decorated(False)
        GtkLayerShell.init_for_window(self.win)
        GtkLayerShell.set_namespace(self.win,"scenepack-living-garden")
        GtkLayerShell.set_layer(self.win,GtkLayerShell.Layer.BACKGROUND)
        for edge in (GtkLayerShell.Edge.LEFT,GtkLayerShell.Edge.RIGHT,GtkLayerShell.Edge.TOP,GtkLayerShell.Edge.BOTTOM):GtkLayerShell.set_anchor(self.win,edge,True)
        GtkLayerShell.set_exclusive_zone(self.win,-1)
        GtkLayerShell.set_keyboard_mode(self.win,GtkLayerShell.KeyboardMode.NONE)
        self.area=Gtk.DrawingArea();self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK|Gdk.EventMask.POINTER_MOTION_MASK|Gdk.EventMask.LEAVE_NOTIFY_MASK)
        self.area.connect("draw",self.draw);self.area.connect("button-press-event",self.press)
        self.area.connect("motion-notify-event",self.motion);self.area.connect("leave-notify-event",self.leave)
        self.win.add(self.area);self.win.connect("destroy",Gtk.main_quit)
        self.hits=[];self.phase=None;self.art=None;self.last=None;self.draw_count=0
        self.win.show_all();GLib.timeout_add(750,self.tick)
    def geometry(self):
        w=self.area.get_allocated_width();h=self.area.get_allocated_height()
        # Background covers the output; playable hit zones fit the actual
        # usable space, not under the native bar or an authored v5 edge.
        reserves={"top":30,"bottom":128,"left":0,"right":0}
        try:
            edge=self.path/"layout-edge.json"
            if edge.is_file():
                e=session.read_json(edge);side=e["side"]
                if side in reserves:
                    reserves["bottom"]=0
                    reserves[side]=max(reserves[side],min(300,e["width" if side in ("left","right") else "height"]))
            elif (self.path/"hotbar.json").is_file():
                reserves["bottom"]=min(240,session.read_json(self.path/"hotbar.json")["height"])
        except (OSError,ValueError,KeyError,TypeError):pass
        aw=max(100,w-reserves["left"]-reserves["right"])
        ah=max(100,h-reserves["top"]-reserves["bottom"])
        scale=min(aw/1100,ah/660)
        return w,h,scale,reserves["left"]+(aw-1100*scale)/2,reserves["top"]+(ah-660*scale)/2
    def draw(self,area,cr):
        self.draw_count+=1
        w,h,scale,ox,oy=self.geometry();cr.set_source_rgb(.12,.19,.18);cr.paint()
        phase=session.read_json(self.path/"phase.json")["phase"]
        if self.phase!=phase:
            self.phase=phase;self.art=GdkPixbuf.Pixbuf.new_from_file(str(self.path/"assets"/(phase+".png")))
        img=self.art
        if self.anchored:
            self.draw_anchored(cr,w,h,img)
            self.evidence();return False
        cover=max(w/img.get_width(),h/img.get_height())
        cr.save();cr.translate((w-img.get_width()*cover)/2,(h-img.get_height()*cover)/2);cr.scale(cover,cover);Gdk.cairo_set_source_pixbuf(cr,img,0,0);cr.paint();cr.restore()
        cr.save();cr.translate(ox,oy);cr.scale(scale,scale)
        p=self.spec["palette"];now=int(time.time())
        # The moon gate and hills remain visible: playable objects occupy
        # foreground land along the lower edge, not a foreground dashboard.
        rect(cr,33,48,421,83,"#20352E",14)
        label(cr,53,79,"LIVING DESK   /   GARDEN",14,"#E9D8A5",1)
        label(cr,53,109,"A quiet world, always growing.",21,"#F9F2DC",1)
        rect(cr,822,48,244,83,"#20352E",14)
        label(cr,842,76,"HARVEST",12,"#E9D8A5",1);label(cr,842,111,str(self.state["harvest"]),27)
        label(cr,970,76,"FISH",12,"#E9D8A5",1);label(cr,970,111,str(self.state["fish"]),27)
        # Raised vegetable bed integrated with the existing paper landscape.
        def ellipse(x,y,w,h,color):
            cr.new_path();cr.save();cr.translate(x+w/2,y+h/2);cr.scale(w/2,h/2)
            cr.set_source_rgb(*rgb(color));cr.arc(0,0,1,0,2*math.pi);cr.fill();cr.restore()
        ellipse(377,377,455,205,"#304B40")
        ellipse(390,359,432,209,p["grass"])
        ellipse(804,361,268,223,"#304B40")
        ellipse(814,352,247,219,"#B5BFA3")
        ellipse(824,361,227,201,p["water"])
        label(cr,428,366,"THE VEGETABLE PATCH",14,"#F9F2DC",1)
        label(cr,857,353,"THE STILL POND",14,"#F9F2DC",1)
        self.hits=[]
        for i,at in enumerate(self.state["plants"]):
            x=410+(i%3)*133;y=384+(i//3)*81
            rect(cr,x+1,y+5,124,74,"#33443D",7);rect(cr,x,y,124,74,p["soil"],7)
            for lane in range(3):rect(cr,x+8,y+8+lane*13,108,3,"#C7986B",2)
            mature=at and now-at>=self.spec["growth_seconds"]
            if at:
                for k in range(3):
                    a=x+25+k*36;b=y+33
                    rect(cr,a,b-15,5,20,p["crop"],2)
                    rect(cr,a-8,b-18,10,7,p["crop"],3)
                    rect(cr,a+4,b-22,10,10,p["crop"],3)
                    if mature:ellipse(a-8,b-17,19,15,p["highlight"])
            else:
                for k in range(3):ellipse(x+21+k*36,y+21,8,6,"#E2C89A")
            rect(cr,x+5,y+51,114,18,"#263B31",4)
            text="Plant seeds" if not at else "Harvest!" if mature else "Growing · "+str(max(0,self.spec["growth_seconds"]-now+at))+"s"
            label(cr,x+10,y+64,text,10,"#FFFFFF",1)
            self.hits.append((i,x,y,124,74))
        # Reeds and ripples follow the curved shoreline.
        for x,y in ((853,401),(892,421),(944,407),(985,434),(861,462),(921,480),(972,468),(900,390)):
            rect(cr,x,y,31,2,"#A7D2C9",1)
        for x,y in ((835,458),(1024,458),(1004,393)):
            for j in range(4):rect(cr,x+j*5,y-j*7,4,35+j*3,p["crop"],2)
        fish_at=self.state["fish_at"];ready=fish_at and now-fish_at>=self.spec["fishing_seconds"]
        if fish_at:
            ellipse(916,442,30,9,"#A7D2C9");ellipse(925,427,11,21,p["highlight"])
            rect(cr,925,427,11,5,"#F3E4C2",2)
        # Small dock and interaction sign at the pond's foot.
        for z in range(6):rect(cr,865+z*26,510,22,40,"#A77C54",2)
        rect(cr,840,534,196,33,"#20352E",8)
        label(cr,858,555,"Reel in!" if ready else "Waiting for a bite…" if fish_at else "Cast a line",13,"#FFFFFF",1)
        self.hits.append(("fish",840,534,196,33))
        rect(cr,33,577,727,34,"#20352E",9)
        label(cr,49,599,"Click beds to plant and harvest. Cast a line at the pond. Apps stay above your world.",13,"#FFFFFF")
        cr.restore()
        self.evidence()
        return False
    @staticmethod
    def ellipse(cr,x,y,w,h,color,alpha=1):
        cr.new_path();cr.save();cr.translate(x+w/2,y+h/2);cr.scale(w/2,h/2)
        cr.set_source_rgba(*rgb(color),alpha);cr.arc(0,0,1,0,2*math.pi);cr.fill();cr.restore()
    @staticmethod
    def diamond(cr,x,y,r,color,alpha=1):
        cr.new_path();cr.set_source_rgba(*rgb(color),alpha)
        cr.move_to(x,y-r);cr.line_to(x+r,y);cr.line_to(x,y+r);cr.line_to(x-r,y);cr.close_path();cr.fill()
    def picture_geometry(self,w,h,img):
        iw,ih=img.get_width(),img.get_height()
        cover=max(w/iw,h/ih)
        ox,oy=(w-iw*cover)/2,(h-ih*cover)/2
        rows=self.spec["anchors"][self.phase]
        # A cropped ultrawide image must never lose a playable target. Use a
        # complete fitted scene with subdued letterboxing when unavoidable.
        bottom=100
        try:bottom=session.read_json(self.path/"hotbar.json")["height"]
        except (OSError,ValueError,KeyError):pass
        for x,y,rw,rh in rows["plots"]+[rows["fish"]]:
            if ox+x*iw*cover<8 or ox+(x+rw)*iw*cover>w-8 or oy+y*ih*cover<26 or oy+(y+rh)*ih*cover>h-bottom:
                cover=min(w/iw,(h-bottom)/ih)
                ox,oy=(w-iw*cover)/2,(h-bottom-ih*cover)/2
                break
        return ox,oy,iw*cover,ih*cover
    def draw_anchored(self,cr,w,h,img):
        ox,oy,iw,ih=self.picture_geometry(w,h,img);s=iw/img.get_width()
        cr.save();cr.translate(ox,oy);cr.scale(s,s);Gdk.cairo_set_source_pixbuf(cr,img,0,0);cr.paint();cr.restore()
        t=world_visual.tokens(self.doc["phases"][self.phase],self.dock_theme.get(self.phase,{}).get("style",{}))
        panel,accent,ink,muted=t["panel"],t["accent"],t["ink"],t["muted"]
        # Build native sparse overlays from audited material tokens. Draw in
        # output coordinates, never manufacture a fake background patch.
        now=int(time.time());u=min(1.15,max(.64,min(w/1280,h/720)))
        def pill(x,y,width,height):
            rect(cr,x,y,width,height,t["line"],8*u,.75)
            rect(cr,x+u,y+u,width-2*u,height-2*u,panel,7*u,.92)
        def tag(x,y,text,detail=None):
            cr.save();cr.select_font_face("DejaVu Sans",0,1);cr.set_font_size(11*u)
            tw=cr.text_extents(text)[2];cr.restore()
            bw=min(230*u,max(48*u,tw+20*u));bh=(37 if detail else 24)*u
            x=max(5,min(w-bw-5,x-bw/2));y=max(5,y-bh)
            pill(x,y,bw,bh);label(cr,x+10*u,y+16*u,text,11*u,ink,1)
            if detail:label(cr,x+10*u,y+29*u,detail,10*u,muted)
        x=28*u;y=38*u
        pill(x,y,270*u,64*u)
        label(cr,x+13*u,y+19*u,"T R A V E L L E R ' S   G A R D E N",10*u,accent,1)
        label(cr,x+13*u,y+39*u,"Plant · tend · fish",18*u,ink,0,"DejaVu Serif")
        label(cr,x+13*u,y+54*u,self.doc["name"][:36]+"  /  "+self.phase.title(),10*u,muted)
        x=w-178*u;y=38*u;pill(x,y,150*u,56*u)
        label(cr,x+12*u,y+19*u,"HARVEST",9*u,accent,1);label(cr,x+92*u,y+19*u,"FISH",9*u,accent,1)
        label(cr,x+12*u,y+42*u,str(self.state["harvest"]),21*u,ink);label(cr,x+92*u,y+42*u,str(self.state["fish"]),21*u,ink)
        rows=self.spec["anchors"][self.phase]
        self.hits=[]
        def place(row):
            x,y,rw,rh=row
            return ox+x*iw,oy+y*ih,rw*iw,rh*ih
        green=self.spec["palette"]["crop"]; gold=self.spec["palette"]["highlight"]
        for i,at in enumerate(self.state["plants"]):
            x,y,rw,rh=place(rows["plots"][i]);cx=x+rw/2;cy=y+rh/2
            self.hits.append((i,x,y,rw,rh))
            age=(now-at)/self.spec["growth_seconds"] if at else 0
            ready=at and age>=1
            if at:
                # Tiny perspective-scaled canopy clusters and warm produce
                # highlights. Their shadows sit on the actual painted earth.
                for j in range(6):
                    px=x+rw*(.22+.27*(j%3))+.025*rw*((j//3)*2-1)
                    py=y+rh*(.38+.30*(j//3))
                    k=min(rw/9,rh/3)*(0.5+min(1,max(0,age))*.55)
                    self.ellipse(cr,px-k*.9,py-k*.25,1.8*k,.75*k,"#142A24",.50)
                    if self.sprites:
                        stage=2 if ready else 1 if age>=.42 else 0
                        sprite=self.sprites[i%len(self.sprites)][stage]
                        scale=min(rw*.30/sprite.get_width(),rh*.80/sprite.get_height())*(.8+.2*(j//3))
                        cr.save();cr.translate(px-sprite.get_width()*scale/2,py-sprite.get_height()*scale*.85);cr.scale(scale,scale)
                        Gdk.cairo_set_source_pixbuf(cr,sprite,0,0);cr.paint_with_alpha(.88 if self.phase=="night" else 1);cr.restore()
                    else:
                        self.ellipse(cr,px-k*.96,py-k*.83,k*1.08,k*.9,green)
                        self.ellipse(cr,px-.1*k,py-k*.9,k*1.05,k*.86,green)
                        self.ellipse(cr,px-.48*k,py-k*1.35,k*.96,k*1.14,green)
                        if ready:
                            self.ellipse(cr,px-k*.36,py-k*.73,k*.8,k*.63,gold)
                            self.ellipse(cr,px-k*.30,py-k*.71,k*.24,k*.23,"#FAE6B2",.9)
                if ready:
                    self.diamond(cr,cx,y+rh*.8,5*u,panel,.95);self.diamond(cr,cx,y+rh*.8,3*u,gold)
            else:
                # Discreet clickable seed marker, not six boxed controls.
                self.diamond(cr,cx,cy,7*u,panel,.85);self.diamond(cr,cx,cy,3*u,accent)
            if self.hover==i:
                text="Harvest" if ready else "Plant seeds" if not at else "Growing"
                tag(cx,y-3*u,text,None if not at or ready else f"{max(0,self.spec['growth_seconds']-now+at)}s until ripe")
            if at and not ready:
                cr.set_source_rgba(*rgb(accent),.9);cr.set_line_width(2*u)
                cr.arc(cx,cy+rh*.25,5*u,-math.pi/2,-math.pi/2+2*math.pi*max(.05,age));cr.stroke()
        x,y,rw,rh=place(rows["fish"]);cx=x+rw/2;cy=y+rh/2
        self.hits.append(("fish",x,y,rw,rh))
        at=self.state["fish_at"];ready=at and now-at>=self.spec["fishing_seconds"]
        if at:
            cr.set_source_rgba(*rgb(accent),.67);cr.set_line_width(1.3*u)
            for radius in (10,17,25):
                cr.save();cr.translate(cx,cy);cr.scale(1,.36);cr.arc(0,0,radius*u,0,2*math.pi);cr.restore();cr.stroke()
            self.ellipse(cr,cx-3*u,cy-6*u,6*u,11*u,gold)
        else:
            self.diamond(cr,cx,cy,8*u,panel,.9);self.diamond(cr,cx,cy,4*u,accent)
        if ready or self.hover=="fish":
            tag(cx,y-3*u,"Reel in!" if ready else "Waiting for bite…" if at else "Cast a line")
        if self.notice and time.monotonic()-self.notice[1]<2.5:
            tag(w/2,45*u,self.notice[0])
    def target_at(self,x,y):
        if not self.anchored:
            _,_,s,ox,oy=self.geometry();x=(x-ox)/s;y=(y-oy)/s
        return next((target for target,l,t,rw,rh in self.hits if l<=x<l+rw and t<=y<t+rh),None)
    def leave(self,*_):
        if self.hover is not None:self.hover=None;self.area.queue_draw()
        return False
    def motion(self,area,event):
        target=self.target_at(event.x,event.y)
        if target!=self.hover:
            self.hover=target;self.area.queue_draw()
            window=self.area.get_window()
            if window:window.set_cursor(Gdk.Cursor.new_from_name(window.get_display(),"pointer") if target is not None else None)
        return False
    def press(self,area,event):
        if event.button!=1:return False
        target=self.target_at(event.x,event.y)
        if target is not None:
            was=self.state["fish_at"] if target=="fish" else self.state["plants"][target]
            if play_model.action(self.state,self.spec,target):
                self.notice=(("Fish caught" if was else "Line cast") if target=="fish" else ("Harvest collected" if was else "Seeds planted"),time.monotonic())
                play_model.save(self.file,self.spec,self.state);self.area.queue_draw();self.evidence();return True
        return False
    def evidence(self):
        w,h,s,ox,oy=self.geometry()
        if not self.hits:return
        if self.anchored:s=1;ox=oy=0
        data=dict(layer="background",keyboard="none",paused=self.paused,draw_count=self.draw_count,state=self.state,phase=self.phase,targets={str(k):[round(ox+(x+w1/2)*s),round(oy+(y+h1/2)*s)] for k,x,y,w1,h1 in self.hits})
        if data!=self.last:
            import copy
            world_scene.atomic_json(self.path/"play-evidence.json",data);self.last=copy.deepcopy(data)
    def tick(self):
        def visible_apps(node,visible):
            if node.get("type")=="workspace" and node.get("name") not in visible:return False
            if node.get("app_id") and node.get("visible",True):return True
            return any(visible_apps(x,visible) for x in node.get("nodes",[])+node.get("floating_nodes",[]))
        try:
            # A conservative pause: when any ordinary visible client exists,
            # stop periodic redraw; wall time still advances idle growth.
            visible={w["name"] for w in session.ipc(self.data["socket"],kind="get_workspaces") if w.get("visible")}
            paused=visible_apps(session.ipc(self.data["socket"],kind="get_tree"),visible)
        except (OSError,ValueError,RuntimeError):paused=True
        changed=paused!=self.paused;self.paused=paused
        if not paused or changed:self.area.queue_draw()
        else:self.evidence()
        return True

if __name__=="__main__":
    Garden(Path(sys.argv[1]));Gtk.main()
