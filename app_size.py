"""Show the signed application's file size in decimal MB, as in Finder."""
from pathlib import Path
import re
import sys

app = Path(sys.argv[1])
page = Path('site/index.html')
size = sum(f.lstat().st_size for f in app.rglob('*') if f.is_symlink() or f.is_file())
label = f'{size / 1_000_000:.1f} MB'
html, count = re.subn(r'(?<=<span data-size="app">)[\d.]+ MB(?=</span>)', label, page.read_text())
if not size or not count:
    raise SystemExit('Missing app bundle or size label')
print(f'{app} {size:,} bytes ({label})')
page.write_text(html)
