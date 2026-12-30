#!/bin/bash
# trim.sh <folder> [sizes]: prints what the build folders are made of and removes what no later build reads.
root=$1; cd "$root/t" || exit 1
sizes() { du -sm "$root"/b/* "$root"/b/out/* "$root"/b/helpers-build/* "$root"/b/helpers-build/out/* "$root"/e/* "$root"/e/native/target/* core-xprojects/*/build/* core-xprojects/*/build/x64/* rust/app/build rust/target \
    packages/Loom/Devkit/gpui/target/release/* packages/Loom/Devkit/webkit/target ~/.cargo/git ~/.cargo/registry/* 2>/dev/null | awk '$1 >= 40' | sort -rn | head -45; }
sizes
echo "Inside of the two largest"
du -m --max-depth=4 "$root/b/out" 2>/dev/null | awk '$1 >= 60' | sort -rn | head -40
find "$root/b/out" -type f -printf '%s %f\n' 2>/dev/null | awk '{n=$2; if (!sub(/.*\./, "", n)) n="none"; s[n]+=$1; c[n]++} END {for (n in s) if (s[n] > 3e7) printf "%d MB in %d files .%s\n", s[n]/1e6, c[n], n}' | sort -rn | head -20
du -sm packages/Loom/Devkit/gpui/target/release/build/* 2>/dev/null | awk '$1 >= 40' | sort -rn | head -30
[ "${2:-}" = sizes ] && exit 0
# core-xprojects/ffmpeg/README.md: the sources and logs can go once a build has saved its licences.
for part in core-xprojects/calls/build/x64 core-xprojects/ffmpeg/build/x64; do
    [ -d "$part/licenses" ] && [ ! -e "$part/unfinished" ] && rm -rf "$part/build"
done
exit 0
