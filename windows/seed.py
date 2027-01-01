"""Build six bundled, validated themes using the upstream engine and artwork."""
import json, sys, shutil, base64, tempfile
from pathlib import Path
import service
from service import archive,cache,v4,FILES,dump,parse
import pack

SRC=Path(__file__).resolve().parents[1]
OUT=Path(sys.argv[1]).resolve()
ART=Path(sys.argv[2]).resolve()
LIB=OUT/'Worlds'
UI=OUT/'ui'
def run(*args):
    old=sys.argv
    try:
        sys.argv=['pack.py',*map(str,args)]
        pack.run(pack.args())
    finally:sys.argv=old

def skin(file,name,day,zones,appearance,colors,night=None,material='alloy'):
    encode=lambda p:base64.b64encode(p.read_bytes()).decode('ascii')
    data=dict(name=name,format='blockdesk.skin/1',material=material,scene='embedded',palette=colors,
              hotspots=parse(zones.read_bytes()),appearance=parse(appearance.read_bytes()),png=encode(day))
    if night:data['nightPng']=encode(night)
    file.write_bytes(dump(data))
    archive.skin(file)

def tidal(tmp,target):
    h=SRC/'demo/harbor'
    d=SRC/'demo/art'
    s=tmp/'radio.blockskin'
    skin(s,'潮汐电台',d/'day.png',h/'zones.json',h/'appearance.json',
         dict(base='#091526',surface='#15273B',accent='#71E9D3',signal='#FFB46D',ink='#E2F4FF'),d/'desktop.png')
    run('create',target,'--name','潮汐电台','--id','tidal-radio','--version','1.7.0',
        '--author','Phyll1s0','--license','MIT','--desktop',s,'--bars',h/'bars/bars.json','--items',h/'items/items.json',
        '--finder',d/'finder-day.png','--finder-dark',d/'finder.png','--apps',h/'palette.json',
        '--terminal',d/'terminal.png','--fg','#E2F4FF','--bg','#091526','--cursor','#71E9D3',
        '--chrome',d/'chrome.png','--lock',d/'lock.mp4','--entry',d/'entry.mov')

def station(tmp,target):
    base=tmp/'base.scenepack'
    root=SRC/'examples/roscaelifer'
    manifest=parse((root/'manifest.json').read_bytes())
    name='七号线 · 星港总站'
    manifest.update(name=name,id='starport-line-seven',license='MIT')
    colors=parse((root/'palette.json').read_bytes())
    s=tmp/'train.blockskin'
    skin(s,name,ART/'day.png',SRC/'demo/channel/zones.json',root/'appearance.json',colors['dark'],material='tape')
    bars=tmp/'bars.json'
    bars.write_bytes(dump(dict(appIcons='system',dock='glass',mark='star',indicator='dash',accent='#F4F710',signal='#52E5FF')))
    run('create',base,'--name',name,'--id',manifest['id'],'--version','1.10.0','--license','MIT','--desktop',s,'--apps',root/'palette.json',
        '--bars',bars,'--finder',ART/'menu-day.png','--finder-dark',ART/'menu-night.png','--terminal',ART/'menu-night.png',
        '--fg','#F4F7FA','--bg','#101114','--cursor','#F4F710')
    manifest['components']['launcher']['assets']={'icon':'assets/mark.png'}
    refs={k:(ART/Path(k).name if k!=v4.BASE else base) for k in v4.inventory(manifest)}
    v4.build(manifest,refs,target)

def main():
    LIB.mkdir(parents=True,exist_ok=True)
    (UI/'worlds').mkdir(parents=True,exist_ok=True)
    shutil.copyfile(SRC/'macos/Resources/Orbit.png',UI/'orbit.png')
    built=[]
    with tempfile.TemporaryDirectory() as folder:
        tmp=Path(folder)
        for name,builder in [('Tidal-Radio',tidal),('Starport',station)]:
            out=tmp/(name+'.scenepack')
            builder(tmp,out)
            shutil.copyfile(out,LIB/out.name)
            built.append(LIB/out.name)
    ex=SRC/'examples'
    for p in [ex/'skinpack-v4/Blockwild-Wayfarer-v4.scenepack',*[ex/('original-worlds/'+t+'/'+t+'-v4.scenepack') for t in ['orbit','garden','atelier']]]:
        shutil.copyfile(p,LIB/p.name)
        built.append(LIB/p.name)
    index={}
    for src in built:
        key=archive.digest(src)
        dest=UI/'worlds'/key
        card=cache(src,key,dest,True)
        index[key]=src.name
        print(card['name'],card['format'],len(card['zones']),card['components'])
    (LIB/'index.json').write_bytes((json.dumps(index,indent=2,ensure_ascii=False)+'\n').encode('utf-8'))
if __name__=='__main__':main()
