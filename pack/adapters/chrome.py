"""Build local MV3 files from trusted templates. Never change a browser profile."""
import json, io, contextlib, shutil, tempfile, hashlib, re, os, stat, struct
from pathlib import Path
from archive import COLORS, DEFAULT, LEGACY, LIMITS, digest, dump, need, parse, png
from chrome_pack import export_chrome
LIVE=Path.home()/'Library/Application Support/Blockdesk Workshop/Chrome'
OUT=LIVE.parent/'Packs/Chrome'
def targets(path,opt):
    n=opt.get('images',1)
    files={'newtab/scene.png':path,'theme/scene.png':path,'google-site/scene.png':path if n==1 else path.with_name('2.png')}
    if n>=2:files['newtab/eclipse.png']=path.with_name('2.png')
    if n==3:files['newtab/Coffee.png']=path.with_name('3.png')
    return files
def palette(opt):
    return opt.get('palette',dict(zip(COLORS,['#'+v for v in DEFAULT])))
def identity(path,opt):
    files=targets(path,opt)
    return hashlib.sha256(dump([palette(opt),{k:digest(v) for k,v in files.items()}])).hexdigest()[:20]
def matches(path,opt):
    try:
        expected=targets(path,opt)
        if (LIVE/'newtab/Coffee.png').exists()!=('newtab/Coffee.png' in expected):return False
        if (LIVE/'newtab/eclipse.png').exists()!=('newtab/eclipse.png' in expected):return False
        for k,p in expected.items():
            if digest(LIVE/k)!=digest(p):return False
        css=(LIVE/'newtab/palette.css').read_text()
        return all(re.search(r'--'+k+r'\s*:\s*'+v+r'\s*;',css,re.I) for k,v in palette(opt).items())
    except OSError:return False

def tree(root):
    return {str(p.relative_to(root)):digest(p) for p in root.rglob('*') if p.is_file() and not p.is_symlink()}

def _render(bundle,path,opt,*,icons=True):
    with contextlib.redirect_stdout(io.StringIO()):
        export_chrome(dict(name='景匣',material='tape',palette=palette(opt)),bundle,browser_image=path.read_bytes(),icons=icons)
    for key,p in targets(path,opt).items():shutil.copyfile(p,bundle/key)
    for part in ('theme','newtab','google-site'):
        f=bundle/part/'manifest.json'
        obj=json.loads(f.read_text());obj['name']='景匣 · '+{'theme':'标签栏','newtab':'新标签页','google-site':'Google 外观'}[part]
        f.write_bytes(dump(obj))
    n=opt.get('images',1)
    if n>1:
        tab=bundle/'newtab';html=tab/'index.html'
        html.write_text(html.read_text().replace('data-gallery="off"','data-gallery="on"'))
        css=(LEGACY/'chrome/newtab/style.css').read_text()
        if n==3:
            js=tab/'tab.js';code=js.read_text()
            need("['tea','eclipse']" in code,'找不到轮播模板')
            js.write_text(code.replace("['tea','eclipse']","['coffee','tea','eclipse']"))
            css+='\n[data-frame=coffee] .street{background-image:url(Coffee.png);background-position:center center}\n'
        (tab/'style.css').write_text(css)
    doc=bundle/'README.md'
    doc.write_text(doc.read_text().replace('Blockdesk','景匣'))

@contextlib.contextmanager
def _directory(name,parent=None):
    fd=os.open(name,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=parent)
    try:
        yield fd
        current=os.stat(name,dir_fd=parent,follow_symlinks=False)
        need(os.path.samestat(os.fstat(fd),current),'Chrome 目录已被替换')
    finally:
        os.close(fd)

def _read_file(parent,name,limit):
    def opener(name,flags):
        return os.open(name,flags|os.O_NOFOLLOW|os.O_NONBLOCK,dir_fd=parent)
    with open(name,'rb',opener=opener) as f:
        info=os.fstat(f.fileno())
        need(stat.S_ISREG(info.st_mode) and info.st_nlink==1 and 0<info.st_size<=limit,'Chrome 文件异常')
        data=f.read(limit+1)
        need(len(data)==info.st_size,'Chrome 文件已改变')
        return data

THEME_CACHE='Cached Theme.pak'

def _check_theme_cache(directory):
    # Chrome 159 writes a Chromium DataPack v5 next to the unpacked theme.
    # It is derived browser data, never a template input or part of the index.
    data=_read_file(directory,THEME_CACHE,96*1024*1024)
    error='Chrome 主题缓存结构异常'
    need(len(data)>=24 and data[:8]==b'\x05'+bytes(7),error)
    count,aliases=struct.unpack_from('<HH',data,8)
    start=12+(count+1)*6+aliases*4
    need(0<count and start<len(data),error)
    offsets=[struct.unpack_from('<I',data,14+6*i)[0] for i in range(count+1)]
    need(offsets[0]==start and offsets[-1]==len(data) and offsets==sorted(offsets),error)

def _compare(directory,template):
    # Only descend into directories and read names present in the trusted template.
    files={p.name:p for p in template.iterdir()}
    present=set(os.listdir(directory))
    if template.name=='theme' and THEME_CACHE in present:
        _check_theme_cache(directory)
        present.remove(THEME_CACHE)
    need(present==set(files),'Chrome 目录内容不符')
    for name,expected in files.items():
        if expected.is_dir():
            with _directory(name,directory) as part:
                _compare(part,expected)
        else:
            need(_read_file(directory,name,expected.stat().st_size)==expected.read_bytes(),'Chrome 文件与模板不符')

def verify_export(key):
    """Rebuild from the only variable inputs. A writable checksum index cannot authorize scripts."""
    need(isinstance(key,str) and re.fullmatch('[a-f0-9]{20}',key),'无法识别 Chrome 导出标识')
    try:
        # /var and /tmp can be system aliases on macOS. Reject links beneath them.
        need(not any(p.is_symlink() for p in OUT.parents if p.parent!=Path(p.anchor)),'Chrome 父目录不能使用链接')
        with _directory(OUT) as base, _directory(key,base) as folder, tempfile.TemporaryDirectory() as tmp:
            index=parse(_read_file(base,key+'.json',65536))
            source=Path(tmp)/'1.png'
            with _directory('newtab',folder) as tab:
                css=_read_file(tab,'palette.css',1024).decode('ascii')
                colors=dict(re.findall(r'--([a-z]+): (#[0-9A-Fa-f]{6});',css))
                need(set(colors)==set(COLORS),'Chrome 配色异常')
                names=os.listdir(tab)
                count=3 if 'Coffee.png' in names else 2 if 'eclipse.png' in names else 1
                for i,name in enumerate(('scene.png','eclipse.png','Coffee.png')[:count],1):
                    data=_read_file(tab,name,LIMITS['chrome/1.png'])
                    png(data)
                    source.with_name('%d.png'%i).write_bytes(data)
            opt=dict(images=count,palette=colors)
            need(identity(source,opt)==key,'Chrome 标识与素材不符')
            bundle=Path(tmp)/'bundle'
            # Exports before 1.10 had no mark. Recreate that exact trusted
            # template when verifying an old installation, without rewriting it.
            _render(bundle,source,opt,icons='mark-16.png' in names)
            need(index==tree(bundle),'Chrome 导出摘要不符')
            _compare(folder,bundle)
    except (OSError,ValueError,RecursionError) as exc:
        raise ValueError('Chrome 导出目录未通过核验，请检查目录、文件和摘要是否完整。') from exc
    return OUT/key

def plan(path,opt):
    if matches(path,opt):return dict(status='same',detail='本机已有匹配的 Chrome 素材。请在浏览器中确认启用情况。')
    dst=OUT/identity(path,opt)
    if any(p.exists() or p.is_symlink() for p in (dst,dst.with_suffix('.json'))):
        try:verify_export(dst.name)
        except ValueError:return dict(status='blocked',detail='已导出的 Chrome 文件发生了更改，保留现状。')
        return dict(status='same',detail='已导出 Chrome 组件。可用景匣「安装到 Chrome」助手加载，请在浏览器中确认启用情况。',folder=str(dst))
    return dict(status='ready',detail='导入后可用景匣「安装到 Chrome」助手加载标签栏、新标签页和 Google 样式。请在浏览器中确认启用情况。')

def apply(path,opt,backup):
    row=plan(path,opt)
    if row['status']=='same':return dict(changed=False,detail=row['detail'])
    need(row['status']=='ready',row['detail'])
    dest=OUT/identity(path,opt); OUT.mkdir(parents=True,exist_ok=True)
    index=OUT/(dest.name+'.json')
    need(not dest.is_symlink() and not index.exists() and not index.is_symlink(),'Chrome 目录已占用')
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        bundle=Path(temp)/'bundle'
        _render(bundle,path,opt)
        hashes=tree(bundle)
        state=dict(changed=True,folder=str(dest),key=dest.name,hashes=hashes,detail='已导出 Chrome 组件。可用景匣「安装到 Chrome」助手加载，请在浏览器中确认启用情况。')
        (backup/'chrome.json').write_bytes(dump(state))
        with index.open('xb') as f:f.write(dump(hashes))
        bundle.rename(dest)
    return state
def undo(receipt,backup):
    if not receipt:
        marker=backup/'chrome.json'
        if not marker.exists():return '没有生成浏览器文件。'
        receipt=json.loads(marker.read_text())
    key=receipt['key']
    need(re.fullmatch('[a-f0-9]{20}',key),'无法识别浏览器恢复记录')
    folder=OUT/key
    if folder.exists():
        verify_export(key)
        actual=tree(folder)
        actual.pop('theme/'+THEME_CACHE,None)
        need(not folder.is_symlink() and actual==receipt['hashes'],'已手动更改 Chrome 文件，保留现状。')
        os.rename(folder,backup/'chrome-export')
    (OUT/(key+'.json')).unlink(missing_ok=True)
    return '已收回本次导出的文件。如已手动加载，请在 Chrome 手动移除对应扩展。'
