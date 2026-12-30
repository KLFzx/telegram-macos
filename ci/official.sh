#!/bin/bash
# loom check over all pages and the page tests of DataUsageUI before and after, then loom-screens, the step of the app build, over all pages.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
export LOOM_HOST_AVX2=0
git fetch -q --depth 1 https://github.com/KLFzx/telegram-macos "$AFTER" || exit 1
(cd rust/app && cargo fetch --locked -q) && cargo fetch --locked -q --manifest-path packages/Loom/rust/cli/Cargo.toml || exit 1
D=packages/DataUsageUI/Sources/DataUsageUI/Loom
py=python3; [ "$RUNNER_OS" = Windows ] && py=python
cat > "$out/show.py" <<'PY'
import json, sys
report = json.load(open(sys.argv[1], encoding="utf-8"))
issues = report.get("issues", [])
errors = [i for i in issues if i.get("severity") != "warning"]
print({k: v for k, v in report.items() if not isinstance(v, (list, dict))}, len(issues), "findings,", len(errors), "errors")
for i in errors: print("  ERROR", i.get("file"), i.get("line"), i.get("column"), i.get("message"))
PY
state() { # <name>
    git log -1 --format="=== $1: %H %s"
    tools/loom/loom check --repo "$PWD" --json > "$out/check-$1.json" 2> "$out/check-$1.err"; echo "loom check of all pages: exit $?, after $SECONDS s"
    "$py" "$out/show.py" "$out/check-$1.json" || tail -30 "$out/check-$1.err"
    for f in "$D"/*.test.loom; do
        tools/loom/loom test "$f" > "$out/test-$1-$(basename "$f").txt" 2>&1; echo "--- $(basename "$f"): exit $?: $(grep -oE '[0-9]+ passed, [0-9]+ failed' "$out/test-$1-$(basename "$f").txt" | tail -1)"
    done
    cut -c1-600 "$out/test-$1-settings.transcription.test.loom.txt" | tail -40; }
state before
git checkout -q "$AFTER"; git diff --stat "$TM" HEAD
state after
# The step of the app build itself, each folder by its own so one error hides no other.
export LOOM_RUST_LIBRARY="$PWD/packages/LoomTelegram/.build/devtools/bridge"
[ "$RUNNER_OS" = Windows ] && LOOM_RUST_LIBRARY="$(cygpath -m "$LOOM_RUST_LIBRARY")"
ls "$LOOM_RUST_LIBRARY"
cd packages/LoomTelegram
flags=(); [ "$RUNNER_OS" = Linux ] && flags=(-Xswiftc -use-ld=lld)
if swift build -c release --product loom-screens "${flags[@]}" > "$out/screens-build.log" 2>&1; then
    tool="$(swift build -c release --show-bin-path | tr -d '\r')/loom-screens"; [ "$RUNNER_OS" = Windows ] && tool="$(cygpath -u "$tool")"
    cd "$ROOT"
    for name in before after; do
        [ $name = before ] && git checkout -q "$TM" || git checkout -q "$AFTER"
        n=0 bad=0
        for dir in packages/*/Sources/Loom packages/*/Sources/*/Loom; do
            [ -d "$dir" ] || continue
            n=$((n + 1)); "$tool" --batch "$dir" "$out/../screens/$name/$n" "$out/../screens/cache-$name-$n" > "$out/one.txt" 2>&1 || { bad=$((bad + 1)); echo "  $dir:"; grep -v "written" "$out/one.txt" | cut -c1-500 | head -5; }
        done
        echo "loom-screens $name: $n folders, $bad failed"
    done
else echo "loom-screens didn't build"; tail -15 "$out/screens-build.log" | cut -c1-400; fi
exit 0
