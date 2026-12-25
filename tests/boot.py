"""Time fresh release processes through first frame submission, window show and focus.

Runs offscreen with disposable settings. Excludes Launch Services, compositor
latency and quit. The first run is reported separately, not assumed disk-cold.
"""
import os
from pathlib import Path
import select
from statistics import median
import subprocess
import tempfile
import time

binary = Path(os.getenv('APP', 'FullBleed.app')).resolve()/'Contents/MacOS/FullBleed'
cases = {
    'Start screen': ([], {}),
    'Blank draft': ([], {'FULLBLEED_TEST_SKIP_START': '1'}),
    'Playground (Split)': ([Path('examples/Playground.md').resolve()], {}),
}


def launch(root, args, extra, measure=None):
    env = {k:v for k,v in os.environ.items() if not k.startswith('FULLBLEED_')}
    env.update(FULLBLEED_TEST='1', FULLBLEED_SOCKET=str(root/'unused.sock'))
    env.update(extra)
    start = time.perf_counter_ns()
    proc = subprocess.Popen([binary, *args], env=env, stderr=subprocess.PIPE, bufsize=0)
    try:
        log = b''
        while select.select([proc.stderr], [], [], 10)[0]:
            data = os.read(proc.stderr.fileno(), 4096)
            if not data:
                break
            log += data
            if b'WINDOW ' in log:
                if measure is not None:
                    return measure(proc.pid)
                return (time.perf_counter_ns()-start)/1e6
        raise RuntimeError('No ready window: '+log.decode(errors='replace'))
    finally:
        time.sleep(.1)
        if proc.poll() is None:
            proc.terminate()
        proc.wait(timeout=5)


def benchmark(tmp):
    names = list(cases)
    times = {name: [] for name in names}
    for trial in range(8):
        for name in names:
            times[name].append(launch(Path(tmp).resolve(), *cases[name]))
        names = names[1:]+names[:1]
        print(f'Round {trial+1}:', *(f'{key} {row[-1]:.1f} ms' for key,row in times.items()), flush=True)
    for name, (first, *repeat) in times.items():
        print(f'{name}: first {first:.1f} ms, median {median(repeat):.1f} ms, '
              f'range {min(repeat):.1f}–{max(repeat):.1f} ms ({len(repeat)} repeats)')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        benchmark(tmp)
