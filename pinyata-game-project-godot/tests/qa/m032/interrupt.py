"""Interrupt only a child QA launch after its journal has flushed."""
import os
from pathlib import Path
import subprocess
import sys
import time

root = Path("docs/qa/m032").resolve()
appdata = root / "interrupted-runtime"
env = dict(os.environ, APPDATA=str(appdata), LOCALAPPDATA=str(appdata))
runs = appdata / "Godot/app_userdata/PinyataGame/playtests/v1/scripted"
before = set(runs.glob("*.partial"))
godot = sys.argv[1]
with (root / "interrupted.log").open("w") as log:
    child = subprocess.Popen([godot, "--headless", "--path", "."],
                             env=env, stdout=log, stderr=subprocess.STDOUT)
    try:
        for _ in range(90):
            if child.poll() is not None:
                raise RuntimeError("QA child exited before interruption")
            partial = next(iter(set(runs.glob("*.partial")) - before), None)
            if partial and len(partial.read_bytes().splitlines()) >= 3:
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("no flushed journal")
    finally:
        child.terminate()
        child.wait(timeout=10)
    print("Interrupted child", child.pid, "left", partial.name, file=log, flush=True)
    assert not partial.with_suffix(".jsonl").exists()
    subprocess.run([godot, "--headless", "--path", ".", "--script",
                    "res://scripts/diagnostics/history.gd", "--", "--source=scripted"],
                   env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
assert "matched=0 incomplete=1 rejected=0" in (root/"interrupted.log").read_text()
