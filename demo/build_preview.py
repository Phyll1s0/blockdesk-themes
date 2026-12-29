"""Build the offline Tidal Radio demo. Usage: python3 demo/build_preview.py /tmp/Tidal-Radio.html"""

import argparse
import base64
from pathlib import Path

HERE = Path(__file__).resolve().parent
IMAGES = ('desktop', 'day', 'terminal', 'finder', 'finder-day', 'chrome')
ASSETS = {f'{name}.png': 'image/png' for name in IMAGES}
ASSETS['lock.mp4'] = 'video/mp4'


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
