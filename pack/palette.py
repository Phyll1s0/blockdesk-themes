"""Portable colors. A theme may describe looks, never app paths or settings."""
import colorsys
from archive import COLORS, DEFAULT, FILES, color, need, parse, skin

FORMAT='scene.colors/1'
LOOKS=('light','dark')
ROLES=('editor','terminal','reading')
LABELS={'light':'浅色','dark':'深色','editor':'编辑器','terminal':'终端','reading':'阅读'}
LIMIT=16384

def rgb(c):
    return tuple(int(c[i:i+2],16)/255 for i in (1,3,5))

def hexcolor(values):
    return '#'+''.join('%02X'%max(0,min(255,round(c*255))) for c in values)

def mix(a,b,t):
    return hexcolor(x*(1-t)+y*t for x,y in zip(rgb(a),rgb(b)))

def luminance(c):
    return sum(w*(x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4)
               for w,x in zip((.2126,.7152,.0722),rgb(c)))

def contrast(a,b):
    x,y=sorted((luminance(a),luminance(b)))
    return (y+.05)/(x+.05)

def readable(c,bg,amount=4.5):
    # Minimal shift towards black or white. Never silently change an authored pack.
    if contrast(c,bg)>=amount:
        return c
    end=max(('#000000','#FFFFFF'),key=lambda x:contrast(x,bg))
    for n in range(1,101):
        value=mix(c,end,n/100)
        if contrast(value,bg)>=amount:
            return value
    return end

def resolve(data,look,role=None):
    return dict(data[look],**data.get('overrides',{}).get(role,{}).get(look,{}))

def _colors(d,partial=False):
    need(isinstance(d,dict) and d and (set(d)<=set(COLORS) if partial else set(d)==set(COLORS))
         and all(color(v) for v in d.values()),'配色只接受 base、surface、accent、signal、ink 的 #RRGGBB 值。')

def validate(data):
    need(isinstance(data,dict) and {'format',*LOOKS}<=set(data)<={'format','overrides',*LOOKS}
         and data['format']==FORMAT,'请使用 scene.colors/1 的日夜配色。')
    for k in LOOKS:_colors(data[k])
    extra=data.get('overrides',{})
    need(isinstance(extra,dict) and set(extra)<=set(ROLES),'只能单独调整编辑、终端和阅读三种场景。')
    for role,pair in extra.items():
        need(isinstance(pair,dict) and pair and set(pair)<=set(LOOKS),'分场景配色请指定 light 或 dark。')
        for d in pair.values():_colors(d,True)
    for role in (None,*extra):
        for k in LOOKS:
            row=resolve(data,k,role)
            name=LABELS.get(role,'通用')+LABELS[k]
            need((luminance(row['base'])>luminance(row['ink']))==(k=='light'),
                 name+'的背景与文字明暗顺序不对。')
            for bg in ('base','surface'):
                need(contrast(row['ink'],row[bg])>=4.5,name+'的正文与 '+bg+' 对比度低于 4.5，请调整 ink。')
    return data

def audit(data):
    validate(data)
    return {role or 'general':{k:round(min(contrast(d['ink'],d[x]) for x in ('base','surface')),2)
            for k in LOOKS for d in [resolve(data,k,role)]} for role in (None,*ROLES)}

def load(file):
    need(not file.is_symlink() and file.is_file() and 0<file.stat().st_size<=LIMIT,'请选择不超过 16 KiB 的配色 JSON。')
    return validate(parse(file.read_bytes()))

def derive(seed):
    """Keep a useful original look. Build the other look at matched hue."""
    _colors(seed)
    def tone(c,l,saturation):
        h,_,s=colorsys.rgb_to_hls(*rgb(c))
        return hexcolor(colorsys.hls_to_rgb(h,l,min(s,saturation)))
    result={'format':FORMAT}
    for k in LOOKS:
        day=k=='light'
        base=tone(seed['base'],.972 if day else .086,.52)
        surface=tone(seed['surface'],.926 if day else .15,.40)
        ink=tone(seed['ink'],.158 if day else .941,.48)
        if (luminance(seed['base'])>.5 if day else luminance(seed['base'])<.16) and all(
                contrast(seed['ink'],seed[bg])>=4.5 for bg in ('base','surface')):
            base,surface,ink=(seed[x] for x in ('base','surface','ink'))
        result[k]=dict(base=base,surface=surface,ink=ink,accent=readable(seed['accent'],surface,3),
                       signal=readable(seed['signal'],surface,3))
    return validate(result)

def from_pack(m,root):
    components=m['components']
    if 'apps' in components:
        return load(root/FILES['apps'])
    seed=dict(zip(COLORS,['#'+v for v in DEFAULT]))
    if 'desktop' in components:
        seed=skin(root/FILES['desktop'])['palette']
    elif 'palette' in components.get('chrome',{}):
        seed=components['chrome']['palette']
    elif 'terminal' in components:
        for k,v in components['terminal'].items():
            seed[dict(bg='base',fg='ink',cursor='accent')[k]]=v
    return derive(seed)

def seeded(accent,signal=None):
    need(color(accent) and (signal is None or color(signal)),'请输入 #RRGGBB 色号。')
    hue,light,sat=colorsys.rgb_to_hls(*rgb(accent))
    if signal is None:
        signal=hexcolor(colorsys.hls_to_rgb((hue+.455)%1,.67,min(.85,max(.34,sat))))
    def tone(l,s):
        return hexcolor(colorsys.hls_to_rgb(hue,l,min(s,sat)))
    return derive(dict(base=tone(.092,.49),surface=tone(.16,.40),accent=accent,
                       signal=signal,ink=tone(.935,.58)))

def suggest(image):
    import subprocess, sys, tempfile
    from pathlib import Path
    import archive
    need(not image.is_symlink() and image.is_file() and 0<image.stat().st_size<=12*1024**2,'请选择本机横向 PNG。')
    raw=image.read_bytes()
    archive.png(raw)
    if sys.platform.startswith('linux'):
        return _portable_swatches(raw)
    need(sys.platform=='darwin','此平台暂不支持图片取色，也可以直接指定色号。')
    folder=Path(__file__).resolve().parent
    with tempfile.TemporaryDirectory() as temp:
        file=Path(temp)/'art.png'
        file.write_bytes(raw)
        tool=folder/'extract'
        if not tool.is_file():
            tool=Path(temp)/'extract'
            result=subprocess.run(['/usr/bin/xcrun','swiftc','-swift-version','5',folder/'extract.swift',
                                   folder/'swatch_cli.swift','-o',tool],capture_output=True,timeout=90)
            need(result.returncode==0,'取色需要先安装 Mac 命令行工具。')
        result=subprocess.run([tool,file],capture_output=True,timeout=25)
        need(result.returncode==0,'图片没有足够的不透明颜色，试试直接指定色号。')
        swatches=parse(result.stdout)
    need(isinstance(swatches,list) and swatches and all(color(v) for v in swatches),'取色结果无效。')
    return swatches

def _portable_swatches(raw):
    """Bounded deterministic PNG color sampling; no external tool or host writes."""
    import io
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("Linux 图片取色需要 Pillow（如 python3-pil），或直接指定色号。") from exc
    # The caller already validates byte and dimension bounds with archive.png.
    # Downsample once, before visiting individual pixels, and ignore transparency.
    from collections import defaultdict
    groups=defaultdict(lambda:[0,0,0,0])
    with Image.open(io.BytesIO(raw),formats=["PNG"]) as im:
        im.thumbnail((96,96),Image.Resampling.BOX)
        for r,g,b,a in im.convert("RGBA").getdata():
            if a<128:continue
            row=groups[(r//16,g//16,b//16)]
            row[0]+=a;row[1]+=r*a;row[2]+=g*a;row[3]+=b*a
    need(bool(groups),"图片没有足够的不透明颜色，试试直接指定色号。")
    candidates=[]
    for weight,r,g,b in groups.values():
        c=hexcolor((r/weight/255,g/weight/255,b/weight/255))
        values=rgb(c);sat=max(values)-min(values)
        light=luminance(c)
        score=weight*(.45+sat)*(.7+.3*(1-abs(light-.5)*2))
        candidates.append((score,weight,c))
    selected=[]
    for _,_,c in sorted(candidates,reverse=True):
        if all(sum((a-b)**2 for a,b in zip(rgb(c),rgb(old)))>.045 for old in selected):
            selected.append(c)
        if len(selected)==6:break
    return selected

def from_swatches(swatches):
    accent=swatches[0]
    def hue(c):return colorsys.rgb_to_hls(*rgb(c))[0]
    def separation(c):
        delta=abs(hue(c)-hue(accent))
        return min(delta,1-delta)*(max(rgb(c))-min(rgb(c)))
    second=max(swatches,key=separation)
    return seeded(accent,second if separation(second)>.075 else None)
