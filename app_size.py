"""Keep the site download and installed size in sync with the verified release."""
from pathlib import Path
import plistlib
import re
import sys

app = Path(sys.argv[1])
arch = sys.argv[3] if len(sys.argv) > 3 else 'arm64'
field = {'arm64': 'app', 'x86_64': 'intel'}[arch]
page = Path('site/index.html')
size = sum(f.lstat().st_size for f in app.rglob('*') if f.is_symlink() or f.is_file())
label = f'{size / 1_000_000:.1f} MB'
html, count = re.subn(rf'(?<=<span data-size="{field}">)[\d.]+ MB(?=</span>)', label, page.read_text())
if not size or not count:
    raise SystemExit('Missing app bundle or size label')
if len(sys.argv) > 2:
    version = plistlib.loads((app / 'Contents/Info.plist').read_bytes())['CFBundleShortVersionString']
    name = f'FullBleed-{version}-{arch}.dmg'
    if sys.argv[2] != name or not (Path('site/downloads') / name).is_file():
        raise SystemExit('Missing matching DMG')
    html, labels = re.subn(r'(?<=<span data-version>)v[\d.]+(?=</span>)', 'v' + version, html)
    if labels != 2:
        raise SystemExit('Expected two homepage version labels')
print(f'{app} {size:,} bytes ({label})')
page.write_text(html)
