"""plan.py: turns the inputs of workflow_dispatch (INPUTS) or ci/request.json after a push into the plan of one run.

It resolves branches to commits, sorts the packages by what their tests need and names the caches of the native libraries.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).parent
FORK = os.environ.get("GITHUB_REPOSITORY_OWNER", "KLFzx")
OFFICIAL = "TelegramMessenger/telegram-macos"
IOS = "TelegramMessenger/Telegram-iOS"
IOS_BRANCH = "loom-macos-pin"
TOOLS = ["scripts/configure_frameworks.sh", "scripts/framework-inputs.sh", "scripts/xcode27.sh", "buildbox/cache-paths.sh"]
# What decides the contents of each group of native libraries: folders of this repository and folders of Telegram-iOS.
GROUPS = {
    "codecs": ([f"core-xprojects/{name}" for name in ("OpenH264", "openssl", "libopus", "libvpx", "Mozjpeg", "libwebp", "dav1d", "ffmpeg", "tde2e")],
               ["third-party/opus", "third-party/mozjpeg", "submodules/ffmpeg", "third-party/td/td"]),
    "webrtc": (["core-xprojects/webrtc", "submodules/tg_owt"], []),
    "engines": (["core-xprojects/wallet-engine", "core-xprojects/mtproto-engine", "packages/WalletEngine", "rust/rust-toolchain.toml"],
                ["third-party/wallet-engine", "third-party/mtproto-engine"]),
    "nova": ([f"core-xprojects/{name}" for name in ("nova-engine", "speech-native", "tlottie", "tinyasr", "litehtml-parser")]
             + ["submodules/nova", "submodules/tlottie", "submodules/tinyasr", "third-party/speech-native", "third-party/twidget", "third-party/widget-sandbox", "rust/rust-toolchain.toml"],
             ["third-party/mtproto-engine", "third-party/tinyasr"]),
}


def git(folder, *arguments):
    return subprocess.run(["git", "-C", str(folder), *arguments], check=True, capture_output=True, text=True).stdout


def resolve(repo, ref):
    if re.fullmatch(r"[0-9a-f]{40}", ref):
        return ref
    names = [ref] if ref.startswith("refs/") else [f"refs/heads/{ref}", f"refs/tags/{ref}^{{}}", f"refs/tags/{ref}"]
    for name in names:
        if found := git(".", "ls-remote", f"https://github.com/{repo}", name).split():
            return found[0]
    sys.exit(f"{repo} has no branch or tag {ref}; name a commit by its 40 digits")


def trees(repo, sha, folder, sparse=None):
    git(".", "init", "-q", str(folder))
    git(folder, "remote", "add", "origin", f"https://github.com/{repo}")
    git(folder, "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", sha)
    if sparse:
        git(folder, "sparse-checkout", "set", "--no-cone", sparse)
        git(folder, "checkout", "-q", "FETCH_HEAD")
    return folder


def listing(folder, paths):
    text = git(folder, "ls-tree", "FETCH_HEAD", *paths)
    if len(text.splitlines()) != len(set(paths)):
        sys.exit(f"some of these moved, ci/plan.py needs an update: {paths}\n{text}")
    return text


def closure(root, name):
    """Every folder a package names, also under a condition. More than needed is fine, less isn't."""
    seen, left = set(), [f"packages/{name}"]
    while left:
        folder = left.pop()
        if folder in seen:
            continue
        seen.add(folder)
        manifest = root / folder / "Package.swift"
        if folder.startswith("packages/") and manifest.is_file():
            for path in re.findall(r'"((?:\.\./)+[\w./-]*\w)"', manifest.read_text(encoding="utf-8")):
                left.append(os.path.normpath(f"{folder}/{path}").replace("\\", "/"))
    return seen


def main():
    given = json.loads(os.environ.get("INPUTS") or "null") or json.loads((HERE / "request.json").read_text(encoding="utf-8"))
    given = {key: str(value if value is not None else "").strip() for key, value in given.items()}

    def words(key, pattern, most=99):
        found = [word for word in re.split(r"[\s,]+", given.get(key, "")) if word]
        for word in found:
            if not re.fullmatch(pattern, word):
                sys.exit(f"{key}: {word!r} is not allowed")
        if len(found) > most:
            sys.exit(f"{key} takes one value")
        return found

    ref, repo = "".join(words("ref", r"[\w./-]+", 1)), "".join(words("repo", r"[\w.-]+/[\w.-]+", 1))
    if repo and not ref:
        sys.exit("repo needs ref")
    repo = repo or (f"{FORK}/telegram-macos" if ref else OFFICIAL)
    sha = resolve(repo, ref or "refs/heads/loom")
    ios = resolve(IOS, IOS_BRANCH)
    xcode = os.environ["XCODE"]
    tests = words("tests", r"\w+(:[\w./]+)?")
    build_app, natives = given.get("app") in ("yes", "true", "True"), given.get("natives") in ("yes", "true", "True")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as place:
        app_tree = trees(repo, sha, Path(place) / "app", "/packages/*/Package.swift")
        ios_tree = trees(IOS, ios, Path(place) / "ios")
        keys, recipe = {}, hashlib.sha256((HERE / "native.sh").read_bytes()).hexdigest()
        for name, (here, there) in GROUPS.items():
            text = [xcode, recipe, listing(app_tree, here + TOOLS), listing(ios_tree, there) if there else "", keys["codecs"] if name == "webrtc" else ""]
            keys[name] = f"mac-1-{name}-" + hashlib.sha256("\n".join(text).encode()).hexdigest()[:20]
        light, full = [], []
        for one in tests:
            package = one.split(":")[0]
            if not (app_tree / "packages" / package / "Package.swift").is_file():
                sys.exit(f"tests: there is no packages/{package}")
            needs = {path for path in closure(app_tree, package) if not path.startswith("packages/")}
            print(f"{package}: {'full: ' + ' '.join(sorted(needs)) if needs else 'needs only packages/'}", file=sys.stderr)
            (full if needs else light).append(one)
    plan = {"repo": repo, "sha": sha, "ios_sha": ios, "light": " ".join(light), "full": " ".join(full), "app": build_app,
            "natives": bool(natives or build_app or full), "open": words("open", r"[\w:/@.?=&-]+"), "keys": keys}
    print(json.dumps(plan, indent=1), file=sys.stderr)
    print("plan=" + json.dumps(plan))
    for name, key in keys.items():
        print(f"{name}={key}")


main()
