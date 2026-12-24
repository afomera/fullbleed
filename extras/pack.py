"""Package the language badges and readable third-party notices losslessly."""
import json
from pathlib import Path
import plistlib
from zipfile import ZipFile, ZIP_DEFLATED
import zlib

build = Path('.build')
icons = json.loads(Path('icons/languages.json').read_text())
# Binary plists share identical strings across aliases. Foundation's zlib
# decompressor takes a raw DEFLATE stream, without the zlib header/trailer.
encoder = zlib.compressobj(level=9, wbits=-15)
packed = encoder.compress(plistlib.dumps(icons, fmt=plistlib.FMT_BINARY)) + encoder.flush()
assert plistlib.loads(zlib.decompress(packed, -15)) == icons
(build / 'Languages.deflate').write_bytes(packed)

with ZipFile(build / 'Licenses.zip', 'w', ZIP_DEFLATED, compresslevel=9) as licenses:
    for file in [Path('LICENSE-Blood.txt'), Path('icons/LICENSE-Material.txt'),
                 build / 'syntax/LICENSE-Oniguruma.txt', build / 'ThirdParty.txt']:
        licenses.write(file, file.name)
