#!/usr/bin/env python3
"""Run the cleanup suite with an isolated, disposable second filesystem."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parent.parent
root = Path(tempfile.mkdtemp(prefix="studi0disk-volume-test-")).resolve()
mount = root / "mount"
mount.mkdir()
mounted = False
try:
    subprocess.run(["hdiutil", "create", "-quiet", "-size", "32m", "-fs", "HFS+", "-volname", "Studi0Disk Disposable Test", "-type", "SPARSE", str(root / "fixture")], check=True)
    subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(mount), str(root / "fixture.sparseimage")], check=True)
    mounted = True
    if mount.stat().st_dev == root.stat().st_dev:
        raise RuntimeError("Test image did not mount as a separate filesystem")
    env = os.environ.copy()
    env["STUDI0DISK_TEST_VOLUME"] = str(mount)
    subprocess.run(["swift", "test"], cwd=repo, env=env, check=True)
finally:
    if mounted or os.path.ismount(mount):
        result = subprocess.run(["hdiutil", "detach", "-quiet", str(mount)])
        mounted = result.returncode != 0
    if mounted:
        print(f"Test volume could not detach; retained its image and files at {root}", flush=True)
        raise RuntimeError("Disposable test volume cleanup did not complete")
    else:
        shutil.rmtree(root)
        print("Detached disposable test volume and removed task-owned image.", flush=True)
