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
import play_model,play_schema

def rgb(h):return tuple(int(h[i:i+2],16)/255 for i in (1,3,5))
def rect(cr,x,y,w,h,color,r=0):
    cr.set_source_rgb(*rgb(color))
    if not r:cr.rectangle(x,y,w,h)
    else:
        for a,b,start in ((x+w-r,y+r,-90),(x+w-r,y+h-r,0),(x+r,y+h-r,90),(x+r,y+r,180)):
            cr.arc(a,b,r,math.radians(start),math.radians(start+90))
        cr.close_path()
    cr.fill()
def label(cr,x,y,text,size=18,color="#F5EACF",weight=0):
    cr.set_source_rgb(*rgb(color));cr.select_font_face("DejaVu Sans",0,weight);cr.set_font_size(size)
    cr.move_to(x,y);cr.show_text(text)

class Garden:
    def __init__(self,path):
        self.path=path;self.data=session.read_json(path/"session.json")
        cfg=session.read_json(path/"play-config.json");self.spec=play_schema.validate(cfg["spec"])
        self.file=play_model.save_path(Path(cfg["save_dir"]),cfg["theme_id"])
        self.state=play_model.load(self.file,self.spec);self.paused=False
        self.win=Gtk.Window(title="ScenePack Living Garden");self.win.set_decorated(False)
        GtkLayerShell.init_for_window(self.win)
        GtkLayerShell.set_namespace(self.win,"scenepack-living-garden")
        GtkLayerShell.set_layer(self.win,GtkLayerShell.Layer.BACKGROUND)
        for edge in (GtkLayerShell.Edge.LEFT,GtkLayerShell.Edge.RIGHT,GtkLayerShell.Edge.TOP,GtkLayerShell.Edge.BOTTOM):GtkLayerShell.set_anchor(self.win,edge,True)
        GtkLayerShell.set_exclusive_zone(self.win,-1)
        GtkLayerShell.set_keyboard_mode(self.win,GtkLayerShell.KeyboardMode.NONE)
        self.area=Gtk.DrawingArea();self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        self.area.connect("draw",self.draw);self.area.connect("button-press-event",self.press)
        self.win.add(self.area);self.win.connect("destroy",Gtk.main_quit)
        self.hits=[];self.phase=None;self.art=None;self.last=None
        self.win.show_all();GLib.timeout_add(750,self.tick)
    def geometry(self):
        w=self.area.get_allocated_width();h=self.area.get_allocated_height()
        scale=min(w/1100,h/660);return w,h,scale,(w-1100*scale)/2,(h-660*scale)/2
    def draw(self,area,cr):
        w,h,scale,ox,oy=self.geometry();cr.set_source_rgb(.12,.19,.18);cr.paint()
        phase=session.read_json(self.path/"phase.json")["phase"]
        if self.phase!=phase:
            self.phase=phase;self.art=GdkPixbuf.Pixbuf.new_from_file(str(self.path/"assets"/(phase+".png")))
        img=self.art
        cover=max(w/img.get_width(),h/img.get_height())
        cr.save();cr.translate((w-img.get_width()*cover)/2,(h-img.get_height()*cover)/2);cr.scale(cover,cover);Gdk.cairo_set_source_pixbuf(cr,img,0,0);cr.paint();cr.restore()
        cr.save();cr.translate(ox,oy);cr.scale(scale,scale)
        p=self.spec["palette"];now=int(time.time())
        # Original illustrated inset garden: two textured raised beds, pond, ledger.
        rect(cr,42,75,1016,100,"#20352E",18)
        label(cr,65,111,"LIVING DESK   /   GARDEN",14,"#E9D8A5",1)
        label(cr,65,146,"The little things grow while you work.",25,"#F9F2DC",1)
        label(cr,820,113,"HARVEST",12,"#E9D8A5",1);label(cr,820,146,str(self.state["harvest"]),26)
        label(cr,950,113,"FISH",12,"#E9D8A5",1);label(cr,950,146,str(self.state["fish"]),26)
        rect(cr,42,206,650,346,"#20352E",22);rect(cr,54,218,626,322,p["grass"],16)
        rect(cr,708,206,350,346,"#20352E",22);rect(cr,720,218,326,322,p["water"],16)
        label(cr,70,247,"01  /  THE VEGETABLE PATCH",14,"#FFFFFF",1)
        label(cr,735,247,"02  /  THE STILL POND",14,"#FFFFFF",1)
        self.hits=[]
        for i,at in enumerate(self.state["plants"]):
            x=76+(i%3)*198;y=269+(i//3)*121
            rect(cr,x+2,y+7,181,105,"#33443D",9);rect(cr,x,y,181,105,p["soil"],9)
            for lane in range(3):rect(cr,x+10,y+12+lane*19,161,4,"#D0A575",2)
            mature=at and now-at>=self.spec["growth_seconds"]
            if at:
                for k in range(3):
                    a=x+38+k*53;b=y+53
                    rect(cr,a,b-18,6,24,p["crop"],2)
                    rect(cr,a-11,b-20,12,8,p["crop"],3)
                    rect(cr,a+5,b-26,12,12,p["crop"],3)
                    if mature:rect(cr,a-9,b-18,24,18,p["highlight"],7)
            else:
                for k in range(3):rect(cr,x+35+k*53,y+33,10,8,"#E2C89A",3)
            rect(cr,x+6,y+75,169,24,"#263B31",4)
            text="Plant seeds" if not at else "Harvest!" if mature else "Growing · "+str(max(0,self.spec["growth_seconds"]-now+at))+"s"
            label(cr,x+14,y+92,text,13,"#FFFFFF",1)
            self.hits.append((i,x,y,181,105))
        # Layered waves and reeds, not placeholder flat card.
        for row in range(7):
            for col in range(4):
                x=736+col*74+(row%2)*12;y=284+row*28
                rect(cr,x,y,36,3,"#A7D2C9",2)
        for x in (744,1004):
            for j in range(4):rect(cr,x+j*7,414-j*9,5,62+j*3,p["crop"],2)
        fish_at=self.state["fish_at"];ready=fish_at and now-fish_at>=self.spec["fishing_seconds"]
        if fish_at:
            rect(cr,870,350,12,24,p["highlight"],5);rect(cr,865,347,22,7,"#F3E4C2",3)
        rect(cr,750,478,266,44,"#20352E",9)
        label(cr,778,506,"Reel in!" if ready else "Waiting for a bite…" if fish_at else "Cast a line",17,"#FFFFFF",1)
        self.hits.append(("fish",750,478,266,44))
        rect(cr,42,570,1016,54,"#20352E",10)
        label(cr,65,603,"Click a plot to plant, then harvest when ripe. Fish from the pond. Your apps stay above the world.",15,"#FFFFFF")
        cr.restore()
        self.evidence()
        return False
    def press(self,area,event):
        if event.button!=1:return False
        w,h,s,ox,oy=self.geometry();x=(event.x-ox)/s;y=(event.y-oy)/s
        for target,l,t,rw,rh in self.hits:
            if l<=x<l+rw and t<=y<t+rh and play_model.action(self.state,self.spec,target):
                play_model.save(self.file,self.spec,self.state);self.area.queue_draw();self.evidence();return True
        return False
    def evidence(self):
        w,h,s,ox,oy=self.geometry()
        if not self.hits:return
        data=dict(layer="background",keyboard="none",paused=self.paused,state=self.state,phase=self.phase,targets={str(k):[round(ox+(x+w1/2)*s),round(oy+(y+h1/2)*s)] for k,x,y,w1,h1 in self.hits})
        if data!=self.last:
            import copy
            world_scene.atomic_json(self.path/"play-evidence.json",data);self.last=copy.deepcopy(data)
    def tick(self):
        def visible_apps(node):
            if node.get("type")=="workspace" and not node.get("visible",True):return False
            if node.get("app_id") and node.get("visible",True):return True
            return any(visible_apps(x) for x in node.get("nodes",[])+node.get("floating_nodes",[]))
        try:
            # A conservative pause: when any ordinary visible client exists,
            # stop periodic redraw; wall time still advances idle growth.
            paused=visible_apps(session.ipc(self.data["socket"],kind="get_tree"))
        except (OSError,ValueError,RuntimeError):paused=True
        changed=paused!=self.paused;self.paused=paused
        if not paused or changed:self.area.queue_draw()
        else:self.evidence()
        return True

if __name__=="__main__":
    Garden(Path(sys.argv[1]));Gtk.main()
