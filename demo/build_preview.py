"""Build the offline Tidal Radio demo. Usage: python3 demo/build_preview.py /tmp/Tidal-Radio.html"""

import argparse
import base64
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
IMAGES = ('desktop', 'day', 'terminal', 'finder', 'finder-day', 'chrome')
ASSETS = {f'{name}.png': 'image/png' for name in IMAGES}
ASSETS['lock.mp4'] = 'video/mp4'
ASSETS['entry.mov'] = 'video/mp4'  # H.264 ISO media, read by the browser directly


def standalone():
    """Inline the known local artwork, leaving GitHub as an explicit download link."""
    html = (HERE / 'index.html').read_text(encoding='utf-8')
    for filename, mime in ASSETS.items():
        src = f'src="art/{filename}"'
        if html.count(src) != 1:
            raise ValueError(f'Expected exactly one {src} in index.html')
        data = (HERE / 'art' / filename).read_bytes()
        if not data:
            raise ValueError(f'Empty asset: {filename}')
        encoded = base64.b64encode(data).decode('ascii')
        html = html.replace(src, f'src="data:{mime};base64,{encoded}"')
    if 'src="art/' in html:
        raise ValueError('Unpacked assets remain in the demo')
    # Keep the canvas and icons byte-identical to the public sample.
    def inline(match):
        image=HERE / match[1]
        return 'url("data:image/png;base64,'+base64.b64encode(image.read_bytes()).decode('ascii')+'")'
    html=re.sub(r'url\("((?:harbor/(?:bars|items)|art/marks)/[a-z-]+\.png)"\)',inline,html)
    if 'url("harbor/' in html or 'url("art/' in html:
        raise ValueError('Missing inline artwork')
    # Embed the validated palette, not a second copy of the artwork.
    with tempfile.TemporaryDirectory() as tmp:
        mini = Path(tmp) / 'Tidal-Radio-Colors.scenepack'
        colors = json.loads((HERE / 'harbor/palette.json').read_bytes())
        canonical = Path(tmp) / 'palette.json'
        canonical.write_text(json.dumps(colors, ensure_ascii=False, sort_keys=True, indent=2,
                                        allow_nan=False) + '\n', encoding='utf-8')
        subprocess.run([sys.executable, '-I','-B',str(HERE.parent/'pack/pack.py'),'create',str(mini),
                        '--apps',str(canonical),'--id','tidal-radio','--name','潮汐电台',
                        '--author','Phyll1s0','--version','1.7.0','--license','MIT'],check=True,stdout=subprocess.DEVNULL)
        target='https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio-Colors.scenepack'
        if html.count(target)!=1:raise ValueError('Missing palette download')
        html=html.replace(target,'data:application/zip;base64,'+base64.b64encode(mini.read_bytes()).decode('ascii'))
    return html


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path, help='Standalone HTML file to create')
    args = parser.parse_args()
    dest = args.output.resolve()
    if dest == (HERE / 'index.html').resolve() or dest.suffix.lower() != '.html':
        parser.error('Choose a separate .html output path')
    try:
        html = standalone()
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(html, encoding='utf-8')
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(f'{dest} ({dest.stat().st_size / (1024 * 1024):.1f} MiB)')


if __name__ == '__main__':
    main()
