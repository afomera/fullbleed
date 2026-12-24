"""Capture the native editor with isolated documents, settings and themes."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

MODES = ['split', 'visual', 'source', 'preview']
ROOT = Path(__file__).resolve().parents[1]


def theme_spec(theme):
    if theme.lower() in ('dark', 'light'):
        return theme.title(), '' if theme.lower() == 'dark' else '-light', None
    path = Path(theme).resolve()
    palette = json.loads(path.read_text())
    name = palette['name']
    suffix = re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')
    if not suffix or suffix in ('dark', 'light', 'system') or type(palette['dark']) is not bool:
        raise ValueError(f'Invalid or reserved theme name or appearance in {path}')
    for key in json.loads((ROOT / 'themes/Dark.json').read_text()):
        if key not in ('name', 'dark') and not re.fullmatch('#[0-9a-fA-F]{6}', palette[key]):
            raise ValueError(f'Invalid {key} color in {path}')
    return name, '-' + suffix, str(path)


def capture(themes, modes, output):
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT / '.build') as scratch:
        files = []
        for theme in themes:
            name, suffix, path = theme_spec(theme)
            folder = Path(scratch) / ('shots' + suffix)
            folder.mkdir()
            env = {k: v for k, v in os.environ.items() if not k.startswith('FULLBLEED_')}
            env.update(FULLBLEED_SITE='1', FULLBLEED_SITE_THEME=name,
                       FULLBLEED_CAPTURE_DIR=str(folder), FULLBLEED_MODES=','.join(modes))
            if path:
                env['FULLBLEED_THEME_FILE'] = path
            subprocess.run([sys.executable, 'tests/smoke.py'], cwd=ROOT, env=env, check=True)
            for mode in modes:
                image = folder / f'site-{mode}.png'
                dest = folder / f'{mode}{suffix}.webp'
                subprocess.run(['magick', image, '-strip', '-define', 'webp:lossless=true', dest], check=True)
                stats = subprocess.check_output(['magick', dest, '-colorspace', 'gray', '-format',
                                                '%w %h %[fx:maxima-minima]', 'info:'], text=True).split()
                if int(stats[0]) < 1000 or int(stats[1]) < 600 or float(stats[2]) < .3:
                    raise RuntimeError(f'Unexpected capture for {name} {mode} ({stats})')
                files.append(dest)
        # Replace assets only after every requested capture has succeeded.
        for file in files:
            file.replace(output / file.name)
            print(output / file.name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--themes', nargs='+', default=['dark', 'light'], help='dark, light or palette JSON paths')
    parser.add_argument('--modes', nargs='+', choices=MODES, default=MODES)
    parser.add_argument('--output', type=Path, default=ROOT / 'site/assets')
    args = parser.parse_args()
    capture(args.themes, args.modes, args.output)
