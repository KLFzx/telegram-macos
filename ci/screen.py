"""screen.py <app folder> <pictures>: the app in a private X server with a window manager. The check-only commit opens an article after 8 s.
The font menu is opened with the button at the top right and with a right click on the tab; then Georgia is chosen."""
import os, shutil, subprocess, sys, tempfile, time
from pathlib import Path
app, out = Path(sys.argv[1]), Path(sys.argv[2]).resolve(); out.mkdir(parents=True, exist_ok=True)
home = Path(tempfile.mkdtemp()); (home / "sample").mkdir()
env = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"} | {"DISPLAY": ":77", "LD_LIBRARY_PATH": str(app), "TG_CHECK_INSTANT_VIEW": "1", "HOME": str(home), "XDG_CONFIG_HOME": str(home / "c"), "XDG_DATA_HOME": str(home / "d"), "XDG_CACHE_HOME": str(home / "k"), "LANG": "C.UTF-8"}
x = subprocess.Popen(["Xvfb", ":77", "-screen", "0", "1500x1000x24", "+extension", "RANDR"]); time.sleep(2)
wm = subprocess.Popen(["openbox"], env=env); time.sleep(1)
log = open(out / "app.log", "wb")
program = subprocess.Popen(["dbus-run-session", "--", str(app / "Telegram"), "--root", str(home / "root"), "--sample", str(home / "sample"), "--day", "--size", "900x700"], env=env, stdout=log, stderr=subprocess.STDOUT, cwd=home)
def do(*command): return subprocess.run([str(c) for c in command], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True).stdout.strip()
def shot(name): print(name, do("import", "-window", "root", out / f"{name}.png"), flush=True)
def windows():
    found = []
    for line in do("wmctrl", "-lG").splitlines():
        part = line.split(None, 7)
        if len(part) >= 7 and part[0].startswith("0x"): found.append((part[0], *map(int, part[2:6]), part[-1]))
    return found
browser = None
for second in range(90):
    time.sleep(1)
    if program.poll() is not None: break
    browser = next((w for w in windows() if w[3] < 700), None)
    if browser: break
time.sleep(5); print("exit", program.poll(), "windows", windows(), flush=True); shot("0-opened")
if not browser: sys.exit("The article has no window")
number, left, top, width, height, _ = browser
info = do("xwininfo", "-id", number); print(info)
place = {k.strip(): v.strip() for k, _, v in (line.partition(":") for line in info.splitlines())}
left, top, width = int(place["Absolute upper-left X"]), int(place["Absolute upper-left Y"]), int(place["Width"])
def click(px, py, button=1): do("xdotool", "mousemove", left + px, top + py); time.sleep(.5); do("xdotool", "click", button); time.sleep(2.5)
click(width - 28, 25); shot("1-more-button"); print(windows())
do("xdotool", "key", "Escape"); time.sleep(1.5); shot("2-closed")
click(width // 2, 25, 3); shot("3-tab-menu"); print(windows())
do("xdotool", "key", "Down"); time.sleep(.4); do("xdotool", "key", "Down"); time.sleep(.4); do("xdotool", "key", "Return"); time.sleep(3); shot("4-second-chosen")
click(width // 2, 25, 3); shot("5-tab-menu-again")
print("exit", program.poll()); program.terminate(); time.sleep(2); program.kill(); wm.kill(); x.kill()
