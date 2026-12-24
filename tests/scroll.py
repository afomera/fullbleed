"""Benchmark only an offscreen, isolated FullBleed test process."""
import os
import subprocess
import tempfile
from pathlib import Path
import time
from smoke import test_app

with tempfile.TemporaryDirectory(dir=".build") as tmp:
    root=Path(tmp).resolve()
    app=test_app(root)/"Contents/MacOS/FullBleed"
    fixture=root/"Scroll.md"
    for repeats in (1,12):
        fixture.write_text((Path("examples/Playground.md").read_text()+"\n")*repeats)
        log=root/"result"
        with log.open("w") as output:
            proc=subprocess.Popen([app,fixture], stderr=output,env={**os.environ,
                "FULLBLEED_TEST":"1","FULLBLEED_SMOKE":"1","FULLBLEED_SCROLL":"1",
                "FULLBLEED_SOCKET":str(root/"temp.sock")})
            try:
                start=time.monotonic()
                while proc.poll() is None and time.monotonic()-start<45:
                    text=log.read_text()
                    if "TEST " in text:break
                    time.sleep(.1)
                print(log.read_text()[-800:],flush=True)
                assert "TEST PASS" in log.read_text()
            finally:
                if proc.poll() is None:proc.terminate()
                proc.wait()
