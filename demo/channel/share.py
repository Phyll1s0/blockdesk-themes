"""Bundle only checked-in public artwork into one offline HTML preview."""
import argparse
from base64 import b64encode
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent


def media(name, kind):
    return 'data:' + kind + ';base64,' + b64encode((ROOT/'screens'/name).read_bytes()).decode('ascii')


def build():
    doc = (ROOT/'index.html').read_text(encoding='utf-8')
    js = (ROOT/'player.js').read_text(encoding='utf-8')
    css = (ROOT/'player.css').read_text(encoding='utf-8')
    frames = (ROOT/'screens/screens.js').read_text(encoding='utf-8')
    data = json.loads(frames.split('=', 1)[1].strip().removesuffix(';'))
    images = {}
    for world in ('station','forest'):
        for name, _ in data[world].values():
            if not re.fullmatch(r'(station|forest)-(day|dusk|dawn|night)-(menu|scene|inventory|atlas|wheel|picker|settings)\.webp',name):
                raise ValueError('请重新生成预览画面')
            if name not in images:
                images[name] = media(name,'image/webp')
    script = frames + 'window.SceneImages=' + json.dumps(images,separators=(',',':')) + ';\n' + js
    if '</script' in script.lower():
        raise ValueError('请检查演示脚本')
    digest=b64encode(hashlib.sha256(script.encode()).digest()).decode('ascii')
    doc = doc.replace("script-src 'self' file:; img-src 'self' file:; media-src 'self' file:; style-src 'self' file: 'unsafe-inline'",
                      "script-src 'sha256-"+digest+"'; img-src data:; media-src data:; style-src 'unsafe-inline'")
    doc = doc.replace('<link rel="stylesheet" href="player.css">','<style>'+css+'</style>')
    doc = re.sub(r'<script defer src="[^"]+"></script>\n?', '', doc)
    doc = doc.replace(' src="screens/station-dusk-scene.webp"','')
    doc = doc.replace('src="screens/preview.mp4"','src="'+media('preview.mp4','video/mp4')+'"')
    doc = re.sub(r'<noscript>.*?</noscript>','<noscript>请允许这份离线演示运行脚本。</noscript>',doc)
    return doc.replace('</body>','<script>'+script+'</script>\n</body>')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output',type=Path)
    args = parser.parse_args()
    if args.output.suffix.lower()!='.html':
        parser.error('输出文件名须以 .html 结尾')
    html = build()
    with args.output.open('x',encoding='utf-8',newline='\n') as f:
        f.write(html)
    print(args.output)
