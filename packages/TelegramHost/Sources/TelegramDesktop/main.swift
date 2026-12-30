import CLoomHost
import Foundation
import LoomDesktop
import PlatformServices
import TelegramStart
#if os(macOS)
import PlatformMac
#elseif os(Linux)
import LinuxPortal
import LinuxServices
#elseif os(Windows)
import PlatformWindows
import WindowsServices
#endif

#if os(Windows)
WindowsOutput.prepare()
WindowsLongPaths.allow()
#elseif os(Linux)
PlatformAllocator.shareFewPools()
#endif

func report(_ message: String) { try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8)) }

// Only for a check in CI, never part of a contribution: before the usual picture, the same program runs in a desktop with an article open.
if let mark = CommandLine.arguments.firstIndex(of: "--shot"), ProcessInfo.processInfo.environment["TG_CHECK_INSTANT_VIEW"] == nil {
    let script = #"""
    import os, subprocess, sys, tempfile, time
    from pathlib import Path
    program, out = sys.argv[1], Path(sys.argv[2])
    windows = os.name == "nt"
    home = Path(tempfile.mkdtemp()); (home / "sample").mkdir()
    command = [program, "--root", str(home / "root"), "--sample", str(home / "sample"), "--day", "--size", "900x640"]
    env = dict(os.environ) | {"TG_CHECK_INSTANT_VIEW": "1"}
    others = []
    if windows:
        import ctypes
        from ctypes import wintypes
        from PIL import ImageGrab
        user = ctypes.windll.user32; user.SetProcessDPIAware()
        def grab(): return ImageGrab.grab().convert("RGB")
        def found():
            list_ = []
            @ctypes.WINFUNCTYPE(ctypes.c_bool, wintypes.HWND, wintypes.LPARAM)
            def each(handle, _):
                owner = wintypes.DWORD(); user.GetWindowThreadProcessId(handle, ctypes.byref(owner))
                if owner.value == app.pid and user.IsWindowVisible(handle):
                    r, p = wintypes.RECT(), wintypes.POINT(0, 0); user.GetClientRect(handle, ctypes.byref(r)); user.ClientToScreen(handle, ctypes.byref(p))
                    if r.bottom > 400: list_.append((p.x, p.y, r.right, r.bottom))
                return True
            user.EnumWindows(each, 0); return list_
        def click(x, y, right=False):
            user.SetCursorPos(x, y); time.sleep(.4); down, up = (8, 16) if right else (2, 4)
            user.mouse_event(down, 0, 0, 0, 0); time.sleep(.05); user.mouse_event(up, 0, 0, 0, 0)
        def key(name):
            code = {"Down": 0x28, "Return": 0x0D, "Escape": 0x1B}[name]; user.keybd_event(code, 0, 0, 0); user.keybd_event(code, 0, 2, 0)
    else:
        clean = {k: v for k, v in os.environ.items() if k not in ("LD_LIBRARY_PATH", "WAYLAND_DISPLAY")}
        subprocess.run("sudo apt-get install -y -q --no-install-recommends xvfb openbox xdotool x11-utils imagemagick python3-pil dbus-x11 dbus > /dev/null", shell=True, env=clean, check=True)
        from PIL import Image
        env["LD_LIBRARY_PATH"] = str(Path(program).parent); env["DISPLAY"] = clean["DISPLAY"] = ":77"
        others = [subprocess.Popen(["Xvfb", ":77", "-screen", "0", "1300x900x24"], env=clean)]; time.sleep(2)
        others.append(subprocess.Popen(["openbox"], env=clean)); time.sleep(1)
        command = ["dbus-run-session", "--"] + command
        def do(*c): return subprocess.run([str(x) for x in c], env=clean, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True).stdout.strip()
        def grab():
            do("import", "-window", "root", home / "s.png"); return Image.open(home / "s.png").convert("RGB")
        def found():
            list_ = []
            for number in do("xdotool", "search", "--onlyvisible", "--name", ".").split():
                v = dict(l.split("=", 1) for l in do("xdotool", "getwindowgeometry", "--shell", number).splitlines() if "=" in l)
                if "WIDTH" in v and int(v["HEIGHT"]) > 400 and int(v["WIDTH"]) < 1300: list_.append(tuple(int(v[k]) for k in ("X", "Y", "WIDTH", "HEIGHT")))
            return list_
        def click(x, y, right=False): do("xdotool", "mousemove", x, y); time.sleep(.4); do("xdotool", "click", 3 if right else 1)
        def key(name): do("xdotool", "key", name)
    app = subprocess.Popen(command, env=env, stdout=open(out / "desk-app.txt", "wb"), stderr=subprocess.STDOUT, cwd=home)
    def shot(name): grab().save(out / f"desk-{name}.png"); print("desk", name, found(), app.poll(), flush=True)
    def changed(a, b):
        from PIL import ImageChops
        box = ImageChops.difference(a.crop(area), b.crop(area)).convert("L").point(lambda v: 255 if v > 24 else 0); return sum(box.histogram()[128:]) > 1200
    try:
        article = None
        for _ in range(70):
            time.sleep(1); article = next((w for w in found() if w[2] < 700), None)
            if article or app.poll() is not None: break
        time.sleep(5); shot("0-opened")
        if article:
            x, y, w, h = article; area = (x, y + 40, x + w, y + 220)
            for name, px, right in (("1-more", w - 28, False), ("2-tab", 115, True)):
                for py in (57, 25):
                    before = grab(); click(x + px, y + py, right); time.sleep(2)
                    if changed(before, grab()): break
                print("desk clicked", px, py); shot(name)
                if name == "1-more": key("Escape"); time.sleep(1.5)
            for one in ("Down", "Down", "Return"): key(one); time.sleep(.5)
            time.sleep(2); shot("3-second-chosen"); click(x + 115, y + py, True); time.sleep(2); shot("4-tab-again")
    finally:
        app.kill()
        for one in reversed(others): one.kill()
    """#
    let folder = URL(fileURLWithPath: CommandLine.arguments[mark + 1]).deletingLastPathComponent(), file = FileManager.default.temporaryDirectory.appendingPathComponent("desk.py")
    try! script.write(to: file, atomically: true, encoding: .utf8)
    let check = Process()
    #if os(Windows)
    check.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\cmd.exe")
    check.arguments = ["/c", "python", file.path, CommandLine.arguments[0], folder.path]
    #else
    check.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    check.arguments = ["-u", "LD_LIBRARY_PATH", "/usr/bin/python3", file.path, CommandLine.arguments[0], folder.path]
    #endif
    try! check.run()
    check.waitUntilExit()
    report("The check in a desktop ended with \(check.terminationStatus)")
}

let given = Array(CommandLine.arguments.dropFirst())
if TelegramStart.installsUpdate(given, warn: report) { exit(0) }

var temporary: URL?
do { temporary = try PlatformFiles.usePrivateTemporaryDirectory() } catch { report("The temporary files stay in the shared folder: \(error)") }

var arguments = given
let shareArguments = TelegramStart.takeShare(from: &arguments)
let markedLinks = TelegramStart.takeMarkedLinks(from: &arguments)
let options = arguments

func take(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
    defer { arguments.removeSubrange(index ... index + 1) }
    return arguments[index + 1]
}

func takeFlag(_ name: String) -> Bool {
    defer { arguments.removeAll { $0 == name } }
    return arguments.contains(name)
}

let folder = take("--root").map { URL(fileURLWithPath: $0) } ?? TelegramStart.home
let screen = take("--open"), sample = take("--sample"), pages = take("--pages")
let peer = take("--peer").flatMap(Int.init), story = take("--story").flatMap(Int64.init)
let mapTiles = take("--map-tiles")
let production = takeFlag("--production") || TelegramStart.hasOwnFolder && sample == nil
let removesData = takeFlag("--remove-data")
let isDark = takeFlag("--night") ? true : takeFlag("--day") ? false : nil
let links = markedLinks + TelegramStart.takeLinks(from: &arguments)
let restart = TelegramStart.restartArguments(options, links: links)
var windowButtons: CGPoint?

func end(_ status: Int32) -> Never {
    temporary.map(PlatformFiles.removeDirectory)
    TelegramStart.disarmCrashReports()
    exit(status)
}

do {
    let files = try shareArguments.map { try TelegramStart.sharedFiles($0) }
    files?.problems.forEach { report("Not shared: \($0)") }
    let sharedFiles = files?.paths ?? []
    #if os(macOS)
    Platform.install(MacPlatform(input: WindowInput.start(), portableWindows: true))
    windowButtons = CGPoint(x: 19, y: 19)
    #elseif os(Linux)
    LinuxServices.install(options: StartServices.options())
    StartSound.install()
    #elseif os(Windows)
    WindowsServices.install(options: WindowsServices.Options(input: WindowInput.start(), films: StartFilms.make()))
    #else
    Platform.install(Platform.headless(input: WindowInput.start(), films: StartFilms.make()))
    #endif
    var runPages: ((TelegramStart) throws -> Void)?
    #if DEBUG
    if let sample, arguments.contains("--shot"), takeFlag("--live-checks"), options.contains("--root"),
       ProcessInfo.processInfo.environment["TG_ISOLATED_PROFILE"] == folder.lastPathComponent, folder.lastPathComponent.hasPrefix("stress-") {
        arguments += repeatElement(["--wait", "0.05"], count: 4000).joined()
        runPages = { start in
            start.inspectSample(in: folder) { command, value, x, y in
                switch command {
                case "key": _ = loom_host_send_key(value, false, false)
                case "type": loom_host_send_text(0, value, .max, .max)
                case "scroll": loom_host_send_scroll(x, y, 0, Float(value) ?? 0)
                case "photo": loom_host_send_files(x, y, sample + "/photo.jpg", true)
                case "hover": loom_host_send_mouse(0, x, y, false, 0)
                case "press", "menu", "resize":
                    for kind: UInt32 in [0, 1, 3, 2] { loom_host_send_mouse(kind, kind < 2 ? x : x + (command == "resize" ? 85 : 1), y, command == "menu", 1) }
                default: break
                }
            }
        }
    }
    if let pages, sample != nil {
        if takeFlag("--press-pages") {
            for _ in 0..<20_000 { arguments += ["--wait", "0.05"] }
            TelegramStart.prepareClicks(report) { point, secondary in
                for kind: UInt32 in 0...2 { loom_host_send_mouse(kind, Float(point.x), Float(point.y), secondary, 1) }
            }
        }
        runPages = { try $0.openEveryPage(of: URL(fileURLWithPath: pages)) }
    }
    #endif
    let program = try LoomHostProgram(TelegramStart.windowArguments(arguments, keptIn: folder), size: TelegramStart.size, identity: HostIdentity(id: StartIdentity.id, name: StartIdentity.name, program: Bundle.main.executablePath ?? CommandLine.arguments[0], earlierID: StartIdentity.earlierID, icon: Bundle.main.path(forResource: "Logo_64", ofType: "png")))
    #if os(Windows)
    WindowsTimeZone.repairCurrent()
    #elseif os(Linux)
    LinuxPlatform.install(searchProvider: (busName: StartSearch.busName, objectPath: StartSearch.objectPath))
    LoomHostProgram.filmEncoders = StartServices.filmEncoders()
    #endif
    Platform.current.application.restartArguments = restart
    registerAutostart()
    if removesData {
        try TelegramStart.removeData(in: folder, warn: report)
        end(0)
    }
    let start: TelegramStart
    do {
        start = try TelegramStart(folder: folder, size: program.size, isDark: isDark, usesTestServers: !production, mapTiles: mapTiles, links: links, files: sharedFiles, activationToken: { loom_host_activation_token($0) }, warn: report)
    } catch let error where !(error is TelegramStart.LinksHandedOver) {
        let failure = StartFailure(error), message = StartFailureWindow(failure, size: program.size, isDark: isDark)
        report(failure.text)
        _ = try program.run(message.window, title: "Telegram")
        guard message.triesAgain else { end(1) }
        Platform.current.application.restartArguments = TelegramStart.retryArguments(restart, links: links, files: sharedFiles)
        try Platform.current.application.relaunchAfterExit()
        exit(0)
    }
    start.window.drawsToFile = arguments.contains("--shot")
    let closing = StartClosing(start.window) { program.staysInTray = $0 }
    if let sample {
        start.start(first: screen, peer: peer, sample: sample, story: story)
        try runPages?(start)
    } else if let screen {
        guard start.open(screen) else { throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "\(screen) can't be opened"]) }
    } else {
        start.start()
    }
    if sample == nil { registerProgram(in: folder) }
    let finished = try withExtendedLifetime(closing) { try program.run(start.window, title: "Telegram", buttons: windowButtons) }
    start.finish(restart: restart)
    exit(finished && start.unopened == nil ? 0 : 1)
} catch is TelegramStart.LinksHandedOver {
    end(0)
} catch {
    report("\(error)")
    end(1)
}
