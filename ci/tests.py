"""tests.py <folder> <logs> <light|full> <package or package:filter>...: swift test for each package.

A package fails when it doesn't build, a test fails twice, the test process crashes or hangs, or no test ran.
"""
import glob
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ElementTree
from pathlib import Path

root, logs, tier, wanted = Path(sys.argv[1]), Path(sys.argv[2]).resolve(), sys.argv[3], sys.argv[4:]
logs.mkdir(parents=True, exist_ok=True)
scratch = root.parent / "spm"
link = []
if tier == "full":
    # The link flags of the maintainers' job in .github/workflows/loom-pr.yml.
    folders = ["speech-native/build", "libvpx/build/libvpx/lib", "ffmpeg/build/ffmpeg/lib", "libopus/build/libopus/lib", "libwebp/build/libwebp/lib", "Mozjpeg/build",
               "openssl/build/openssl/lib", "webrtc/build/webrtc", "OpenH264/build/output/lib", "dav1d/build/dav1d/lib", "tde2e/build/tde2e/lib"]
    link = [flag for folder in folders for library in sorted(glob.glob(f"{root}/core-xprojects/{folder}/*.a")) for flag in ("-Xlinker", library)]
    link += ["-Xlinker", "-lbz2", "-Xlinker", "-liconv"]


def swift(log, action, package, *arguments, limit):
    # The build system that Swift 6.4 takes by default refuses a static library, such as TelegramRust, in two products.
    command = ["swift", action, "--build-system", "native", "--package-path", f"packages/{package}", "--scratch-path", str(scratch), *arguments, *link]
    with open(log, "a", encoding="utf-8") as output:
        output.write("$ " + " ".join(command) + "\n")
        output.flush()
        try:
            return subprocess.run(command, cwd=root, stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT, timeout=limit).returncode
        except subprocess.TimeoutExpired:
            output.write(f"hung for {limit} s\n")
            return 124


def results(report, log):
    """Names of failed and passed tests from the reports of XCTest and Swift Testing."""
    failed, passed = set(), set()
    for file in (report, report.with_name(report.stem + "-swift-testing.xml")):
        if file.is_file():
            for case in ElementTree.parse(file).iter("testcase"):
                name = f"{case.get('classname')}/{case.get('name')}"
                if case.find("failure") is not None or case.find("error") is not None:
                    failed.add(name)
                elif case.find("skipped") is None:
                    passed.add(name)
    # XCTest reports a skipped test as passed, only its messages tell.
    skipped = {f"{suite}/{test}" for suite, test in re.findall(r"Test Case '-\[(\S+) (\S+)\]' skipped", log.read_text(encoding="utf-8", errors="replace"))}
    return failed, passed - failed - skipped


def run(log, package, chosen, count):
    report = logs / f"{package}-{count}.xml"
    code = swift(log, "test", package, "--skip-build", "--parallel", "--num-workers", "3", "--verbose", "--xunit-output", str(report), *(["--filter", chosen] if chosen else []), limit=2400)
    return code, *results(report, log)


def check(one):
    package, _, chosen = one.partition(":")
    log = logs / f"{package}.log"
    began = time.time()
    if code := swift(log, "build", package, "--build-tests", limit=5 * 3600):
        return f"the tests don't build (exit {code})", 0, time.time() - began, 0, log
    built = time.time() - began
    code, failed, passed = run(log, package, chosen, 1)
    note = ""
    if code:
        # Once more, for tests that depend on time.
        code, again, passed_again = run(log, package, chosen, 2)
        note = f"passed only the second time: {', '.join(sorted(failed)) or 'the test process'}" if not code else ""
        failed, passed = again, passed_again
    problem = ""
    if code or failed:
        problem = "failed: " + (", ".join(sorted(failed)) or f"the test process ended with {code}")
    elif not passed:
        problem = "no test ran"
    if note and not problem:
        print(f"::warning title={package}::{note[:1000]}")
    return problem, len(passed), built, time.time() - began - built, log


bad = False
with open(logs / "rust.log", "w") as output:
    bridge = subprocess.run(["bash", "rust/app/build.sh"], cwd=root, stdout=output, stderr=subprocess.STDOUT).returncode
if bridge:
    print((logs / "rust.log").read_text(errors="replace")[-4000:])
    sys.exit("the Rust library that every package links did not build")
for one in wanted:
    problem, passed, built, ran, log = check(one)
    line = f"{'FAILED' if problem else 'ok'} {one}: {passed} tests passed, built in {built:.0f} s, ran in {ran:.0f} s{'; ' + problem if problem else ''}"
    print(line[:3000], flush=True)
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(f"- {line[:3000]}\n")
    if problem:
        bad = True
        text = log.read_text(encoding="utf-8", errors="replace").splitlines()
        errors = list(dict.fromkeys(row for row in text if re.search(r"error: |Undefined symbol|referenced from|Fatal error|✘|crashed|hung for", row)))
        print("\n".join("    " + row[:400] for row in (errors[:40] or text[-40:])), flush=True)
sys.exit(bad)
