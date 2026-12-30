#!/bin/bash
# build.sh <folder>: builds <folder>/t with its own build.py in Debug and leaves an app that needs no checkout in <folder>/app.
set -uo pipefail
root=$1; cd "$root/t"
python=python3; [ "$RUNNER_OS" = Windows ] && python=python
clean() { sed 's/\x1b\[[0-9;]*m//g; s/\x1b\]8;;[^\x1b]*\x1b\\//g'; }
# Left by a build that was stopped.
find core-xprojects rust -path '*/build/*' -name unfinished 2>/dev/null | while read -r file; do echo "Unfinished: $file"; rm -rf "$(dirname "$file")"; done

"$python" -B tools/engine/stage.py "$root/e" > "$root/stage.log" 2>&1 || { tail -40 "$root/stage.log"; exit 1; }
rm -rf "$root"/e/cache/lean-*
echo "Engine staged after $SECONDS s"

# The toolchain on Windows sometimes fails on a step that works the next time. An error in a source file or the same errors twice are no accident.
before=
for try in 1 2 3; do
    log="$root/build-$try.log"
    "$python" -B packages/TelegramHost/build.py --engine "$root/e" --scratch "$root/b" > "$log" 2>&1; result=$?
    echo "Try $try ended with $result after $SECONDS s, $(grep -acE '(^|\] )(Compiling|SwiftCompile|SwiftDriver)' "$log") lines about compiling"
    [ $result = 0 ] && break
    errors="$(clean < "$log" | grep -aE '(error|fatal)[: ]|FAILED|Error [0-9]' | grep -avE 'warning:|Compiling|Downloaded|this is an error in' | sort -u | cut -c1-400)"
    echo "$errors" | head -40; echo ...; clean < "$log" | tail -25 | cut -c1-400
    grep -aoE '[a-z0-9]+ failed, see' "$log" | cut -d' ' -f1 | sort -u | while read -r part; do
        echo "== $part"; cp core-xprojects/*/build/x64/build/"$part.log" "$root/" 2>/dev/null; tail -40 "$root/$part.log" | cut -c1-400
    done
    clean < "$log" | grep -qaE '\.(swift|rs|c|cc|cpp|h|mm):[0-9]+:[0-9]+: (fatal )?error: ' && { echo "The sources don't compile"; break; }
    [ "$errors" = "$before" ] && break
    before="$errors"
    find core-xprojects rust -path '*/build/*' -name unfinished 2>/dev/null | while read -r file; do rm -rf "$(dirname "$file")"; done
done
df -h "$root/" | tail -1
[ $result = 0 ] || exit 1

program="$(tail -1 "$log" | tr -d '\r')"
[ "$RUNNER_OS" = Windows ] && program="$(cygpath -u "$program")"
[ -f "$program" ] || { echo "build.py named no program: $program"; exit 1; }
output="$(dirname "$program")"
rm -rf "$root/app"; mkdir -p "$root/app"
skip=(); for ending in o obj a lib exp pdb swiftmodule swiftdoc swiftsourceinfo build product; do skip+=(--exclude="*.$ending"); done
tar chf - "${skip[@]}" --exclude=ModuleCache --exclude=index -C "$output" . | tar xf - -C "$root/app" || exit 1
if [ "$RUNNER_OS" = Linux ]; then
    cp -L core-xprojects/calls/build/x64/lib/*.so* packages/Loom/Devkit/gpui/target/release/*.so "$root/app/" || exit 1
    cp -Ln "$(dirname "$(dirname "$(command -v swift)")")"/lib/swift/linux/*.so "$root/app/"
fi
du -sh "$root/app" "$root/b" "$root/e"
