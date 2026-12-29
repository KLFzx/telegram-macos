"""times.py save|restore <folder>: keeps the times of the source files with the build that was made from them.

A fresh checkout gives every file a new time, and Swift and Cargo would build everything again. A file whose content in Git is the one of the
saved build gets its old time back. Every other file keeps the new time, so whatever uses it is built again.
"""
import json
import os
import subprocess
import sys
from pathlib import Path

action, root = sys.argv[1], Path(sys.argv[2] + "/")
tree, saved = root / "t", root / "times.json"


def files(repository, prefix=""):
    listing = subprocess.run(["git", "-C", str(repository), "ls-files", "-s", "-z"], check=True, capture_output=True).stdout
    for entry in filter(None, listing.split(b"\0")):
        about, name = entry.split(b"\t", 1)
        mode, blob, _ = about.decode().split()
        path = os.fsdecode(name)
        if mode == "160000":
            if (repository / path / ".git").exists():
                yield from files(repository / path, f"{prefix}{path}/")
        elif mode != "120000":
            yield prefix + path, f"{mode} {blob}"



def everything():
    yield from files(tree)


if action == "save":
    changed = subprocess.run(["git", "-C", str(tree), "diff", "--name-only", "--ignore-submodules=all"], check=True, capture_output=True, text=True).stdout.split("\n")
    times = {}
    for path, blob in everything():
        if path not in changed:
            try:
                times[path] = [blob, (tree / path).stat().st_mtime_ns]
            except OSError:
                pass
    saved.write_text(json.dumps(times), encoding="utf-8")
    print(f"Kept the times of {len(times)} files")
elif not saved.is_file():
    print("No earlier build")
else:
    times, same, new = json.loads(saved.read_text(encoding="utf-8")), 0, []
    for path, blob in everything():
        if times.get(path, [None])[0] == blob:
            time = times[path][1]
            os.utime(tree / path, ns=(time, time))
            same += 1
        else:
            new.append(path)
    print(f"{same} files are those of the saved build, {len(new)} are new or changed")
    print("\n".join(new[:40]))
