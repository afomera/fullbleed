"""Measure fresh offscreen macOS processes, without UI test callbacks."""
import argparse
import ctypes as c
import json
import os
from pathlib import Path
import plistlib
from statistics import median
import subprocess
import tempfile
import time

from boot import binary, cases, launch


# Darwin <sys/resource.h>, rusage_info_v4. All counters following the UUID
# are uint64_t. Keep the kernel's lifetime peak even for very short spikes.
class Usage(c.Structure):
    _fields_ = [
        ('uuid', c.c_uint8 * 16),
        ('through_wired_size', c.c_uint64 * 6),
        ('resident_size', c.c_uint64),
        ('phys_footprint', c.c_uint64),
        ('through_logical_writes', c.c_uint64 * 20),
        ('lifetime_max_phys_footprint', c.c_uint64),
        ('remaining', c.c_uint64 * 6),
    ]


proc_pid_rusage = c.CDLL('/usr/lib/libproc.dylib', use_errno=True).proc_pid_rusage
proc_pid_rusage.argtypes = [c.c_int, c.c_int, c.POINTER(Usage)]
proc_pid_rusage.restype = c.c_int


def sample(pid):
    usage = Usage()
    if proc_pid_rusage(pid, 4, c.byref(usage)):
        raise OSError(c.get_errno(), 'proc_pid_rusage')
    return usage.phys_footprint, usage.resident_size, usage.lifetime_max_phys_footprint


def measure(pid):
    time.sleep(2)
    samples = []
    for i in range(5):
        if i:
            time.sleep(.25)
        samples.append(sample(pid))
    return median_row(samples)


def median_row(samples):
    footprint, rss, _ = map(median, zip(*samples))
    return footprint, rss, samples[-1][2]


def edit_benchmark(root):
    # Use the bundled CLI against a disposable draft. Sampling only the app
    # keeps the short-lived CLI processes out of the graphics measurements.
    draft = root/'Editing.md'
    original = Path('examples/Playground.md').read_text()
    draft.write_text(original)
    program = binary.parents[1]/'Resources'/'fullbleed'
    extra = {'FULLBLEED_TEST_ACCESS': '2', 'FULLBLEED_SOCKET': str(root/'edit.sock')}
    env = {**os.environ, **extra}

    def cli(*args):
        return json.loads(subprocess.check_output([program, *args], env=env, timeout=10))

    def edit(pid):
        fresh = measure(pid)
        doc = cli('read')
        assert doc['text'] == original
        samples = []
        expected = original
        for i in range(30):
            text = '\n\n## Editing\n\nMore text' if i == 0 else ' new'
            expected += text
            cli('append', '--revision', doc['revision'], '--text', text)
            samples.append(sample(pid))
            doc = cli('read')
            assert doc['text'] == expected
        assert draft.read_text() == original
        return fresh, median_row(samples), measure(pid)

    rows = [launch(root, [draft], extra, measure=edit) for _ in range(3)]
    for label, trials in zip(('Before edits', 'During 30 edits', 'After settling'), zip(*rows)):
        print(f'Median {label}: {report(map(median, zip(*trials)))}', flush=True)


def report(results):
    return ', '.join(f'{n / 1_000_000:.2f}' for n in results)


def benchmark(root, edits=False):
    info = plistlib.loads((binary.parents[1]/'Info.plist').read_bytes())
    print(f'{binary} {info["CFBundleShortVersionString"]} ({info["CFBundleVersion"]})')
    print('Physical footprint, RSS, peak footprint (decimal MB)')
    if edits:
        return edit_benchmark(root)
    large = root/'Long.md'
    large.write_text((Path('examples/Playground.md').read_text()+'\n')*12)
    docs = {**cases, '12× Playground (Split)': ([large], {})}
    results = {name: [] for name in docs}
    for trial in range(3):
        names = list(docs)
        for name in names[trial:]+names[:trial]:
            row = launch(root, *docs[name], measure=measure)
            results[name].append(row)
            print(f'{trial+1} {name}: {report(row)}', flush=True)
    for name, rows in results.items():
        print(f'Median {name}: {report(map(median, zip(*rows)))}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--edits', action='store_true', help='measure a burst of edits in Split')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        benchmark(Path(tmp).resolve(), args.edits)
