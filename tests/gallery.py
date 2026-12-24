"""The gallery, download and app must agree on all theme fields."""
import json
from pathlib import Path
import re

catalog = json.loads(Path('site/themes/palettes.json').read_text())
schema = json.loads(Path('themes/Dark.json').read_text())
names = {'dark', 'light', 'system'}

def luminance(color):
    components = (int(color[i:i+2], 16) / 255 for i in (1, 3, 5))
    linear = (c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4 for c in components)
    return sum(w*c for w,c in zip((.2126, .7152, .0722), linear))

def contrast(a, b):
    low, high = sorted((luminance(a), luminance(b)))
    return (high + .05)/(low + .05)

for slug, theme in catalog.items():
    assert re.fullmatch('[a-z0-9-]+', slug) and len(slug) < 100
    assert theme.keys() == schema.keys(), slug
    assert isinstance(theme['dark'], bool)
    name = theme['name'].strip().casefold()
    assert name and name not in names, name
    names.add(name)
    for key in theme.keys() - {'name', 'dark'}:
        assert re.fullmatch('#[a-fA-F0-9]{6}', theme[key]), (slug, key)
    assert contrast(theme['button'], theme['buttonText']) >= 4.5, slug
    for fg in ('ink', 'muted', 'accent', 'violet', 'blue', 'green', 'gold'):
        for bg in ('editor', 'code', 'paper'):
            assert contrast(theme[fg], theme[bg]) >= 4.5, (slug, fg, bg)
print(f'PASS — {len(catalog)} unique editor themes, schema and text contrast')

families = json.loads(Path('site/themes/families.json').read_text())
paired = set()
for slug, family in families.items():
    assert re.fullmatch('[a-z0-9-]+', slug) and len(slug) < 100
    assert family['name'].strip()
    for tone in ('light', 'dark'):
        member = family[tone]
        assert member not in paired and catalog[member]['dark'] == (tone == 'dark'), slug
        paired.add(member)
assert families['github'] == dict(name='GitHub', light='github-light', dark='github-dark')
print(f'PASS — {len(families)} theme families with unique light and dark variants')
