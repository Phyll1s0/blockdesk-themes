"""ScenePack v1 and v2. Pure data, deterministic output. Never extract a member-supplied path."""
import base64, binascii, hashlib, json, os, re, shutil, stat, struct, sys, tempfile, zipfile
from pathlib import Path
HERE=Path(__file__).resolve().parent
LEGACY=HERE/'compat' if (HERE/'compat').is_dir() else HERE.parent/'skills/blockdesk-theme'
sys.path.insert(0,str(LEGACY/'scripts'))
from theme import validate, COLORS, DEFAULT

FMT='scene.pack/1'
FMT2='scene.pack/2'
MIB=1024**2
NAMES={'desktop':'桌面与 Dock','finder':'访达','terminal':'终端','chrome':'Chrome','apps':'应用配色','lock':'动态锁屏'}
FILES={'desktop':'desktop/scene.json','finder':'finder/window.png','terminal':'terminal/background.png','chrome':'chrome/1.png','apps':'apps/palette.json','lock':'lock/aerial.mov'}
FINDER_DARK='finder/window-dark.png'
META='manifest.json'
LIMITS={META:65536,FILES['apps']:16384,FILES['desktop']:16*MIB,FILES['lock']:768*MIB,**{p:12*MIB for p in (FILES['finder'],FINDER_DARK,'terminal/background.png','chrome/1.png','chrome/2.png','chrome/3.png')}}
def need(ok,msg):
    if not ok:raise ValueError(msg)
def digest(p):
    h=hashlib.sha256()
    with p.open('rb') as f:
        for block in iter(lambda:f.read(MIB),b''):h.update(block)
    return h.hexdigest()
def dump(d):
    return (json.dumps(d,ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False)+'\n').encode()
def parse(b):
    def obj(pairs):
        out=dict(pairs)
        need(len(out)==len(pairs),'JSON 中有重复字段')
        return out
    def bad(_): raise ValueError('数字格式无效')
    return json.loads(b.decode('utf-8'),object_pairs_hook=obj,parse_constant=bad)
def color(x):
    return isinstance(x,str) and re.fullmatch('#[a-fA-F0-9]{6}',x)
def label(x,maxlen):
    return isinstance(x,str) and x.strip() and x.isprintable() and len(x)<=maxlen
def inventory(m):
    required={'format','id','name','version','components'}
    need(isinstance(m,dict) and required<=set(m)<=required|{'author','license','files','aliases'},'清单字段错误')
    need(m['format'] in (FMT,FMT2),'不支持此主题包版本')
    need(isinstance(m['id'],str) and re.fullmatch('[a-z][a-z0-9-]{0,47}',m['id']),'id 仅限小写字母、数字和连字符，字母开头')
    need(isinstance(m['version'],str) and re.fullmatch(r'(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}',m['version']),'版本号示例 1.0.0')
    need(label(m['name'],36) and all(label(m[k],96) for k in ('author','license') if k in m),'名称、作者或许可声明无效')
    c=m['components']
    need(isinstance(c,dict) and c and set(c)<=set(FILES),'请至少选择一种受支持的组件')
    need((m['format']==FMT2)==('apps' in c),'scene.pack/2 需要应用配色，旧包可用 upgrade 另存。')
    paths=set()
    for k,opt in c.items():
        need(isinstance(opt,dict),'组件选项须为对象')
        paths.add(FILES[k])
        if k=='finder':
            need(not opt or (set(opt)=={'dark'} and opt['dark'] is True),'访达深色背景选项必须为 dark: true')
            if opt:paths.add(FINDER_DARK)
        elif k=='terminal':
            need(set(opt)<={'fg','bg','cursor'} and all(color(v) for v in opt.values()),'终端配色格式应为 #RRGGBB')
        elif k=='chrome':
            n=opt.get('images',1)
            need(set(opt)<={'images','palette'} and type(n) is int and 1<=n<=3,'Chrome 支持 1–3 张图片')
            paths.update('chrome/%d.png'%i for i in range(2,n+1))
            if 'palette' in opt:
                p=opt['palette']
                need(isinstance(p,dict) and set(p)==set(COLORS) and all(color(v) for v in p.values()),'Chrome 需要五种颜色')
        else:need(not opt,'组件含有未定义选项')
    if 'aliases' in m:
        aliases=m['aliases']
        need(m['format']==FMT2 and isinstance(aliases,dict) and aliases and all(
             k in paths and k.endswith('.png') and isinstance(v,str) and v in paths
             and v.endswith('.png') and v not in aliases for k,v in aliases.items()),
             '只可复用实存的 PNG，不允许传入其他路径或嵌套引用。')
    return paths
def png(data):
    need(data.startswith(b'\x89PNG\r\n\x1a\n') and len(data)>=45,'无效 PNG')
    pos=8; has=False; ended=False
    while pos+12<=len(data):
        n,tag=struct.unpack_from('>I4s',data,pos)
        end=pos+n+12
        need(end<=len(data) and binascii.crc32(data[pos+4:end-4])==struct.unpack_from('>I',data,end-4)[0],'PNG 不完整或校验失败')
        if pos==8:
            need(tag==b'IHDR' and n==13,'PNG 缺少头部')
            w,h=struct.unpack_from('>II',data,16)
            need(640<=w<=6144 and 360<=h<=4096 and h<=w<=3*h and w*h<=16000000,'需要 640×360 至 6144×4096 的横向 PNG，最多 1600 万像素')
        else:need(tag not in (b'IHDR',b'acTL'),'请用单帧 PNG')
        if tag==b'IDAT' and n:has=True
        pos=end
        if tag==b'IEND':
            ended=True
            need(n==0 and end==len(data),'PNG 末尾含多余数据')
            break
    need(has and ended,'PNG 图像数据不完整')
def skin(path):
    obj=parse(path.read_bytes())
    validate(obj)
    if 'nightPng' in obj:png(base64.b64decode(obj['nightPng'],validate=True))
    if obj['scene']=='embedded':png(base64.b64decode(obj['png'],validate=True))
    return obj
def asset(path,rel):
    if rel==FILES['apps']:
        import palette
        palette.load(path)
    elif rel.endswith('.json'):skin(path)
    elif rel.endswith('.png'):png(path.read_bytes())
    else:
        with path.open('rb') as f:head=f.read(32)
        need(len(head)==32 and head[4:8]==b'ftyp' and b'qt  ' in head[8:],'锁屏需要原生 QuickTime MOV')
def record(path,rel):
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=LIMITS[rel],f'文件缺失、为链接或过大 {rel}')
    asset(path,rel)
    return {'bytes':path.stat().st_size,'sha256':digest(path)}
def build(m,sources,dest):
    need(dest.suffix=='.scenepack','请使用 .scenepack 扩展名')
    m={k:v for k,v in m.items() if k!='aliases'}  # Recompute sharing after edits.
    paths=inventory(m)
    need(paths==set(sources),'源文件与清单不一致')
    data={k:record(sources[k],k) for k in sorted(paths)}
    if FILES['lock'] in paths and sys.platform=='darwin':
        from adapters.lock import inspect_asset
        inspect_asset(sources[FILES['lock']].resolve())
    m=dict(m,files=data)
    if m['format']==FMT2:
        known={}
        aliases={}
        for k,meta in data.items():
            if k.endswith('.png'):
                first=known.setdefault(meta['sha256'],k)
                if first!=k:aliases[k]=first
        if aliases:m['aliases']=aliases
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as t:
        tmp=Path(t)/'archive'
        with zipfile.ZipFile(tmp,'w',compression=zipfile.ZIP_STORED) as z:
            z.writestr(zipfile.ZipInfo(META),dump(m))
            for rel in sorted(paths-set(m.get('aliases',{}))):
                info=zipfile.ZipInfo(rel)
                if m['format']==FMT2 and rel==FILES['desktop']:
                    info.compress_type=zipfile.ZIP_DEFLATED
                with sources[rel].open('rb') as src,z.open(info,'w') as out:
                    shutil.copyfileobj(src,out,MIB)
        with tempfile.TemporaryDirectory() as t2:read(tmp,Path(t2))
        os.link(tmp,dest)
    return m
def read(path,root):
    # Empty, private directory. Read stored members, never extractall or run payloads.
    need(path.is_file() and path.stat().st_size<850*MIB,'请选用小于 850 MiB 的主题包')
    need(not any(root.iterdir()),'需要空的临时目录')
    with zipfile.ZipFile(path) as z:
        infos=z.infolist()
        names={i.filename for i in infos}
        need(len(infos)==len(names) and META in names and names<=set(LIMITS),'压缩包有重复、缺失或未允许的文件')
        for i in infos:
            mode=stat.S_IFMT(i.external_attr>>16)
            stored=i.compress_type==zipfile.ZIP_STORED and i.compress_size==i.file_size
            compressed=i.filename==FILES['desktop'] and i.compress_type==zipfile.ZIP_DEFLATED and i.compress_size>0
            need(i.orig_filename==i.filename and mode in (0,stat.S_IFREG) and (stored or compressed)
                 and not i.flag_bits&1 and 0<i.file_size<=LIMITS[i.filename],'请使用景匣打包器生成未加密的文件包')
        m=parse(z.read(META)); paths=inventory(m)
        meta=m.get('files')
        need(m['format']==FMT2 or all(i.compress_type==zipfile.ZIP_STORED for i in infos),'旧版只支持未压缩的文件。')
        aliases=m.get('aliases',{})
        need(names==paths-set(aliases)|{META} and isinstance(meta,dict) and set(meta)==paths,'清单与包内资源不一致')
        for rel in sorted(paths-set(aliases))+sorted(aliases):
            out=root/rel;out.parent.mkdir(exist_ok=True)
            source=(root/aliases[rel]).open('rb') if rel in aliases else z.open(rel)
            with source as src,out.open('xb') as dest:
                shutil.copyfileobj(src,dest,MIB)
            item=meta[rel]
            need(isinstance(item,dict) and type(item.get('bytes')) is int and record(out,rel)==item,'校验失败 '+rel)
    return m
