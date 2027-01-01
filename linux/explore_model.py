"""Trusted, data-only exploration model. No imported executable or app path."""
import math
import re
import json
import os
import stat
from pathlib import Path

VIEWS=("scene","inventory","wheel","map","menu")
CATEGORIES=("All","Development","Utility","Internet","Graphics","Office","Game","AudioVideo","System","Settings","Education","Other")
# Semantics match shared Mac hot zones. A role resolves through the local
# desktop registry, not an imported bundle identifier or command line.
ACTIONS={"applications":("inventory","Applications"),"chest":("files","File manager"),
         "folder":("files","File manager"),"compass":("browser","Web browser"),
         "book":("reader","Document reader"),"mail":("mail","Mail application"),
         "radio":("audio","Audio player"),"arcade":("games","Games"),
         "menu":("menu","World menu"),
         "gear":("menu","World menu"),"terminal":("terminal","Terminal"),
         "light":("light","Switch daylight"),"desktop":("scene","Return to world"),
         "clock":("menu","World clock")}
LOCAL_ROLES={"files":("mime","inode/directory","System"),"browser":("scheme","https","Internet"),
             "reader":("mime","application/pdf","Office"),"mail":("scheme","mailto","Internet"),
             "audio":("mime","audio/mpeg","AudioVideo"),"games":(None,None,"Game")}
DESKTOP_ID=re.compile(r"[A-Za-z0-9_.+-]{1,200}\.desktop\Z")

def pixel_hotbar(style, interface=None):
    """Host-owned pixel item bar, matching Mac workbench’s semantic style."""
    return not interface and all(style.get(k)==v for k,v in (("layout","bottom"),("shape","pixel"),("font","pixel")))

def category(values):
    values=set((values or "").split(";"))
    return next((v for v in CATEGORIES[1:-1] if v in values),"Other")

def local_slots(values, app_ids):
    """Slots are local preferences, not author-controlled package app references."""
    if not isinstance(values,list) or len(values)!=8: return [None]*8
    used=set(); result=[]
    for key in values:
        if not isinstance(key,str) or not DESKTOP_ID.fullmatch(key) or key not in app_ids or key in used:
            result.append(None)
        else:
            used.add(key);result.append(key)
    return result

def assign_slot(values,slot,key):
    if type(slot) is not int or not 0<=slot<8:raise ValueError("Invalid local slot")
    if key is not None and (not isinstance(key,str) or not DESKTOP_ID.fullmatch(key)):raise ValueError("Invalid installed desktop ID")
    result=list(values)
    if key in result and key is not None:
        other=result.index(key);result[other]=result[slot]
    result[slot]=key
    return result

def cover_rect(width,height,iw,ih):
    if min(width,height,iw,ih)<=0:raise ValueError("Invalid image geometry")
    scale=max(width/iw,height/ih);w,h=iw*scale,ih*scale
    return (width-w)/2,(height-h)/2,w,h

def contain_rect(width,height,iw,ih):
    if min(width,height,iw,ih)<=0:raise ValueError("Invalid image geometry")
    scale=min(width/iw,height/ih);w,h=iw*scale,ih*scale
    return (width-w)/2,(height-h)/2,w,h

def visible_rect(rect,width,height,iw,ih,contain=False):
    if len(rect)!=4 or not all(isinstance(x,(float,int)) and math.isfinite(x) for x in rect):raise ValueError("Invalid hotspot")
    ox,oy,w,h=(contain_rect if contain else cover_rect)(width,height,iw,ih)
    x,y,rw,rh=rect
    l,t=max(0,ox+x*w),max(0,oy+y*h)
    r,b=min(width,ox+(x+rw)*w),min(height,oy+(y+rh)*h)
    return (round(l),round(t),round(r-l),round(b-t)) if r-l>=12 and b-t>=12 else None

def staged_hotspots(rows,source_size,phase_size,authored=False):
    """Legacy materialize first center-crops the original image into the phase.
    V4 authored phase frames use the author's normalized common camera."""
    if authored:return rows
    w,h=phase_size; iw,ih=source_size
    result=[]
    for row in rows:
        rect=visible_rect(row["rect"],w,h,iw,ih)
        if rect:
            x,y,rw,rh=rect
            result.append(dict(action=row["action"],rect=[x/w,y/h,rw/w,rh/h]))
    return result


THEME_ID=re.compile(r"[a-z][a-z0-9-]{0,63}\Z")
def prefs_file(directory,theme_id):
    path=Path(directory)
    if not path.is_absolute() or path.resolve()!=path or not THEME_ID.fullmatch(theme_id):
        raise ValueError("Invalid private preference directory or theme ID")
    st=path.stat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid!=os.getuid() or st.st_mode&0o077:
        raise ValueError("Preference directory must be user-owned and private (mode 0700)")
    return path/(theme_id+".json")

def read_slots(file,app_ids):
    if not os.path.lexists(file):return [None]*8
    fd=os.open(file,os.O_RDONLY|os.O_CLOEXEC|os.O_NOFOLLOW|os.O_NONBLOCK)
    try:
        st=os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=os.getuid() or st.st_size>4096 or st.st_mode&0o077 or st.st_nlink!=1:
            raise ValueError("Invalid private slot preferences")
        with os.fdopen(os.dup(fd),"r") as src:value=json.load(src)
        return local_slots(value,app_ids)
    finally:os.close(fd)

def save_slots(file,values):
    # File is host-local, validated on every read; preference writes replace
    # the selected file, never traverse symlinks or alter app config.
    if os.path.lexists(file):
        st=file.lstat()
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=os.getuid() or st.st_nlink!=1 or st.st_mode&0o077:
            raise ValueError("Refuse linked or non-private slot preferences")
    import world_scene
    world_scene.atomic_json(file,values)
