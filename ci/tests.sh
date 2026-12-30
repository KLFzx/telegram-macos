#!/bin/bash
# The page tests of both pages: all pass with the change, and with the pages of the base only the new test of each page fails.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
pages=packages/SettingsUI/Sources/SettingsUI/Loom
result=0
run() { packages/Loom/Devkit/desktop/dist/LoomDesktop/LoomDesktop --test $pages/$1.test.loom --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom \
    --strings Telegram-Mac/en.lproj/Localizable.strings --theme tools/loom/theme/themes.json > "$out/$1.$2.txt" 2>&1; status=$?; echo "== $1, $2: exit $status"; cat "$out/$1.$2.txt"; }
for page in hiddenchats.about developer.workspace; do
    run $page after; [ $status = 0 ] || result=1
    git show HEAD~1:$pages/$page.loom > $pages/$page.loom
    run $page before; [ $status != 0 ] && grep -q "as this computer does" "$out/$page.before.txt" || result=1
    git checkout -q HEAD -- $pages/$page.loom
done
exit $result
