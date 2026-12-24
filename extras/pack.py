"""Package the language badges and readable third-party notices losslessly."""
import json
from pathlib import Path
import plistlib
from zipfile import ZipFile, ZIP_DEFLATED
import lzma

build = Path('.build')
icons = json.loads(Path('icons/languages.json').read_text())
# Binary plists share identical SVGs across aliases. XZ preserves all path coordinates.
packed = lzma.compress(plistlib.dumps(icons, fmt=plistlib.FMT_BINARY))
assert plistlib.loads(lzma.decompress(packed)) == icons
(build / 'Languages.xz').write_bytes(packed)

# The site and app share one gallery. Deep links carry only a catalog key.
gallery = {key: json.loads(Path(f'site/themes/{key}.json').read_text()) for key in ('palettes', 'families', 'contrast')}
(build / 'Themes.xz').write_bytes(lzma.compress(json.dumps(gallery, separators=(',', ':')).encode()))

with ZipFile(build / 'Licenses.zip', 'w', ZIP_DEFLATED, compresslevel=9) as licenses:
    for file in [Path('LICENSE-Blood.txt'), Path('icons/LICENSE-Material.txt'),
                 build / 'syntax/LICENSE-Oniguruma.txt', build / 'ThirdParty.txt']:
        licenses.write(file, file.name)
