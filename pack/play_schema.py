"""Portable, bounded game-module data; never accepts executable content."""
import re
FORMAT = "scene.play/1"
COLOR = re.compile(r"#[0-9a-fA-F]{6}\Z")

def validate(value):
    fields = {"format","module","required","plots","growth_seconds","fishing_seconds","palette"}
    if not isinstance(value,dict) or set(value)!=fields or value["format"]!=FORMAT or value["module"]!="garden":
        raise ValueError("Invalid or unknown play module")
    if type(value["required"]) is not bool:
        raise ValueError("play.required must be boolean")
    for k,lo,hi in (("plots",1,6),("growth_seconds",3,3600),("fishing_seconds",2,300)):
        if type(value[k]) is not int or not lo<=value[k]<=hi:
            raise ValueError("Invalid play parameter: "+k)
    p=value["palette"]
    if not isinstance(p,dict) or set(p)!={"grass","soil","water","crop","highlight"} or any(not isinstance(c,str) or not COLOR.fullmatch(c) for c in p.values()):
        raise ValueError("Invalid play palette")
    return value
