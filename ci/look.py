"""look.py <folder> <pictures>: starts the app in <folder>/app with the made-up account and an empty folder of samples, once for each screen.

Each start leaves a picture, the tree of what the window shows and the messages of the program. The step fails when a start ends with an
error or hangs, when the picture or the tree is missing, when the picture has nearly one colour, or when no text is visible.
"""
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from PIL import Image

WINDOWS = os.name == "nt"
SIZE = (1000, 800)
# The window draws one frame per wait, and an animation starts with the frame that sees the change. With three waits the parts
# that fade in one after another are still missing in the picture.
SETTLE = ["--wait", "1"] * 10
SETTLE_SHORT = ["--wait", "0.25"] * 16
SAMPLE_CHAT = "Alice"


def texts(node, found):
    if isinstance(node, dict):
        if node.get("visible", True) and isinstance(node.get("text"), str) and node["text"].strip():
            found.append(node["text"].strip())
        for value in node.values():
            texts(value, found)
    elif isinstance(node, list):
        for value in node:
            texts(value, found)
    return found


def picture_problem(file, minimum=SIZE):
    if not file.is_file():
        return "there is no picture"
    try:
        with Image.open(file) as opened:
            picture = opened.convert("RGB")
    except (OSError, SyntaxError) as error:
        return f"the picture can't be read: {error}"
    if picture.width < minimum[0] or picture.height < minimum[1]:
        return f"the picture has only {picture.width} x {picture.height}"
    colours = picture.getcolors(picture.width * picture.height)
    share = max(count for count, _ in colours) / (picture.width * picture.height)
    if len(colours) < 50 or share > 0.995:
        return f"the picture is blank: {len(colours)} colours, one of them covers {share:.1%}"
    return None


def look(program, out, screen, steps):
    screen, _, peer = screen.partition("@")
    name = screen or "main"
    home = Path(tempfile.mkdtemp(prefix="look-"))
    (home / "sample").mkdir()
    file = out / name
    command = [program, "--root", home / "root", "--sample", home / "sample", *(["--open", screen] if screen else []), *(["--peer", peer] if peer else []), "--day", "--size", "x".join(map(str, SIZE)),
               *SETTLE, *steps, *(SETTLE if steps else []), "--shot", f"{file}.png", "--tree", f"{file}.json"]
    environment = dict(os.environ)
    if not WINDOWS:
        environment |= {key: str(home / folder) for key, folder in (("HOME", ""), ("XDG_CONFIG_HOME", "config"), ("XDG_DATA_HOME", "data"), ("XDG_CACHE_HOME", "cache"))}
        environment["LD_LIBRARY_PATH"] = str(program.parent)
    started = time.monotonic()
    try:
        done = subprocess.run([str(part) for part in command], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300, env=environment, cwd=home)
        status, messages = done.returncode, done.stdout
    except subprocess.TimeoutExpired as late:
        status, messages = "none, it hung for 300 s", late.stdout or b""
    messages = messages.decode("utf-8", "replace")
    file.with_name(name + ".log").write_text(messages, encoding="utf-8")
    problems = [] if status == 0 else [f"exit status {status}"]
    problems += filter(None, [picture_problem(file.with_name(name + ".png"))])
    shown = []
    try:
        shown = list(dict.fromkeys(texts(json.loads(file.with_name(name + ".json").read_text(encoding="utf-8")), [])))
        if not shown:
            problems.append("no text is visible")
        elif not screen and not steps and not any(SAMPLE_CHAT in text for text in shown):
            problems.append(f"the chat with {SAMPLE_CHAT} is missing")
    except (OSError, ValueError) as error:
        problems.append(f"no tree: {error}")
    line = f"{name}: {'; '.join(problems) or 'good'} ({time.monotonic() - started:.0f} s)"
    print(line, "\n    shows:", " | ".join(shown)[:1500], flush=True)
    if messages.strip():
        print("\n".join("    " + text for text in messages.splitlines()[-(40 if problems else 8):]), flush=True)
    shutil.rmtree(home, ignore_errors=True)
    return line, not problems


def main():
    root, out = Path(sys.argv[1] + "/"), Path(sys.argv[2]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    plan = json.loads(os.environ["PLAN"])
    program = root / "app" / ("Telegram.exe" if WINDOWS else "Telegram")
    results = [look(program, out, screen, shlex.split(plan["steps"])) for screen in (plan["open"] or [""])]
    lines = [f"telegram-macos {plan['repo']} {plan['sha']}"] + [f"{name} {plan[name + '_repo']} {plan[name + '_sha']}" for name in ("loom", "gpui") if plan[name + "_sha"]]
    (out / "summary.txt").write_text("\n".join(lines + [line for line, _ in results]) + "\n", encoding="utf-8")
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write("\n".join(f"- {line}" for line in lines + [line for line, _ in results]) + "\n")
    sys.exit(not all(good for _, good in results))


if __name__ == "__main__":
    main()
