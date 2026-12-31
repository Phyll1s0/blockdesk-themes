"""Bounded local state for host-owned garden gameplay, independent of GUI."""
import json
import os
import stat
from pathlib import Path
import re
import tempfile
import time

def save_path(directory, theme):
    directory=Path(directory)
    st=directory.stat()
    if directory.resolve()!=directory or st.st_uid!=os.getuid() or st.st_mode&0o077 or not stat.S_ISDIR(st.st_mode) or not re.fullmatch("[a-z][a-z0-9-]{0,63}",theme):
        raise ValueError("Unsafe local play save directory or theme id")
    return directory/("play-"+theme+".json")

def fresh(spec):
    return dict(format="scene.play-state/1",plants=[0]*spec["plots"],fish_at=0,harvest=0,fish=0,actions=0)

def valid(spec,value):
    if not isinstance(value,dict) or set(value)!=set(fresh(spec)) or value["format"]!="scene.play-state/1":raise ValueError("Invalid game state")
    if not isinstance(value["plants"],list) or len(value["plants"])!=spec["plots"]:raise ValueError("Invalid plots")
    for n in value["plants"]+[value["fish_at"]]:
        if type(n) is not int or not 0<=n<=4102444800:raise ValueError("Invalid timestamp")
    for key in ("harvest","fish","actions"):
        n=value[key]
        if type(n) is not int or not 0<=n<=1000000000:raise ValueError("Invalid counter")
    return value

def load(file,spec):
    if not os.path.lexists(file):return fresh(spec)
    fd=os.open(file,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    with os.fdopen(fd,"r") as src:
        st=os.fstat(src.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=os.getuid() or st.st_mode&0o077 or st.st_nlink!=1 or st.st_size>4096:raise ValueError("Invalid save file")
        return valid(spec,json.load(src))

def save(file,spec,state):
    valid(spec,state)
    if os.path.lexists(file):load(file,spec)
    fd,tmp=tempfile.mkstemp(prefix=".play-",dir=file.parent)
    try:
        with os.fdopen(fd,"w") as out:json.dump(state,out,separators=(",",":"));out.flush();os.fsync(out.fileno())
        os.replace(tmp,file)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)

def action(state,spec,target,now=None):
    now=int(time.time() if now is None else now)
    if now<=0 or now>4102444800:return False
    if type(target) is int and 0<=target<spec["plots"]:
        planted=state["plants"][target]
        if not planted:state["plants"][target]=now
        elif now-planted>=spec["growth_seconds"]:
            state["plants"][target]=0;state["harvest"]=min(1000000000,state["harvest"]+1)
        else:return False
    elif target=="fish":
        if not state["fish_at"]:state["fish_at"]=now
        elif now-state["fish_at"]>=spec["fishing_seconds"]:
            state["fish_at"]=0;state["fish"]=min(1000000000,state["fish"]+1)
        else:return False
    else:return False
    state["actions"]=min(1000000000,state["actions"]+1)
    return True
