#!/bin/bash
# All page tests of BusinessUI pass with the change, or fail in the same way on the base. With the old page only the changed test fails.
# The content of the page, without the title of its window, is the same before and after, as the stored pictures of the skins need it.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
pages=packages/BusinessUI/Sources/BusinessUI/Loom; page=business.quickreplyname; title="the title says add"
app=packages/Loom/Devkit/desktop/dist/LoomDesktop/LoomDesktop
common=(--prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom --strings Telegram-Mac/en.lproj/Localizable.strings)
python=python3; [ "$RUNNER_OS" = Windows ] && python=python
files="$out"; [ "$RUNNER_OS" = Windows ] && files="$(cygpath -m "$out")"
result=0
run() { # <page> <name of the result>
    "$app" --test "$pages/$1.test.loom" "${common[@]}" > "$out/$1.$2.txt" 2>&1; status=$?; echo "== $1, $2: exit $status"; grep -v "present surface" "$out/$1.$2.txt"; }
content() { # <name>
    for scenario in "" edit taken; do
        "$app" "$pages/$page.loom" --mock "$pages/$page.mock.json" "${common[@]}" --theme tools/loom/theme/themes.json ${scenario:+--scenario "$scenario"} --size 340x300 --wait 1 --tree "$files/$1-$scenario.json" --shot "$files/$1-$scenario.png" > "$out/$1-$scenario.log" 2>&1 || { echo "$1 $scenario: exit $?"; tail -5 "$out/$1-$scenario.log"; }
    done; }
for file in $pages/*.test.loom; do run "$(basename "$file" .test.loom)" after; done
content after
git show HEAD~1:$pages/$page.loom > $pages/$page.loom
run $page before; { [ $status != 0 ] && grep -q "$title" "$out/$page.before.txt" && grep -qE "(^|[^0-9])1 failed" "$out/$page.before.txt"; } || result=1
content before
git checkout -q HEAD -- $pages/$page.loom
for scenario in "" edit taken; do for kind in json; do
    if cmp "$out/before-$scenario.$kind" "$out/after-$scenario.$kind"; then echo "content '$scenario' $kind: same"; else echo "content '$scenario' $kind: DIFFERENT"; result=1; fi
done; done
git checkout -q HEAD~1
for file in $pages/*.test.loom; do run "$(basename "$file" .test.loom)" base > /dev/null; done
git checkout -q "$CHANGE"
for file in $pages/*.test.loom; do
    one="$(basename "$file" .test.loom)"; a="$(grep -v 'present surface' "$out/$one.after.txt")"; b="$(grep -v 'present surface' "$out/$one.base.txt")"
    if grep -qE "[1-9][0-9]* passed, 0 failed" <<< "$a"; then echo "$one: good"
    elif [ "$a" = "$b" ]; then echo "$one: fails in the same way on the base: $b"
    else echo "$one: FAILS ONLY WITH THE CHANGE"; result=1; fi
done
if [ "$RUNNER_OS" = Linux ]; then
    for check in "tools/l10n gen --check" "tools/lint-modal-progress --ci" "tools/lint-skin-coverage --ci" "tools/lint-skin-branches --ci"; do
        echo "== $check"; $python -B $check > "$out/lint.txt" 2>&1; status=$?; tail -5 "$out/lint.txt"; echo "exit $status"; [ $status = 0 ] || result=1
    done
fi
exit $result
