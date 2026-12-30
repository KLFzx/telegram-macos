#!/bin/bash
# Every page test of the repository, one process per file, 4 at a time. Each failed file runs twice more, one at a time.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out/first" "$out/again1" "$out/again2"; cd "$ROOT"
app="$ROOT/packages/Loom/Devkit/desktop/dist/LoomDesktop/LoomDesktop"
git ls-files 'packages/*.test.loom' 'TelegramShare/*.test.loom' 'skins/*.test.loom' > "$out/files.txt"
echo "files: $(wc -l < "$out/files.txt")"
export app
one() { # <folder of results> <file>
    n="${2//\//__}"
    timeout 600 "$app" --test "$2" --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom \
        --strings Telegram-Mac/en.lproj/Localizable.strings > "$1/$n.raw" 2>&1
    code=$?
    grep -v "present surface" "$1/$n.raw" > "$1/$n.txt"; rm "$1/$n.raw"
    echo "$code $2" > "$1/$n.status"; }
export -f one
tr -d '\r' < "$out/files.txt" | xargs -P 4 -I{} bash -c 'one "$0" "$1"' "$out/first" {}
cat "$out"/first/*.status | sort -k2 > "$out/first.status"
awk '$1 != 0 { print $2 }' "$out/first.status" > "$out/failed.txt"
echo "ran: $(wc -l < "$out/first.status"), files that failed: $(wc -l < "$out/failed.txt")"
for round in again1 again2; do
    while read -r f; do one "$out/$round" "$f" < /dev/null; done < "$out/failed.txt"
done
while read -r f; do
    n="${f//\//__}"
    echo "=============== $f: exit $(cut -d' ' -f1 "$out/first/$n.status"), again $(cut -d' ' -f1 "$out/again1/$n.status"), $(cut -d' ' -f1 "$out/again2/$n.status")"
    head -c 4000 "$out/again1/$n.txt"
done < "$out/failed.txt"
cat "$out"/first/*.txt | grep -oE '[0-9]+ passed, [0-9]+ failed' | awk '{ p += $1; f += $3 } END { print "tests passed: " p ", failed: " f }'
