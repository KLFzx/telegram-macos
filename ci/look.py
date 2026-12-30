"""look.py <folder> <Telegram.app> <pictures>: opens the built Mac app with the made-up account, which has no connection, and takes pictures.

The app runs with its own home folder and the profile "ci". Its Dev Inspector, a part of every Debug build, gives the tree of elements and the
picture of the window. The step fails when the app ends or doesn't answer, when the sample chat is missing, or when a picture is missing or blank.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image

root, app, out = Path(sys.argv[1]), Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve()
place = root.parent / "run"
PROFILE, SAMPLE_CHAT = "ci", "Alice"
ENVIRONMENT = {**{key: value for key, value in os.environ.items() if not key.startswith(("TG_", "LOOM_", "GITHUB_", "ACTIONS_"))},
               "CFFIXED_USER_HOME": str(place / "home"), "TG_ISOLATED_PROFILE": PROFILE, "TG_OFFLINE_SEED": str(place / "seed"),
               "TGDEV_INFO": str(place / f"home/Library/Application Support/Telegram Desktop Dev/inspector-{PROFILE}.json")}


def run(*command, check=True, timeout=120):
    done = subprocess.run([str(part) for part in command], stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=timeout, env=ENVIRONMENT)
    if check and done.returncode:
        sys.exit(f"{' '.join(map(str, command))[:300]}: exit {done.returncode}\n{(done.stdout + done.stderr)[-2000:]}")
    return done


def prepare():
    """What tools/farm/fwlib/build.py does before it starts an app that was built without signing."""
    for name in ("MetalEngine_MetalEngine", "CallVideoLayer_CallVideoLayer"):
        for resources in app.glob(f"Contents/Resources/**/{name}.bundle/Contents/Resources"):
            sources = sorted(resources.glob("*.metal"))
            if sources and not (resources / "default.metallib").exists():
                print("compiling the shaders of", name)
                run("xcrun", "-sdk", "macosx", "metal", "-std=metal3.2", "-mmacosx-version-min=12.0", "-o", resources / "default.metallib", *sources)
    for binary in [*app.glob("Contents/Frameworks/*"), *app.glob("Contents/MacOS/*.dylib")]:
        run("codesign", "--force", "-s", "-", binary)
    for helper in app.glob("Contents/XPCServices/*.xpc"):
        rights = root / "Telegram-Mac" / helper.stem / f"{helper.stem}.entitlements"
        run("codesign", "--force", "-s", "-", *(["--entitlements", rights] if rights.exists() else []), helper)
    for extension in app.glob("Contents/PlugIns/*.appex"):
        run("codesign", "--force", "-s", "-", extension)
    run("codesign", "--force", "-s", "-", app)


def tgdev(*arguments, check=False):
    return run(sys.executable, "-B", root / "tools/tgdev/tgdev", *arguments, check=check, timeout=90)


def texts(node, found):
    if isinstance(node, dict):
        if isinstance(node.get("text"), str) and node["text"].strip() and not node.get("offscreen"):
            found.append(node["text"].strip())
        for value in node.values():
            texts(value, found)
    elif isinstance(node, list):
        for value in node:
            texts(value, found)
    return found


def picture_problem(file):
    if not file.is_file():
        return "there is no picture"
    try:
        with Image.open(file) as opened:
            picture = opened.convert("RGBA")
    except (OSError, SyntaxError) as error:
        return f"the picture can't be read: {error}"
    if picture.width < 600 or picture.height < 400:
        return f"the picture has only {picture.width} x {picture.height}"
    colours = picture.getcolors(picture.width * picture.height)
    share = max(count for count, _ in colours) / (picture.width * picture.height)
    if len(colours) < 50 or share > 0.995:
        return f"the picture is blank: {len(colours)} colours, one of them covers {share:.1%}"
    return None


def look(name, wanted):
    """Waits until the window shows the wanted text and stops changing, then keeps its tree and its picture."""
    limit, before, shown, problems = time.time() + 90, None, [], []
    while time.time() < limit:
        answer = tgdev("--json", "tree")
        if answer.returncode == 0:
            tree = json.loads(answer.stdout)
            shown = list(dict.fromkeys(texts(tree.get("loom", []), [])))
            (out / f"{name}.json").write_text(json.dumps(tree, indent=1, ensure_ascii=False), encoding="utf-8")
            if shown and shown == before and (not wanted or any(wanted in text for text in shown)):
                break
            before = shown
        time.sleep(2)
    else:
        problems.append(f"{wanted or 'text'} is not in the window after 90 s: {answer.stderr.strip()[-300:]}")
    time.sleep(3)
    listed = tgdev("--json", "windows")
    windows = json.loads(listed.stdout).get("windows", []) if listed.returncode == 0 else []
    if windows:
        window = max(windows, key=lambda one: one["frame"][2] * one["frame"][3])
        shot = tgdev("shot", "--window", str(window["id"]), "-o", str(out / f"{name}.png"))
        if shot.returncode:
            problems.append(shot.stderr.strip()[-300:])
    else:
        problems.append("the app has no window")
    problems += filter(None, [picture_problem(out / f"{name}.png")])
    print(f"{name} shows:", " | ".join(shown)[:1500], flush=True)
    return f"{name}: {'; '.join(problems) or 'good'}", not problems


def main():
    out.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(place, ignore_errors=True)
    for folder in ("seed", "home/Library/Preferences", "home/Library/Application Support", "home/Library/Caches"):
        (place / folder).mkdir(parents=True)
    prepare()
    began, results = time.time(), []
    with open(out / "app.log", "w", encoding="utf-8") as log:
        process = subprocess.Popen([str(app / "Contents/MacOS/Telegram"), "-DevInspectorEnabled", "YES", "-DevInspectorAllowInput", "YES", "-ApplePersistenceIgnoreState", "YES"],
                                   env=ENVIRONMENT, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, cwd=place, start_new_session=True)
        while process.poll() is None and time.time() - began < 180 and tgdev("ping").returncode:
            time.sleep(1)
        if process.poll() is None and tgdev("ping").returncode == 0:
            results.append((f"started in {time.time() - began:.0f} s", True))
            results.append(look("main", SAMPLE_CHAT))
            # The whole display too, taken by the system and not by the app. It may be refused, so it decides nothing.
            subprocess.run(["screencapture", "-x", str(out / "display.png")], timeout=60)
            for number, route in enumerate(json.loads(os.environ["PLAN"])["open"], 1):
                name = f"{number}-" + re.sub(r"\W+", "-", route).strip("-")
                opened = tgdev("open", route)
                results.append(look(name, "") if opened.returncode == 0 else (f"{name}: {opened.stderr.strip()[-300:]}", False))
        elif process.poll() is None:
            results.append(("the app doesn't answer after 180 s", False))
            subprocess.run(["sample", str(process.pid), "3", "-file", str(out / "hang.txt")], capture_output=True)
            subprocess.run(["screencapture", "-x", str(out / "display.png")], timeout=60)
        if process.poll() is not None:
            results.append((f"the app ended by itself with {process.returncode}", False))
        else:
            process.terminate()
            try:
                process.wait(20)
            except subprocess.TimeoutExpired:
                process.kill()
    time.sleep(5)
    for folder in (Path.home(), place / "home"):
        for report in (folder / "Library/Logs/DiagnosticReports").glob("*.ips"):
            if report.stat().st_mtime > began:
                shutil.copy2(report, out)
                print(f"::warning title=Crash report::{report.name}")
    lines = [line for line, _ in results]
    (out / "summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))
    if not all(good for _, good in results):
        print((out / "app.log").read_text(encoding="utf-8", errors="replace")[-4000:])
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write("\n".join(f"- {line}" for line in lines) + "\n")
    sys.exit(not all(good for _, good in results))


main()
