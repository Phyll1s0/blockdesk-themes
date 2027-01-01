"""Encode previews of the native demo. Never re-encode the original theme files."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import subprocess
import sys

WORLDS = ('station', 'forest')
VIEWS = ('scene','menu','inventory','wheel','atlas','picker','settings')
PHASES = ('dawn','day','dusk','night')


def encode(job):
    source, dest = job
    subprocess.run(['cwebp','-quiet','-q','91','-m','5','-sharp_yuv','-resize','1920','1080',
                    str(source),'-o',str(dest)],check=True)


def build(root, dest):
    jobs, seen, index = [], {}, {}
    for world in WORLDS:
        folder = root / world
        links = json.loads((folder / 'links.json').read_bytes())
        entries = {}
        for phase in PHASES:
            for view in VIEWS:
                key = phase + '-' + view
                source = folder / (key + '.png')
                digest = hashlib.sha256(source.read_bytes()).hexdigest()
                if digest not in seen:
                    seen[digest] = world + '-' + key + '.webp'
                    jobs.append((source,dest / seen[digest]))
                targets = [[item['to'],*item['bounds']] for item in links[key]]
                for action,x,y,w,h in targets:
                    assert action in (*PHASES,*VIEWS,'swap','light')
                    assert 0 <= x < x+w <= 1441 and 0 <= y < y+h <= 811
                entries[key] = [seen[digest],targets]
        index[world] = entries
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(encode,jobs))
    # Use a local script so double-clicking the demo works with file:// too.
    (dest / 'screens.js').write_text('window.SceneFrames = ' +
            json.dumps(index,separators=(',',':'))+';\n',encoding='utf-8')
    print(len(jobs),'distinct native views')


if __name__ == '__main__':
    build(Path(sys.argv[1]),Path(sys.argv[2]))
