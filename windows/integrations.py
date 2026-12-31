"""Per-user editor and Terminal colors, with exact backups and conflict handling."""
import os, base64, re, json, hashlib, time
from pathlib import Path
import palette
from archive import need, dump, parse
from adapters import appfiles
from service import atomic, DATA, catalog_card, source_asset
EDITORS={'code':'Code','cursor':'Cursor','windsurf':'Windsurf','codium':'VSCodium','antigravity':'Antigravity'}
LABELS=dict(EDITORS,code='VS Code',terminal='Windows Terminal')

def config(key):
    need(key in LABELS,'不支持此目标。')
    if key in EDITORS:return Path(os.environ['APPDATA'])/EDITORS[key]/'User/settings.json'
    root=Path(os.environ['LOCALAPPDATA'])
    choices=[root/'Packages'/('Microsoft.WindowsTerminal'+s+'_8wekyb3d8bbwe')/'LocalState/settings.json' for s in ('','Preview')]
    return next((p for p in choices if p.exists()),root/'Microsoft/Windows Terminal/settings.json')

def hash_of(data):return hashlib.sha256(data).hexdigest()
def load_bytes(p):
    need(p.is_file() and not p.is_symlink() and p.stat().st_size<4*1024**2,'找不到可用的本机配置文件，请先启动一次相应软件。')
    return p.read_bytes()

# Editor settings are JSONC. Mask comments without moving their character positions.
TOKEN=re.compile(r'"(?:\\.|[^"\\])*"|//[^\r\n]*|/\*[\s\S]*?\*/')
def clean(text):
    raw=TOKEN.sub(lambda m:m[0] if m[0].startswith('"') else ' '*len(m[0]),text)
    return re.sub(r'"(?:\\.|[^"\\])*"|,(?=\s*[}\]])',lambda m:' ' if m[0]==',' else m[0],raw)

def object_start(raw,keys):
    def space(i):
        while i<len(raw) and raw[i].isspace():i+=1
        return i
    dec=json.JSONDecoder()
    start=space(0)
    for key in keys:
        i=space(start+1)
        while raw[i]!='}':
            name,i=dec.raw_decode(raw,i)
            i=space(space(i)+1)
            if name==key:
                start=i
                break
            _,i=dec.raw_decode(raw,i)
            i=space(i)
            if raw[i]=='}':break
            i=space(i+1)
        else:raise ValueError('找不到设置项。')
    need(raw[start]=='{','已有设置项格式不兼容。')
    return start

def prepare(original,key,card,look,phase):
    need(look in ('light','dark'),'请选择浅色或深色。')
    scheme=card['palette']
    palette.validate(scheme)
    bom=b'\xef\xbb\xbf' if original.startswith(b'\xef\xbb\xbf') else b''
    text=original[len(bom):].decode('utf-8')
    raw=clean(text)
    doc=parse(raw.encode('utf-8'))
    path=['workbench.colorCustomizations']
    if key=='terminal':
        path=['profiles','defaults']
        c=palette.resolve(scheme,look,'terminal')
        props=dict(foreground=c['ink'],background=c['base'],cursorColor=c['signal'],selectionBackground=c['surface'])
        if 'terminal' in card['images']:
            props.update(backgroundImage=str(source_asset(card['key'],'terminal',phase)),backgroundImageOpacity=0.22,backgroundImageStretchMode='uniformToFill')
    else:
        props=appfiles.editor(palette.resolve(scheme,look,'editor'))
    here=doc
    steps=[]
    for name in path:
        need(isinstance(here,dict),'已有设置格式与景匣不兼容。')
        if name not in here:break
        here=here[name]
        steps.append(name)
    need(isinstance(here,dict),'原有配色不是 JSON 对象，已保留。')
    # Respect individual overrides. Everything added is derived from the selected palette.
    if len(steps)==len(path):
        props={k:v for k,v in props.items() if k not in here}
    need(props,'全部颜色均已自定义，已保留。')
    amount=len(props)
    for name in reversed(path[len(steps):]):props={name:props}
    pos=object_start(raw,steps)+1
    insert=json.dumps(props,ensure_ascii=False,indent=4)[1:-1].rstrip()
    insert+=',\n' if here else '\n'
    if '\r\n' in text:insert=insert.replace('\n','\r\n')
    out=text[:pos]+insert+text[pos:]
    here.update(props)
    need(parse(clean(out).encode('utf-8'))==doc,'无法无损更新已有配置。')
    return bom+out.encode('utf-8'),amount

def receipt_path(key):
    need(key in LABELS,'目标无效。')
    return DATA/'Connections'/(key+'.json')

def info(k):
    p=config(k)
    receipt=receipt_path(k)
    row={'id':k,'label':LABELS[k],'available':p.is_file(),'active':receipt.is_file(),'conflict':False,'path':str(p)}
    if row['active']:
        try:
            r=parse(receipt.read_bytes())
            row.update(conflict=r['path']!=str(p) or r['after']!=hash_of(load_bytes(p)),
                       theme=r['name'],look=r['look'],count=r['count'],paused=r.get('paused',False))
        except Exception:row['conflict']=True
    return row

def change(k,a,restore=False):
    p=config(k)
    receipt=receipt_path(k)
    current=load_bytes(p)
    previous=receipt.read_bytes() if receipt.is_file() else None
    original=current
    if previous:
        record=parse(previous)
        need(record['path']==str(p) and hash_of(current)==record['after'],'配置已被其他软件修改。原文件和备份都已保留。')
        original=base64.b64decode(record['before'],validate=True)
        need(hash_of(original)==record['beforeHash'],'备份有变化，请手动检查。')
    if restore:
        if not previous:return
        need(load_bytes(p)==current,'配置有变化，已保留。')
        atomic(p,original)
        receipt.unlink()
        return
    if a['op']=='suspend':
        if not previous or record.get('paused'):return
        output=original
        new=dict(record,paused=True,after=hash_of(original))
    else:
        if a['op']=='resume':
            if not previous or not record.get('paused'):return
            key=record['key']
            l=record['look']
            phase=record.get('phase','night' if l=='dark' else 'day')
        else:
            key=a.get('terminalKey',a['key']) if k=='terminal' else a['key']
            l=a['look']
            phase=a['phase']
        card=catalog_card(key)
        output,count=prepare(original,k,card,l,phase)
        new=dict(path=str(p),name=card['name'],key=card['key'],look=l,phase=phase,count=count,
                 before=base64.b64encode(original).decode('ascii'),beforeHash=hash_of(original),after=hash_of(output))
    if previous and current==output and parse(previous)==new:return
    need(load_bytes(p)==current,'配置已被其他软件修改。')
    atomic(receipt,dump(new))
    try:atomic(p,output)
    except Exception:
        if previous:atomic(receipt,previous)
        else:receipt.unlink(missing_ok=True)
        raise

def execute(a):
    op=a['op']
    warnings=[]
    if op in ('integrate','restore'):change(a['target'],a,op=='restore')
    if op in ('restoreAll','follow','suspend','resume'):
        for k in LABELS:
            if receipt_path(k).is_file():
                try:change(k,a,op=='restoreAll')
                except Exception as exc:warnings.append(LABELS[k]+' · '+str(exc))
    return dict(targets=[info(k) for k in LABELS],warnings=warnings)
