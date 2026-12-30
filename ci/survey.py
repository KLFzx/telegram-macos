"""Uses the finished app in <root>/app and the sources of the same commit in <source>.

survey.py report <root> <source> <out>                       runs Telegram's own packages/TelegramHost/pages.py over every page
survey.py pictures <root> <source> <report> <out> <n> <of>   takes a picture by day of each page that the report calls opened, part n of all

A picture is taken with --open. Pages that need more than a chat from their caller are opened the way pages.py does it, with --pages, which
closes a page after a moment: such a picture counts only if the page had been open for a while and was not closed when the program ended.
A crashed page is a finding and not an error of the report. A page without a picture fails its part, after all the others were taken.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

from look import SETTLE_SHORT, WINDOWS, picture_problem

SIZE = (900, 640)
LIMIT = 120
ALWAYS = {"peerId", "fromPeerId", "recipient"}
ROW = re.compile(r"^\| `([^`]+)`(?: \((day|night)\))? \| (.*?)(?<!\\) \|")


def program(root):
    return Path(root + "/") / "app" / ("Telegram.exe" if WINDOWS else "Telegram")


def environment(home, app):
    result = dict(os.environ) | {"SWIFT_BACKTRACE": "enable=no"}
    if not WINDOWS:
        result |= {key: str(home) for key in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME")} | {"LD_LIBRARY_PATH": str(app.parent)}
    return result


def rows(text):
    found = {}
    for line in text.split("| Page | Opened |", 1)[1].splitlines():
        match = ROW.match(line)
        if match:
            found[match[1], match[2] or "both"] = match[3]
    return found


def say(text):
    print(text, flush=True)
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(text + "\n\n")


def report(root, source, out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    app, file = program(root).resolve(), (out / "pages.md").resolve()
    started = time.monotonic()
    with open(out / "pages.log", "wb") as log:
        done = subprocess.run([sys.executable, "-B", f"{source}/packages/TelegramHost/pages.py", "--program", str(app), "--output", str(file)],
                              stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ) | ({} if WINDOWS else {"LD_LIBRARY_PATH": str(app.parent)}))
    messages = (out / "pages.log").read_text(encoding="utf-8", errors="replace")
    print(messages[-6000:], flush=True)
    if done.returncode or not file.is_file():
        sys.exit(f"pages.py ended with {done.returncode}, its report {'exists' if file.is_file() else 'is missing'}")
    found = rows(file.read_text(encoding="utf-8"))
    if not any(state == "yes" for state in found.values()):
        sys.exit("The report has no page that opened")
    say(f"Survey after {time.monotonic() - started:.0f} s: {len({name for name, _ in found})} pages, rows: "
        + ", ".join(f"{count} {state}" for state, count in Counter(state.split(":")[0] for state in found.values()).most_common()))


def run(command, home, extra):
    """The exit status, the messages and the seconds since the last page opened, or None if it was closed again."""
    app = Path(command[0])
    process = subprocess.Popen([str(part) for part in command], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                               env=environment(home, app) | extra, cwd=home, encoding="utf-8", errors="replace")
    timer = threading.Timer(LIMIT, process.kill)
    timer.start()
    opened, messages = None, []
    for line in process.stderr:
        if line.startswith("page-opens "):
            opened = time.monotonic()
        elif line.startswith(("page-closed ", "page-refused ")):
            opened = None
        messages.append(line)
    status = process.wait()
    ended = time.monotonic()
    late = not timer.is_alive()
    timer.cancel()
    return "hung" if late else status, messages, ended - opened if opened else None


def picture(app, request, slots, out):
    name, started = request["id"], time.monotonic()
    extra = {"TG_OFFLINE_SEED_MESSAGES": "1"} if name == "poll.results" else {}
    needs = {key for key in request["state"] if key not in ALWAYS or key in slots and key != "peerId"} | ({"peer"} if "peer" in request else set())
    tries = []
    for way in ([] if needs else ["open", "open"]) + ["pages"] * 6:
        if tries and tries[-1][0] == "open" and way == "open" and "can't be opened" in tries[-1][1]:
            continue
        with tempfile.TemporaryDirectory(prefix="survey-", ignore_cleanup_errors=True) as folder:
            home = Path(folder)
            (home / "sample").mkdir()
            shot = home / "shot.png"
            command = [app, "--root", home / "root", "--sample", home / "sample", "--day"]
            if way == "open":
                command += ["--open", name, "--peer", request["state"]["peerId"], *SETTLE_SHORT]
            else:
                # The same page again and again, so that the program goes on until the picture is taken.
                (home / "pages").write_text((json.dumps(request) + "\n") * 60, encoding="utf-8", newline="\n")
                turn = sum(before == "pages" for before, _ in tries)
                command += ["--pages", home / "pages"] + ["--wait", "0.05"] * (60 + 7 * turn)
            status, messages, age = run([*command, "--shot", shot], home, extra)
            problem = None if status == 0 else f"exit status {status}"
            if not problem and way == "pages" and (age is None or age < 0.5):
                problem = "the page was not open long enough"
            problem = problem or picture_problem(shot, SIZE)
            if not problem:
                with Image.open(shot) as opened:
                    opened.convert("RGB").save(out / f"{name}.jpg", quality=78, optimize=True)
                before = "; ".join(f"{kind}: {text}" for kind, text in tries)
                return name, way, "good", before, f"{time.monotonic() - started:.0f}"
            last = [line.strip() for line in messages if line.strip() and not line.startswith("page-")][-12:]
            if any("can't be opened" in line for line in last):
                problem += ", can't be opened"
            tries.append((way, problem))
            with open(out / f"{name}.log", "a", encoding="utf-8") as log:
                log.write(f"== {way}: {problem}\n" + "\n".join(last) + "\n")
    return name, "-", "none", "; ".join(f"{kind}: {text}" for kind, text in tries), f"{time.monotonic() - started:.0f}"


def pictures(root, source, table, out, part, parts):
    sys.path.insert(0, f"{source}/packages/TelegramHost")
    import pages
    app, out = program(root).resolve(), Path(out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    headers, _ = pages.registry(app.parent)
    files = pages.documents()
    opened = sorted({name for (name, theme), state in rows(Path(table).read_text(encoding="utf-8")).items() if theme in ("both", "day") and state == "yes"})
    mine = opened[int(part) - 1::int(parts)]
    print(f"{len(opened)} pages opened by day, {len(mine)} of them here", flush=True)
    wanted = []
    for name in mine:
        text = files[name].read_text(encoding="utf-8") if name in files else ""
        slots = set(re.findall(r"^\s*state\s+(\w+)", text, re.M)) | set(headers[name].get("requires") or [])
        wanted.append((pages.request(headers[name], text), slots))
    with ThreadPoolExecutor(3) as pool:
        results = list(pool.map(lambda one: picture(app, one[0], one[1], out), wanted))
    (out / f"index-{part}.tsv").write_text("Page\tOpened with\tPicture\tTries before\tSeconds\n" + "".join("\t".join(result) + "\n" for result in results), encoding="utf-8", newline="\n")
    without = [result for result in results if result[2] != "good"]
    say(f"Part {part}: {len(results) - len(without)} pictures, {Counter(result[1] for result in results if result[2] == 'good')}, {len(without)} pages without one")
    for result in without:
        print(result[0], result[3], flush=True)
    sys.exit(bool(without) or not results)


{"report": report, "pictures": pictures}[sys.argv[1]](*sys.argv[2:])
