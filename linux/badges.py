"""Pack the macOS language artwork into a single local SVGZ texture."""
import base64
import gzip
import json
import math
import re
from pathlib import Path
from xml.sax.saxutils import escape

catalog = Path('icons/languages.json')
icons = json.loads(catalog.read_text()) if catalog.exists() else {}
unique = {}
aliases = {key: unique.setdefault(svg, len(unique)) for key, svg in icons.items()}
columns = max(1, math.ceil(math.sqrt(len(unique))))
size = columns * 16
art = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}">']
if icons:
    license_text = Path('icons/LICENSE-Material.txt').read_text()
    art.append(f'<metadata>{escape(license_text)}</metadata>')
for svg, i in unique.items():
    x, y = i % columns * 16, i // columns * 16
    # Gradient and clip paths have document-wide identifiers.
    for name in re.findall(r' id="([^"]+)"', svg):
        svg = svg.replace(f' id="{name}"', f' id="badge{i}-{name}"')
        svg = svg.replace(f'url(#{name})', f'url(#badge{i}-{name})')
    art.append(svg.replace('<svg ', f'<svg x="{x}" y="{y}" width="16" height="16" ', 1))
art.append('</svg>')
data = gzip.compress(''.join(art).encode(), mtime=0)
print('namespace fullbleed')
print('priv fn badge_data() -> str {"' + base64.b64encode(data).decode() + '"}')
print('priv fn badge_keys() -> str {' + json.dumps(json.dumps(aliases, separators=(',', ':'))) + '}')
print('priv fn badge_columns() -> u64 {' + str(columns) + '}')
