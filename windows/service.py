"""ScenePack's Windows bridge. Transfer validated data only, never run a package."""
import base64, copy, hashlib, json, os, re, shutil, sys, tempfile, time, uuid, zipfile
from pathlib import Path

APP = Path(__file__).resolve().parent
sys.path.insert(0, str(APP / "engine" if (APP / "engine").exists() else APP.parent / "pack"))
import archive, barart, itemschema, palette, videos, worldpack, distribute
from adapters import appfiles
from archive import need, dump, parse, FILES, member
from worldpack import v4
DATA = Path(os.environ.get("SCENEPACK_DATA", str(Path(os.environ['LOCALAPPDATA']) / 'ScenePack')))
LIB = DATA / 'Themes'
CACHE = DATA / 'Media'
BUILT = APP / 'Worlds'
PRESETS = {
    'tidal-radio': '潮汐电台', 'starport-line-seven':'星港总站', 'blockwild-wayfarer-v4': '方块原野',
    'world-garden':'纸间花园', 'world-orbit':'轨道天文台', 'world-atelier':'黄铜工坊',
}
TYPES = list(itemschema.TYPES)
ROOT_URL = "https://media.scene.local/"
def atomic(p, data):
    p.parent.mkdir(parents=True,exist_ok=True)
    part=p.with_name(p.name+'.'+uuid.uuid4().hex+'.tmp')
    try:
        part.write_bytes(data)
        os.replace(part,p)
    finally:
        part.unlink(missing_ok=True)

def keycheck(key):
    need(isinstance(key,str) and re.fullmatch('[a-f0-9]{64}',key),'找不到这套主题。')
    return key

def find(key):
    keycheck(key)
    for path in BUILT/'index.json', LIB/'index.json':
        if not path.exists(): continue
        index=parse(path.read_bytes())
        if key in index:
            p=path.parent / index[key]
            need(p.resolve().parent==path.parent.resolve() and p.is_file() and archive.digest(p)==key,
                 '主题包已变化，请重新导入。')
            return p
    raise ValueError('主题已移除，请重新导入。')

def cache(path,key,dest,builtin=False):
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        m=worldpack.read(path,root)
        public=worldpack.public(m)
        c=m['components']
        scheme=palette.from_pack(m,root)
        cover={}
        images={}
        skin={}
        bars={}
        items={}
        phases={}
        layers={}
        blocked=[]
        steps={}
        layout=None
        ui={}
        dest.mkdir(parents=True,exist_ok=True)
        def put(name, source, suffix='.png'):
            name=name+suffix
            if isinstance(source,bytes): (dest/name).write_bytes(source)
            else: shutil.copyfile(source,dest/name)
            return ('https://scene.local/worlds/' if builtin else ROOT_URL)+key+'/'+name
        if 'desktop' in c:
            skin=archive.skin(root/FILES['desktop'])
            for field,phase in [('png','day'),('nightPng','night')]:
                if field in skin:cover[phase]=put(phase,base64.b64decode(skin.pop(field)))
            if not cover:
                cover['day']='https://scene.local/orbit.png'
        if 'bars' in c:
            bars,slots=barart.load(root/FILES['bars'])
            for i,slot in enumerate(slots):
                images['bar-'+slot]=put('b'+str(i),root/barart.rel(slot))
        if 'items' in c:
            items=itemschema.rules(root/FILES['items'])['rules']
            for t,v in items.items():
                if v.get('icon'):images['icon-'+t]=put('icon-'+t,root/itemschema.filename(t))
        if worldpack.WORLD in m:
            blocked=[r['key'] for r in worldpack.support(m) if r['blocked']]
            if 'desktop' in c:
                data=worldpack.recipe(m,root)
                assets={k:put('a'+str(i),root/worldpack.OUTER/k) for i,k in enumerate(data['images'])}
                for phase,row in data['phases'].items():
                    parts=row['parts']
                    for part in parts.values():
                        part['assets']={k:assets[v] for k,v in part['assets'].items()}
                    layers[phase]=parts
                    bg=parts.get('desktop',{}).get('assets',{}).get('background')
                    if bg:cover[phase]=bg
                layout=data.get('layout')
                if layout:images.update(assets)
                ui=data.get('interface',{})
        if cover:
            for phase in v4.PHASES:
                cover.setdefault(phase,cover.get('night',cover['day']) if phase in ('dusk','night') else cover['day'])
        for k in ['finder','terminal','chrome','lock','entry']:
            if k in c:
                f=root/member(c,k)
                images[k]=put(k,f,f.suffix)
                if k=='finder' and c[k].get('dark'):images['finder-dark']=put('finder-dark',root/archive.FINDER_DARK)
                if k=='chrome':
                    for i in range(2,c[k].get('images',1)+1):images['chrome-'+str(i)]=put('chrome-'+str(i),root/('chrome/%d.png'%i))
        ident=public['id']
        obj=dict(key=key,builtin=builtin,name=PRESETS.get(ident,public['name']) if builtin else public['name'],
                 author=public.get('author',''),version=public.get('version',''),format=public['format'],
                 size=path.stat().st_size,components=list(c),blocked=blocked,settings=skin.get('appearance',{}),
                 schedule=v4.phase_schedule(public) if worldpack.WORLD in m else v4.DEFAULT_PHASES,
                 zones=skin.get('hotspots',[]),images=images,cover=cover,layers=layers,bars=bars,items=items,
                 palette=scheme,codes=appfiles.share_codes(scheme),contrast=palette.audit(scheme),ui=ui,layout=layout,
                 style=skin.get('material','alloy'),entry=public.get('setup',{}).get('start','scene'))
        atomic(dest/'card.json',dump(obj))
        return obj

def index():
    p=LIB/'index.json'
    return parse(p.read_bytes()) if p.is_file() else {}

def collect():
    entries=[]
    problems=[]
    for p in (BUILT/'index.json',LIB/'index.json'):
        if not p.is_file(): continue
        try:
            catalog=parse(p.read_bytes())
            need(isinstance(catalog,dict),'索引不是对象')
        except Exception as e:
            problems.append(('内置' if p.parent==BUILT else '个人')+'主题索引已损坏，原文件已保留 · '+str(e))
            continue
        for key,name in catalog.items():
            try:
                keycheck(key)
                src=p.parent/name
                need(src.resolve().parent==p.parent.resolve() and src.is_file(),'文件已移动')
                folder=(APP/'ui/worlds' if p.parent==BUILT else CACHE)/key
                card=folder/'card.json'
                if not card.exists() and p.parent==LIB:cache(find(key),key,folder)
                obj=parse(card.read_bytes())
                need(obj['key']==key,'主题索引无效')
                entries.append(obj)
            except Exception as e:problems.append(str(name)+' · '+str(e))
    import windows_video
    return dict(themes=entries,problems=problems,types={k:v[0] for k,v in itemschema.TYPES.items()},
                canClip=windows_video.available())

def wrap_skin(src,out):
    s=archive.skin(src)
    m=dict(name=s['name'],format=archive.FMT,id='skin-'+archive.digest(src)[:12],version='1.0.0',components={'desktop':{}})
    archive.build(m,{FILES['desktop']:src},out)

def ingest(source):
    need(source.is_file() and not source.is_symlink() and source.suffix.lower() in ('.scenepack','.blockskin')
         and 0<source.stat().st_size<850*archive.MIB,'请选择本地主题包或 .blockskin 文件。')
    LIB.mkdir(parents=True,exist_ok=True)
    CACHE.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=LIB) as tmp:
        draft=Path(tmp)/'copy.scenepack'
        if source.suffix.lower()=='.blockskin':wrap_skin(source,draft)
        else:shutil.copyfile(source,draft)
        key=archive.digest(draft)
        if key in parse((BUILT/'index.json').read_bytes()):
            return parse((APP/'ui/worlds'/key/'card.json').read_bytes())
        idx=index()
        need(isinstance(idx,dict),'个人主题索引已损坏，原文件已保留。')
        temp=Path(tmp)/'card'
        card=cache(draft,key,temp)
        final=LIB/(key+'.scenepack')
        if not final.exists():os.replace(draft,final)
        else:need(archive.digest(final)==key,'已有副本被其他软件改动。')
        if not (CACHE/key).exists():os.replace(temp,CACHE/key)
        else:
            for f in temp.iterdir():os.replace(f,CACHE/key/f.name)
        idx[key]=final.name
        atomic(LIB/'index.json',dump(idx))
        return card

def remove(key):
    idx=index()
    keycheck(key)
    need(key in idx,'内置主题不能移除。')
    for receipt in (DATA/'Connections').glob('*.json'):
        record=parse(receipt.read_bytes())
        if record.get('active',True) or record.get('paused',False):
            need(key not in (record.get('key'),record.get('artKey')),
                 '仍有应用或浏览器使用此主题。请先在「应用配色」恢复相应配置或停止同步。')
    src=find(key)
    bin=DATA/'Removed'
    bin.mkdir(exist_ok=True)
    dest=bin/(key+'-'+uuid.uuid4().hex[:6])
    dest.mkdir()
    src.rename(dest/src.name)
    try:
        idx.pop(key)
        atomic(LIB/'index.json',dump(idx))
    except Exception:
        (dest/src.name).rename(src)
        raise
    if (CACHE/key).is_dir(): (CACHE/key).rename(dest/'preview')
    return {'removed':key}

def selected_file(token):
    need(isinstance(token,str) and re.fullmatch(r'[a-f0-9]{32}\.(png|mov|mp4)',token),'请重新选择素材。')
    f=CACHE/'inputs'/token
    need(f.is_file() and not f.is_symlink(),'素材不存在，请重新选择。')
    return f

def phase_file(src,tmp):
    # v4 permits only a subset of PNG ancillary chunks. Authoring from an older
    # camera export may need a copy without EXIF. Preserve and verify the IDATs.
    raw=src.read_bytes()
    archive.png(raw,browser=True)
    at=8
    chunks=[raw[:8]]
    while at+12<=len(raw):
        end=at+12+int.from_bytes(raw[at:at+4],'big')
        if raw[at+4:at+8]!=b'eXIf':chunks.append(raw[at:end])
        at=end
    data=b''.join(chunks)
    v4.validate_png(data)
    if raw==data:return src.resolve()
    out=tmp/(uuid.uuid4().hex+'.png')
    out.write_bytes(data)
    return out.resolve()

def edit(a):
    with tempfile.TemporaryDirectory() as t:
        tmp=Path(t)
        source=tmp/'raw'
        source.mkdir()
        old=worldpack.read(find(a['key']),source) if a.get('key') else None
        m=worldpack.base(copy.deepcopy(old)) if old else dict(format=archive.FMT3,id='win-'+uuid.uuid4().hex[:12],
                   license='local-only',components={},version='1.0.0')
        m.pop('files',None)
        m.pop('aliases',None)
        m['name']=a['name'].strip()
        m['license']='local-only'
        need(archive.label(m['name'],36),'请填写 1 到 36 个字符的名称。')
        c=m['components']
        def write(rel,data):
            p=source/rel
            p.parent.mkdir(exist_ok=True,parents=True)
            p.write_bytes(data)
        def save(k,opts,data):
            write(FILES[k],data)
            c[k]=opts
        inputs={k:selected_file(v) for k,v in a.get('inputs',{}).items()}
        scheme=a['palette']
        palette.validate(scheme)
        save('apps',{},dump(scheme))
        if 'desktop' in c or 'day' in inputs:
            s=archive.skin(source/FILES['desktop']) if 'desktop' in c else dict(format='blockdesk.skin/1',scene='embedded',material='alloy')
            s.update(name=m['name'],palette=scheme['dark'],appearance=a['appearance'],hotspots=a['zones'])
            for k,f in [('day','png'),('night','nightPng')]:
                if k in inputs:
                    s['scene']='embedded'
                    s[f]=base64.b64encode(inputs[k].read_bytes()).decode('ascii')
            save('desktop',{},dump(s))
        else:
            need(not set(inputs).intersection(v4.PHASES),'请先选择白天背景。')
        for k in ['finder','terminal','chrome']:
            if k in inputs:
                opts=c.get(k,{})
                if k=='chrome':opts.update(images=opts.get('images',1),palette=scheme['dark'])
                save(k,opts,inputs[k].read_bytes())
        if 'finder-dark' in inputs:
            need('finder' in c,'深色文件柜需要配套浅色背景。')
            write(archive.FINDER_DARK,inputs['finder-dark'].read_bytes())
            c['finder']={'dark':True}
        if 'terminal' in c:
            tc=palette.resolve(scheme,'dark','terminal')
            c['terminal']=dict(fg=tc['ink'],bg=tc['base'],cursor=tc['accent'])
        extra={}
        videos.update(c,extra,lock=inputs.get('lock'),entry=inputs.get('entry'),
                      no_lock=a.get('noLock',False),no_entry=a.get('noEntry',False))
        for role in ('lock','entry'):
            if role in inputs:
                import windows_video
                if windows_video.tool('ffprobe'):videos.validate(inputs[role],role,c[role])
        art=set(c.get('bars',{}).get('art',[]))
        params=a.get('bars',{})
        rules=a.get('items',{})
        for k,p in inputs.items():
            if k.startswith('bar-'):
                slot=k[4:]
                need(barart.valid(slot),'图层无效。')
                art.add(slot)
                write(barart.rel(slot),p.read_bytes())
            if k.startswith('icon-'):
                tag=k[5:]
                need(tag in TYPES,'类型无效。')
                rules.setdefault(tag,{}).pop('color',None)
                rules[tag]['icon']=True
                write(itemschema.filename(tag),p.read_bytes())
        if params or art:
            if art:params['art']=sorted(art)
            save('bars',{'art':sorted(art)} if art else {},dump(params))
        if rules:
            icons=itemschema.icons({'rules':rules})
            style=itemschema.rules(source/FILES['items']).get('style','paper') if 'items' in c else 'paper'
            save('items',{'icons':icons} if icons else {},dump(dict(format=itemschema.KIND,style=style,rules=rules)))
        else:c.pop('items',None)
        m['format']=archive.FMT3
        paths={rel:extra.get(rel,source/rel) for rel in archive.inventory(m)}
        base=tmp/'base.scenepack'
        archive.build(m,paths,base)
        outer=copy.deepcopy(old.get(worldpack.WORLD)) if old else None
        if outer or any(k in inputs for k in ['dawn','dusk']) or a.get('customClock'):
            need('desktop' in c,'设置四时段需要一张桌面图。')
            if not outer:outer=dict(format=v4.FMT,version=m['version'],base=v4.BASE,id=m['id'],components={'desktop':{}})
            outer.update(name=m['name'],license='local-only',phases=a['schedule'])
            refs={k:(source/worldpack.OUTER/k).resolve() for k in outer.pop('files',{})}
            refs[v4.BASE]=base
            for phase in v4.PHASES:
                if phase in inputs:
                    n='assets/'+phase+'-'+uuid.uuid4().hex[:8]+'.png'
                    refs[n]=phase_file(inputs[phase],tmp)
                    dest=outer['components'].setdefault('desktop',{}).setdefault('variants',{}).setdefault(phase,{})
                    dest.setdefault('assets',{})['background']=n
            out=tmp/'edited.scenepack'
            v4.build(outer,{k:refs[k] for k in v4.inventory(outer)},out)
        else:out=base
        return ingest(out)

def export_pack(a):
    dest=Path(a['dest'])
    need(not dest.exists() and dest.suffix.lower()=='.scenepack','请填写一个新的 .scenepack 文件名。')
    # Do not expose a partial file on a failed export. Windows rename is
    # atomic on this volume and will not replace a concurrently created file.
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        path=Path(tmp)/'verified.scenepack'
        build_export(a,path)
        with tempfile.TemporaryDirectory() as staging:worldpack.read(path,Path(staging))
        if os.name=='nt':path.rename(dest)
        else:os.link(path,dest)
    return dict(size=dest.stat().st_size,path=str(dest))

def build_export(a,path):
    src=find(a['key'])
    mode=a.get('mode','full')
    if mode=='full':
        with src.open('rb') as original,path.open('xb') as dest:shutil.copyfileobj(original,dest)
    elif mode in ('lite','colors'):
        distribute.write_copy(src,path,mode=mode)
    elif mode=='clip':
        distribute.write_copy(src,path,mode=mode,seconds=a.get('seconds',15))
    elif mode=='subset':
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp)
            m=worldpack.read(src,folder)
            base=worldpack.base(copy.deepcopy(m))
            base.pop('files',None)
            base.pop('aliases',None)
            base['components']={k:v for k,v in base['components'].items() if k in a['parts']}
            base['format']=archive.version(base['components'])
            stage=folder/'selection.scenepack'
            archive.build(base,{n:folder/n for n in archive.inventory(base)},stage)
            if worldpack.WORLD in m and 'desktop' in base['components']:
                worldpack.rebuild(m,folder,stage,path)
            else:
                with stage.open('rb') as original,path.open('xb') as dest:shutil.copyfileobj(original,dest)
    else:raise ValueError('不支持此导出类型。')

def catalog_card(key):
    keycheck(key)
    for folder in (APP/'ui/worlds',CACHE):
        card=folder/key/'card.json'
        if card.is_file():return parse(card.read_bytes())
    raise ValueError('请重新选择主题。')

def source_asset(key,role,phase):
    need(phase in v4.PHASES,'时段无效。')
    item=catalog_card(key)
    url=item['cover'].get(phase) if role=='desktop' else item['images'].get(role)
    need(url,'缺少此素材。')
    if url=='https://scene.local/orbit.png': return APP/'ui/orbit.png'
    parent=(APP/'ui/worlds' if item['builtin'] else CACHE)/key
    local=parent/url.split('/')[-1]
    need(local.resolve().parent==parent.resolve() and local.is_file(),'素材已变化。')
    return local

def chrome(a):
    key=a['key']
    phase=a['phase']
    c=catalog_card(key)
    image=source_asset(key,'chrome' if c['images'].get('chrome') else 'desktop',phase)
    colors=c['palette']['light' if phase in ('day','dawn') else 'dark']
    rgb=lambda tag:list(bytes.fromhex(colors[tag][1:]))
    theme=dict(images={'theme_ntp_background':'scene.png'},colors={
        'frame':rgb('base'),'toolbar':rgb('surface'),'ntp_background':rgb('base'),
        'ntp_text':rgb('ink'),'tab_text':rgb('ink'),'bookmark_text':rgb('ink'),'ntp_link':rgb('accent')},
        properties={'ntp_background_alignment':'center','ntp_background_repeat':'no-repeat'})
    target=Path(a['dest'])/('ScenePack-'+key[:7]+'-'+phase+'-'+uuid.uuid4().hex[:5])
    target.mkdir()
    shutil.copyfile(image,target/'scene.png')
    (target/'manifest.json').write_bytes(dump(dict(manifest_version=3,name=c['name']+' · ScenePack',version='1.0',theme=theme)))
    return {'path':str(target)}

def action(a):
    op=a['op']
    if op=='linkArt':
        card=catalog_card(a['key'])
        result={}
        for tag,rule in card['items'].items():
            need(tag in TYPES,'未知文件类型。')
            art=dict(label=rule.get('tag',''),color=rule.get('color',card['palette']['dark']['accent']))
            if rule.get('icon'):art['image']=str(source_asset(a['key'],'icon-'+tag,'day'))
            result[tag]=art
        return result
    if op=='themeFiles':
        card=catalog_card(a['key'])
        target=Path(a['dest'])/('ScenePack-colors-'+uuid.uuid4().hex[:6])
        for key in ('common','codex','typora','obsidian','zed','ghostty','iterm'):
            folder=target/key
            folder.mkdir(parents=True,exist_ok=True)
            for n,body in zip(appfiles.files(key),appfiles.render(key,card['palette'])):
                (folder/Path(n).name).write_bytes(body)
        return {'path':str(target)}
    if op=='folderMake':
        import argparse,creator
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'new.scenepack'
            creator.make(argparse.Namespace(dir=Path(a['folder']),out=path,id=None,name=None,version='1.0.0',
                                           author=None,license='local-only',on_login=None))
            return ingest(path)
    if op=='load':return collect()
    if op=='import':return ingest(Path(a['file']))
    if op=='edit':return edit(a)
    if op=='remove':return remove(a['key'])
    if op=='export':return export_pack(a)
    if op=='chrome':return chrome(a)
    if op=='palette':
        scheme=palette.seeded(a['accent'],a.get('signal'))
        return dict(palette=scheme,contrast=palette.audit(scheme))
    if op=='codes':
        palette.validate(a['palette'])
        return dict(codes=appfiles.share_codes(a['palette']),contrast=palette.audit(a['palette']))
    if op in ('integrations','integrate','restore','restoreAll','follow','suspend','resume','browserPrepare','browserDisable'):
        import integrations
        import browser_theme
        result=integrations.execute(a)
        try:
            mode={'browserPrepare':'prepare','browserDisable':'disable','restoreAll':'disable','follow':'sync','suspend':'suspend','resume':'resume'}.get(op)
            result['browser']=browser_theme.publish(a,mode) if mode else browser_theme.status()
        except Exception as e:
            if op in ('browserPrepare','browserDisable'):raise
            result['warnings'].append('浏览器 · '+str(e))
        return result
    if op=='asset':
        return {'path':str(source_asset(a['key'],a['role'],a['phase']))}
    raise ValueError('不支持此操作。')

if __name__=='__main__':
    sys.path.insert(0,str(APP))
    try:
        payload=parse(sys.stdin.buffer.read())
        result=dict(ok=True,value=action(payload))
    except (Exception,KeyboardInterrupt) as e:
        result=dict(ok=False,error=str(e)[:480] or '处理失败，请检查主题与文件权限。')
    sys.stdout.buffer.write(dump(result))
