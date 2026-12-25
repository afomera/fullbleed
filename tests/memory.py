"""Measure fresh offscreen macOS processes, without UI test callbacks."""
import ctypes as c
from pathlib import Path
import plistlib
from statistics import median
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


def measure(pid):
    time.sleep(2)
    samples = []
    usage = Usage()
    for i in range(5):
        if i:
            time.sleep(.25)
        if proc_pid_rusage(pid, 4, c.byref(usage)):
            raise OSError(c.get_errno(), 'proc_pid_rusage')
        samples.append((usage.phys_footprint, usage.resident_size))
    footprint, rss = map(median, zip(*samples))
    return footprint, rss, usage.lifetime_max_phys_footprint


def report(results):
    return ', '.join(f'{n / 1_000_000:.2f}' for n in results)


def benchmark(root):
    info = plistlib.loads((binary.parents[1]/'Info.plist').read_bytes())
    print(f'{binary} {info["CFBundleShortVersionString"]} ({info["CFBundleVersion"]})')
    print('Physical footprint, RSS, peak footprint (decimal MB)')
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
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        benchmark(Path(tmp).resolve())
