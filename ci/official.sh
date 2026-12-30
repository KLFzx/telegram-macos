#!/bin/bash
# Every page test with the project's own runner: tools/loom/loom builds loomc and the host profile, then one process per file.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out/first" "$out/again1" "$out/again2"; cd "$ROOT"
export LOOM_HOST_AVX2=0
(cd rust/app && cargo fetch --locked -q) && cargo fetch --locked -q --manifest-path packages/Loom/rust/cli/Cargo.toml || exit 1
git ls-files 'packages/*.test.loom' 'TelegramShare/*.test.loom' 'skins/*.test.loom' | tr -d '\r' > "$out/files.txt"
tools/loom/loom test packages/BusinessUI/Sources/BusinessUI/Loom/business.links.test.loom > "$out/build.log" 2>&1
echo "tools/loom/loom test: exit $?"; tail -40 "$out/build.log"
build="$ROOT/packages/LoomTelegram/.build/devtools"
app="$(find "$build" -path '*release/loomc*' -type f \( -name loomc -o -name loomc.exe \) | head -1)"
profile="$(find "$build" -maxdepth 1 -type d -name 'profile-*' | head -1)"
echo "loomc: $app; profile: $profile"
[ -x "$app" ] && [ -n "$profile" ] || exit 1
repo="$ROOT"; [ "$RUNNER_OS" = Windows ] && { profile="$(cygpath -m "$profile")"; repo="$(cygpath -m "$ROOT")"; }
export app profile repo
one() { # <folder of results> <file>
    n="${2//\//__}"
    timeout 600 "$app" test "$2" --repo "$repo" --profile "$profile" > "$1/$n.txt" 2>&1
    echo "$? $2" > "$1/$n.status"; }
export -f one
xargs -P 4 -I{} bash -c 'one "$0" "$1"' "$out/first" {} < "$out/files.txt"
cat "$out"/first/*.status | sort -k2 > "$out/first.status"
awk '$1 != 0 { print $2 }' "$out/first.status" > "$out/failed.txt"
echo "ran: $(wc -l < "$out/first.status"), files that failed: $(wc -l < "$out/failed.txt")"
for round in again1 again2; do
    while read -r f; do one "$out/$round" "$f" < /dev/null; done < "$out/failed.txt"
done
cat "$out"/first/*.txt | grep -oE '[0-9]+ passed, [0-9]+ failed' | awk '{ p += $1; f += $3 } END { print "tests passed: " p ", failed: " f }'
