"""Build local MV3 files from trusted templates. Never change a browser profile."""
import json, io, contextlib, shutil, tempfile, hashlib, re, os
from pathlib import Path
from archive import NAMES, COLORS, DEFAULT, LEGACY, digest, dump, need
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

def plan(path,opt):
    if matches(path,opt):return dict(status='same',detail='已匹配本机 Chrome 素材。未检查扩展是否启用。')
    dst=OUT/identity(path,opt)
    if dst.exists():
        try:
            if not dst.is_symlink() and tree(dst)==json.loads((OUT/(dst.name+'.json')).read_text()):
                return dict(status='same',detail='本地扩展已生成。首次启用仍需在 Chrome 加载。',folder=str(dst))
        except (ValueError,OSError):pass
        return dict(status='blocked',detail='已导出的 Chrome 文件发生了更改，保留现状。')
    return dict(status='ready',detail='生成标签栏、新标签页和 Google 样式。需在 Chrome 手动加载，不会更改浏览器权限。')
def apply(path,opt,backup):
    row=plan(path,opt)
    if row['status']=='same':return dict(changed=False,detail=row['detail'])
    need(row['status']=='ready',row['detail'])
    dest=OUT/identity(path,opt); OUT.mkdir(parents=True,exist_ok=True)
    index=OUT/(dest.name+'.json')
    need(not dest.is_symlink() and not index.exists() and not index.is_symlink(),'Chrome 目录已占用')
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        bundle=Path(temp)/'bundle'
        with contextlib.redirect_stdout(io.StringIO()):
            export_chrome(dict(name='景匣',material='tape',palette=palette(opt)),bundle,browser_image=path.read_bytes())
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
        hashes=tree(bundle)
        state=dict(changed=True,folder=str(dest),key=dest.name,hashes=hashes,detail='已生成 Chrome 组件，需在 chrome://extensions 分别加载所需子目录。')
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
        need(not folder.is_symlink() and tree(folder)==receipt['hashes'],'已手动更改 Chrome 文件，保留现状。')
        os.rename(folder,backup/'chrome-export')
    (OUT/(key+'.json')).unlink(missing_ok=True)
    return '已收回本次导出的文件。如已手动加载，请在 Chrome 手动移除对应扩展。'
