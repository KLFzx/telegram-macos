"""pictures.py <out>: opens both pages in LoomDesktop with the old and the new document, prints the labels and saves pictures, also of tooltips."""
import itertools
import json
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image

out = Path(sys.argv[1])
root = Path.cwd()
program = root / "packages/Loom/Devkit/desktop/dist/LoomDesktop" / ("LoomDesktop.exe" if os.name == "nt" else "LoomDesktop")
pages = root / "packages/SettingsUI/Sources/SettingsUI/Loom"
buttons = ["navigatorToggle", "run", "stop", "new", "assistantToggle", "debugToggle", "nav:library", "restartPreview"]
bad = []


ways = [(scale, extra) for extra, scale in itertools.product(({}, {"LOOM_HOST_EFFECTS": "0"}, {"LOOM_GLASS": "flat"}, {"LOOM_HOST_EFFECTS": "0", "LOOM_GLASS": "flat"}), ("2", "1"))]
way = None


def is_drawn(file):
    with Image.open(file) as picture:
        return any(low != high for low, high in picture.convert("RGB").getextrema())


def run(page, name, scenario, size, *steps):
    """The renderer of the runner draws some ways black, so the first one that shows something is used for all pictures."""
    global way
    for scale, extra in ([way] if way else ways):
        rows = start(page, name, scenario, size, scale, extra, *steps)
        if rows and is_drawn(out / f"{name}.png"):
            if not way:
                print("Drawn with scale", scale, extra, flush=True)
            way = scale, extra
            return rows
        print(f"{name}: black with scale {scale} {extra}", flush=True)
    bad.append(name)
    return rows


def start(page, name, scenario, size, scale, extra, *steps):
    command = [program, pages / f"{page}.loom", "--mock", pages / f"{page}.mock.json", "--prelude", root / "packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom",
               "--strings", root / "Telegram-Mac/en.lproj/Localizable.strings", "--theme", root / "tools/loom/theme/themes.json", *(["--scenario", scenario] if scenario else []),
               "--size", size, "--scale", scale, "--wait", "1", *steps, "--shot", out / f"{name}.png", "--tree", out / f"{name}.json"]
    done = subprocess.run([str(part) for part in command], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=300, env=os.environ | extra)
    if done.returncode:
        bad.append(name)
        print(f"{name}: exit {done.returncode}\n{done.stdout[-1500:]}", flush=True)
        return []
    return json.loads((out / f"{name}.json").read_text(encoding="utf-8"))


def middle(frame):
    x, y, width, height = frame if isinstance(frame, list) else [frame[key] for key in ("x", "y", "width", "height")]
    return f"{x + width / 2:.0f},{y + height / 2:.0f}"


for version in ("before", "after"):
    for page in ("hiddenchats.about", "developer.workspace"):
        source = subprocess.check_output(["git", "show", f"HEAD{'~1' if version == 'before' else ''}:packages/SettingsUI/Sources/SettingsUI/Loom/{page}.loom"])
        (pages / f"{page}.loom").write_bytes(source)
    run("hiddenchats.about", f"{version}-hiddenchats.about", None, "340x1130")
    for scenario, size in ((None, "1280x760"), ("welcome", "1280x760"), ("welcome", "900x700"), (None, "900x700"), ("skin", "1280x760")):
        name = f"{version}-workspace-{scenario or 'default'}-{size.split('x')[0]}"
        rows = run("developer.workspace", name, scenario, size)
        if rows and name.endswith("before-workspace-default-1280"):
            print("A row of the tree:", json.dumps(next((row for row in rows if row.get("id") == "run"), rows[0]), ensure_ascii=False)[:1500])
        for row in rows:
            if row.get("id") in buttons + ["assistantHint"]:
                print(f"{name} | {row['id']} | label: {row.get('label')} | text: {row.get('text')} | frame: {row.get('frame')}", flush=True)
        if name.endswith("workspace-default-1280"):
            for row in rows:
                if row.get("id") in buttons and row.get("frame"):
                    run("developer.workspace", f"{version}-tip-{row['id'].replace(':', '-')}", scenario, size, "--hover", middle(row["frame"]), "--wait", "1", "--wait", "1", "--wait", "1")
subprocess.run(["git", "checkout", "-q", "HEAD", "--", str(pages)], check=True)
sys.exit(f"Failed: {bad}" if bad else 0)
