"""Pack Material language icons as data. No browser or JS is shipped."""
from pathlib import Path
import json
import sys
root=Path(sys.argv[1])
catalog=json.loads((root/'dist/material-icons.json').read_text())
names={**catalog['fileExtensions'], **catalog['languageIds']}
icons={}
for key,name in names.items():
    if key.isalnum() and len(key)<25 and (root/'icons'/f'{name}.svg').exists():
        icons[key]=(root/'icons'/f'{name}.svg').read_text()
Path(__file__).with_name('languages.json').write_text(json.dumps(icons,separators=(',',':')))
