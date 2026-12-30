"""Splice one marked JSONC object without serializing the user's settings."""
import json
import re
import palette
from archive import need
from .appfiles import editor

KEY='workbench.colorCustomizations'
BEGIN='/* ScenePack colors v1 */'
END='/* End ScenePack colors */'
CHANGED='编辑器中的景匣配色已被改动，保留现有设置。'
ERROR='编辑器的 settings.json 结构无法确认，未改动文件。'
TOKEN=re.compile(r'\s+|//[^\r\n]*|/\*.*?\*/|"(?:[^"\\]|\\.)*"|[\[\]{},:]|[^\s\[\]{}:,/"]+',re.S)

def _object(text):
    """Parse JSON with comments and trailing commas. Keep object insertion offsets."""
    tokens=[]
    position=0
    for m in TOKEN.finditer(text):
        need(m.start()==position,ERROR)
        position=m.end()
        s=m.group()
        if not s.isspace() and not s.startswith('/'):
            tokens.append((s,m.end()))
    need(position==len(text),ERROR)
    pos=0
    def peek():
        need(pos<len(tokens),ERROR)
        return tokens[pos][0]
    def value(depth):
        nonlocal pos
        need(depth<=80,ERROR)
        t=peek()
        offset=tokens[pos][1]
        pos+=1
        if t in ('{','['):
            close='}' if t=='{' else ']'
            obj={}
            while peek()!=close:
                if t=='{':
                    need(peek().startswith('"'),ERROR)
                    key=json.loads(peek())
                    need(key not in obj,ERROR)
                    pos+=1
                    need(peek()==':',ERROR)
                    pos+=1
                    obj[key]=value(depth+1)
                else:value(depth+1)
                if peek()==close:break
                need(peek()==',',ERROR)
                pos+=1
            pos+=1
            return (offset,obj) if t=='{' else None
        need(t not in ('NaN','Infinity','-Infinity'),ERROR)
        json.loads(t)
        return None
    try:
        obj=value(0)
        need(obj and pos==len(tokens),ERROR)
        return obj
    except (ValueError,TypeError,RecursionError,OverflowError) as exc:
        raise ValueError(ERROR) from exc

def _base(raw):
    if raw is None:
        raw=b'{}\n'
    try:
        text=raw.decode('utf-8-sig')
    except UnicodeError as exc:raise ValueError(ERROR) from exc
    need(BEGIN not in text and END not in text,CHANGED)
    start,fields=_object(text)
    nested=KEY in fields
    if nested:
        need(fields[KEY] is not None,ERROR)
        start,fields=fields[KEY]
    return text,start,nested,fields,raw.startswith(b'\xef\xbb\xbf')

def describe(raw,colors,look):
    _,_,nested,fields,bom=_base(raw)
    existing=sorted(set(fields).intersection(editor(colors[look]))) if nested else []
    need(len(existing)<len(editor(colors[look])),'编辑器已有完整的自定义配色。')
    return dict(colors=colors,look=look,nested=nested,skip=existing,created=raw is None)

def _fragment(spec):
    need(isinstance(spec,dict) and set(spec)=={'colors','look','nested','skip','created'} and
         spec['look'] in palette.LOOKS and type(spec['nested']) is bool and type(spec['created']) is bool,CHANGED)
    data=editor(palette.validate(spec['colors'])[spec['look']])
    need(isinstance(spec['skip'],list) and all(isinstance(k,str) and k in data for k in spec['skip']),CHANGED)
    # VS Code settings are JSONC. A trailing comma also works in an empty object.
    fields={k:v for k,v in data.items() if k not in spec['skip']}
    if not spec['nested']:fields={KEY:fields}
    return '\n  '+BEGIN+'\n'+json.dumps(fields,sort_keys=True,indent=2)[2:-2]+',\n  '+END+'\n'

def install(raw,spec):
    text,pos,nested,fields,bom=_base(raw)
    need(describe(raw,spec['colors'],spec['look'])==spec,CHANGED)
    output=text[:pos]+_fragment(spec)+text[pos:]
    _object(output)
    return (b'\xef\xbb\xbf' if bom else b'')+output.encode()

def detach(raw,spec):
    if raw is None:return None
    fragment=_fragment(spec).encode()
    need(raw.count(fragment)==1,CHANGED)
    before=raw.replace(fragment,b'',1)
    if spec['created'] and before==b'{}\n':before=None
    # Permit edits outside the block, even if the user added a new key first.
    text,pos,nested,fields,bom=_base(before)
    need(nested==spec['nested'],CHANGED)
    _object(raw.decode('utf-8-sig'))
    return before

def present(raw):
    return raw is not None and (BEGIN.encode() in raw or END.encode() in raw)
