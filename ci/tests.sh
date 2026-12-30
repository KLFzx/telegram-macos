#!/bin/bash
# The page tests of both pages. All pass with the change. Only the new test of each page fails with the pages of the base ("before"),
# and with pages that have keyText() but show the plain texts ("unused").
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
pages=packages/SettingsUI/Sources/SettingsUI/Loom
result=0
run() { # <folder> <page> <name of the result>
    packages/Loom/Devkit/desktop/dist/LoomDesktop/LoomDesktop --test "$1/$2.test.loom" --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom \
        --strings Telegram-Mac/en.lproj/Localizable.strings > "$out/$2.$3.txt" 2>&1; status=$?; echo "== $2, $3: exit $status"; cat "$out/$2.$3.txt"; }
fails() { [ $status != 0 ] && grep -q "$1" "$out/$2.txt" && grep -qE "(^|[^0-9])1 failed" "$out/$2.txt"; }
for page in hiddenchats.about developer.workspace; do
    run $pages $page after; [ $status = 0 ] || result=1
    git show HEAD~1:$pages/$page.loom > $pages/$page.loom
    run $pages $page before; fails "as this computer does" $page.before || result=1
    git show HEAD:$pages/$page.loom | sed '/^func keyText/!s/keyText(/(/g' > $pages/$page.loom
    run $pages $page unused; fails "as this computer does" $page.unused || result=1
    git checkout -q HEAD -- $pages/$page.loom
done
echo "== pages of the base that call keyLabel() inside expect(), only to know"
run packages/ChatListUI/Sources/ChatListUI/Loom chatlist.header base
run $pages settings.shortcuts base
exit $result
