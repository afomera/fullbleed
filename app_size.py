"""Keep the site download and installed size in sync with the verified release."""
from pathlib import Path
import plistlib
import re
import sys

app = Path(sys.argv[1])
page = Path('site/index.html')
size = sum(f.lstat().st_size for f in app.rglob('*') if f.is_symlink() or f.is_file())
label = f'{size / 1_000_000:.1f} MB'
html, count = re.subn(r'(?<=<span data-size="app">)[\d.]+ MB(?=</span>)', label, page.read_text())
if not size or not count:
    raise SystemExit('Missing app bundle or size label')
if len(sys.argv) > 2:
    version = plistlib.loads((app / 'Contents/Info.plist').read_bytes())['CFBundleShortVersionString']
    name = f'FullBleed-{version}-arm64.dmg'
    if sys.argv[2] != name or not (Path('site/downloads') / name).is_file():
        raise SystemExit('Missing matching DMG')
    html, links = re.subn(r'(?<=href="downloads/)FullBleed-[\d.]+-arm64\.dmg(?=")', name, html)
    html, labels = re.subn(r'(?<=<span data-version>)v[\d.]+(?=</span>)', 'v' + version, html)
    if links != 2 or labels != 2:
        raise SystemExit('Expected two versioned homepage downloads')
print(f'{app} {size:,} bytes ({label})')
page.write_text(html)
