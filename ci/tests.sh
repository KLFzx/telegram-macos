#!/bin/bash
# The page tests of both pages: all pass with the change, and with the pages of the base exactly the new tests fail.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
pages=packages/SettingsUI/Sources/SettingsUI/Loom
(cd rust/app && cargo fetch --locked -q) && cargo fetch --locked -q --manifest-path packages/Loom/rust/cli/Cargo.toml || exit 1
tools/loom/loom --print-bin-path > "$out/build.log" 2>&1 || { tail -40 "$out/build.log"; echo "== native build system"
    LOOM_SWIFTPM_NATIVE=1 tools/loom/loom --print-bin-path > "$out/build.log" 2>&1 || { tail -60 "$out/build.log"; exit 1; }; export LOOM_SWIFTPM_NATIVE=1; }
LOOM_BIN="$(tail -1 "$out/build.log" | tr -d '\r')"; export LOOM_BIN; echo "Built $LOOM_BIN after $SECONDS s"
result=0
for page in hiddenchats.about developer.workspace; do
    tools/loom/loom check $pages/$page.loom > "$out/$page.check.txt" 2>&1; echo "== check $page: exit $?"; tail -5 "$out/$page.check.txt"
    tools/loom/loom test $pages/$page.test.loom > "$out/$page.after.txt" 2>&1; status=$?
    echo "== $page with the change: exit $status"; cat "$out/$page.after.txt"; [ $status = 0 ] || result=1
    git show HEAD~1:$pages/$page.loom > $pages/$page.loom
    tools/loom/loom test $pages/$page.test.loom > "$out/$page.before.txt" 2>&1; status=$?
    echo "== $page of the base with the new tests: exit $status"; cat "$out/$page.before.txt"; [ $status != 0 ] || result=1
    git checkout -q HEAD -- $pages/$page.loom
done
exit $result
