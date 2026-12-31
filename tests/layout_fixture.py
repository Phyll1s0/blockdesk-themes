"""Small v5 fixtures authored entirely from the original Blockwild demo."""
from pathlib import Path
import json
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'pack'))
import skinpack_v4 as envelope

BLOCK=ROOT/'examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack'


def tree(vertical=False,required=True):
    badge='assets/control.png'
    controls=[dict(type='image',asset=badge,width=30,height=30),
              dict(type='label',bind='world.phase'),
              dict(type='button',label='Apps',action=dict(id='open',surface='apps'),icon=badge),
              dict(type='button',label='Terminal',action=dict(id='terminal')),
              dict(type='button',label='Space 2',action=dict(id='workspace',number=2)),
              dict(type='spacer',expand=True),dict(type='label',bind='clock.local')]
    portal=dict(type='column' if vertical else 'row',children=controls,padding=8,gap=7)
    edge=dict(presentation='edge',edge='right' if vertical else 'bottom',title='Tools',root=portal,
              width=162 if vertical else 940,height=650 if vertical else 76)
    collection=dict(type='collection',label='Applications',source='apps.installed',expand=True,
                    arrangement='list' if vertical else 'grid')
    if not vertical:
        collection['columns']=4
    header=dict(type='row',gap=12,children=[
        dict(type='label',bind='world.name',role='title'),dict(type='spacer',expand=True),
        dict(type='button',label='Close',action=dict(id='close'))])
    body=[header,dict(type='search',label='Look up'),collection,
          dict(type='row',gap=8,children=[
              dict(type='button',label='Dusk',action=dict(id='preview_phase',phase='dusk')),
              dict(type='button',label='Auto',action=dict(id='follow_clock'))])]
    window=dict(presentation='window',title='Inventory',height=514,width=704,
                root=dict(type='column',children=body,padding=14,gap=10))
    return dict(format='scene.layout/1',entry='apps',surfaces={'bar':edge,'apps':window},required=required)


def build(dest,vertical=False,required=True,base=BLOCK):
    with tempfile.TemporaryDirectory() as work:
        src=Path(work).resolve()
        manifest=envelope.read(base,src)
        paths={key:src/key for key in manifest.pop('files')}
        paths['assets/control.png']=paths['assets/wy-compass.png']
        manifest.update(format=envelope.FMT5,ui=tree(vertical,required))
        return envelope.build(manifest,paths,Path(dest).resolve())


def transit(destination):
    with tempfile.TemporaryDirectory() as work:
        src=Path(work).resolve()
        manifest=envelope.read(BLOCK,src)
        paths={path:src/path for path in manifest.pop('files')}
        recipe=json.loads((ROOT/'examples/roscaelifer/manifest.json').read_bytes())
        manifest.update(interface=recipe['interface'],setup=recipe['setup'],id='transit-test')
        return envelope.build(manifest,paths,destination)


if __name__=='__main__':
    directory=Path(sys.argv[1]).resolve()
    transit(directory/'transit.scenepack')
    for name,vertical in [('bar',False),('list',True)]:
        build(directory/(name+'.scenepack'),vertical=vertical)
