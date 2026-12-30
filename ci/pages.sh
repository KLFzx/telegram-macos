#!/bin/bash
# The page tests of InstantPageUI with the change, with the old page and on the base. Only the new test may fail with the old page.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out" "$ROOT"; cd "$ROOT"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }
pages=packages/InstantPageUI/Sources/InstantPageUI/Loom; page=instantPage.instantView; title="the font menu names the fonts as Appearance does"
app=packages/Loom/Devkit/desktop/dist/LoomDesktop/LoomDesktop
python=python3; [ "$RUNNER_OS" = Windows ] && python=python
result=0
run() { "$app" --test "$pages/$1.test.loom" --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom --strings Telegram-Mac/en.lproj/Localizable.strings > "$out/$1.$2.txt" 2>&1; status=$?; echo "== $1, $2: exit $status"; grep -v "present surface" "$out/$1.$2.txt"; }
for file in $pages/*.test.loom; do run "$(basename "$file" .test.loom)" after; done
git show HEAD~1:$pages/$page.loom > $pages/$page.loom
run $page before; { [ $status != 0 ] && grep -q "$title" "$out/$page.before.txt" && grep -qE "(^|[^0-9])1 failed" "$out/$page.before.txt"; } || { echo "The new test doesn't fail alone with the old page"; result=1; }
git checkout -q HEAD -- $pages/$page.loom
git checkout -q HEAD~1
for file in $pages/*.test.loom; do run "$(basename "$file" .test.loom)" base; done
git checkout -q "$CHANGE"
for file in $pages/*.test.loom; do
    one="$(basename "$file" .test.loom)"; a="$(grep -v 'present surface' "$out/$one.after.txt")"; b="$(grep -v 'present surface' "$out/$one.base.txt")"
    if grep -qE "[1-9][0-9]* passed, 0 failed" <<< "$a"; then echo "$one: good"
    elif [ "$a" = "$b" ]; then echo "$one: fails in the same way on the base"
    else echo "$one: FAILS ONLY WITH THE CHANGE"; result=1; fi
done
if [ "$RUNNER_OS" = Linux ]; then
    lint() { for check in "l10n gen --check" "lint-modal-progress --ci" "lint-skin-coverage --ci" "lint-skin-branches --ci" "lint-swift-size --ci" "lint-platform --ci" "lint-linux --ci" "lint-portable --ci" "lint-deps --ci"; do
        $python -B tools/$check > "$out/lint.txt" 2>&1; echo "$check: exit $?"; tail -3 "$out/lint.txt" | cut -c1-300; done; }
    lint > "$out/lint.after.txt"; git checkout -q HEAD~1; lint > "$out/lint.base.txt"; git checkout -q "$CHANGE"
    cat "$out/lint.after.txt"; echo "== lint, base against change"; diff <(grep ': exit' "$out/lint.base.txt") <(grep ': exit' "$out/lint.after.txt") || result=1
fi
exit $result
