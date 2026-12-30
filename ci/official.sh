#!/bin/bash
# The page tests of the touched packages before and after the change, then on pages broken on purpose, which must fail.
set -uo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
export LOOM_HOST_AVX2=0
git fetch -q --depth 1 https://github.com/KLFzx/telegram-macos "$AFTER" || exit 1
(cd rust/app && cargo fetch --locked -q) && cargo fetch --locked -q --manifest-path packages/Loom/rust/cli/Cargo.toml || exit 1
F=packages/FeatureScreensUI/Sources/FeatureScreensUI/Loom
G=packages/GalleryUI/Sources/GalleryUI/Loom
I=packages/InputDataUI/Sources/InputDataUI/Loom
rights=$F/community.admins.rights.test.loom; button=$G/gallery.sponsored-button.test.loom
image=$I/ui.imagebutton.test.loom; table=$I/alerts.table_footer.test.loom
tools/loom/loom test "$rights" > "$out/build.log" 2>&1
echo "first tools/loom/loom test: exit $?, built after $SECONDS s"; tail -5 "$out/build.log"
build="$ROOT/packages/LoomTelegram/.build/devtools"
app="$(find "$build" -path '*release/loomc*' -type f \( -name loomc -o -name loomc.exe \) | head -1)"
profile="$(find "$build" -maxdepth 1 -type d -name 'profile-*' | head -1)"
[ -x "$app" ] && [ -n "$profile" ] || { tail -60 "$out/build.log"; exit 1; }
repo="$ROOT"; [ "$RUNNER_OS" = Windows ] && { profile="$(cygpath -m "$profile")"; repo="$(cygpath -m "$ROOT")"; }
export app profile repo
one() { # <folder of results> <file>
    n="${2//\//__}"
    timeout 600 "$app" test "$2" --repo "$repo" --profile "$profile" > "$1/$n.txt" 2>&1
    echo "$? $2" > "$1/$n.status"; }
export -f one
all() { # <name>: every page test of the three packages
    mkdir -p "$out/$1"
    git ls-files 'packages/FeatureScreensUI/*.test.loom' 'packages/InputDataUI/*.test.loom' 'packages/GalleryUI/*.test.loom' | tr -d '\r' > "$out/$1.files"
    xargs -P 4 -I{} bash -c 'one "$0" "$1"' "$out/$1" {} < "$out/$1.files"
    echo "=== $1, all page tests of the three packages: $(wc -l < "$out/$1.files") files, $(cat "$out/$1"/*.status | grep -vc '^0 ') failed"
    for p in FeatureScreensUI InputDataUI GalleryUI; do
        cat "$out/$1"/packages__"$p"__*.txt | grep -oE '[0-9]+ passed, [0-9]+ failed' |
            awk -v p="$p" '{ a += $1; f += $3 } END { print "    " p ": " a " tests passed, " f " failed" }'
    done
    cat "$out/$1"/*.status | grep -v '^0 ' | sort -k2; }
named() { # <title> <file>...: the command of the project itself
    echo "=== $1"; shift
    for f in "$@"; do
        [ -f "$f" ] || { echo "--- $f: not there"; continue; }
        tools/loom/loom test "$f" > "$out/named.txt" 2>&1; echo "--- $f: exit $?"; cut -c1-700 "$out/named.txt"
    done; }

git log -1 --format='before: %H %s'
named before "$rights" "$image" "$button" "$table"
all before

git checkout -q "$AFTER" && git log -1 --format='after: %H %s' && git diff --stat HEAD "$TM"
named after "$rights" "$image" "$button" "$table"
all after

broken() { # <title> <page> <sed expression> <test>: the change must be there and the test must fail
    sed -i "$3" "$2"; git diff --unified=0 -- "$2" | tail -n +5
    git diff --quiet -- "$2" && echo "NOT CHANGED"
    named "broken on purpose: $1" "$4"; git checkout -q -- "$2"; }
broken "a leaving button still reports a press" "$G/gallery.sponsored-button.loom" 's/if !leaving && content.title/if content.title/' "$button"
broken "leave reports twice" "$G/gallery.sponsored-button.loom" 's/    if !leaving {/    if true {/' "$button"
broken "too many bots gives the text of another error" "$F/channel.admin.errors.loom" 's/l10n("Channel.TooMuchBots")/l10n("Channel.BotDoesntSupportGroups")/' "$rights"
broken "a group gets the text of a channel" "$F/channel.admin.errors.loom" 's/isGroup ? "Group.ErrorAddBlocked" : /isGroup ? "Channel.ErrorAddBlocked" : /' "$rights"

# alerts.table_footer: is the height of #table the height of its rows or of the window of the mock?
probe=$I/alerts.table_footer.test.loom
cat > "$probe" <<'LOOM'
test "one row" {
    set(width: 480, table: ["titleColor": nil, "rows": [["title": "Fee", "titleLines": 1, "value": "10", "valueLines": 0, "icon": ""]]])
    expect(element("row.0").frame.height == -1)
}
test "table with one row" {
    set(width: 480, table: ["titleColor": nil, "rows": [["title": "Fee", "titleLines": 1, "value": "10", "valueLines": 0, "icon": ""]]])
    expect(element("table").frame.height == -1)
}
test "table without rows" {
    set(table: ["titleColor": nil, "rows": []])
    expect(element("table").frame.height == -1)
}
LOOM
named "probe: the mock is 220 high" "$probe"
sed -i 's/"height": 220/"height": 300/' "$I/alerts.table_footer.mock.json"
named "probe: the mock is 300 high" "$probe"
git checkout -q -- "$I"
rm -f "$out/named.txt"
