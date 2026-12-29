"""Build a local-only viewer using fixed relative links, never embedded media."""
from pathlib import Path
import argparse
import json
import os
import tempfile

here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("folder", type=Path)
folder = parser.parse_args().folder.resolve()
assets = [
    "art/day.png", "art/night.png", "art/finder.png", "art/terminal.png", "art/chrome.png",
    "login/sky.jpg", "login/day.mp4", "login/dusk.mp4", "login/night.mp4",
    "preview/工坊-1920.png", "preview/夜晚.png"
]
for asset in assets:
    if not (folder / asset).is_file():
        parser.error(f"找不到 {asset}")
html = (here / 'preview.template.html').read_text(encoding='utf-8')
if not (folder / 'art/newtab.png').is_file():
    html = html.replace('art/newtab.png', 'art/chrome.png').replace('Chrome 新标签页预览图', 'Chrome 背景图')
if not (folder / 'art/finder-dark.png').is_file():
    html = html.replace('art/finder-dark.png', 'art/finder.png')
zones = json.loads((here / 'zones.json').read_text(encoding='utf-8'))
html = html.replace('__ZONES__', json.dumps(zones).replace('<', r'\u003c'))
editor = ['动效', '热点', '外观']
if not all((folder / 'preview' / f'编辑-{tab}.png').is_file() for tab in editor):
    editor = []
html = html.replace('__EDITOR__', json.dumps(editor))
dest = folder / 'Preview.html'
with tempfile.TemporaryDirectory(dir=folder) as tmp:
    staging = Path(tmp) / dest.name
    staging.write_text(html, encoding='utf-8')
    os.replace(staging, dest)
print(dest)
