#!/bin/bash
# tests.sh <folder>: runs swift test for each package in T_TESTS ("ChatUI", or "ChatUI:SomeTests" for a part) with the libraries of the built app.
# A package whose tests don't build, fail, crash or don't exist fails the step.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; root=$1; cd "$root/t"; mkdir -p "$root/tests"
calls="$root/t/core-xprojects/calls/build/x64"
export TELEGRAM_ENGINE="$root/e" TELEGRAM_RUST_STANDALONE=1 CLIENT_CALLS_LIBRARY="$calls/lib" VOICE_OPUS_LIBRARY="$calls" LOOM_HOST_LIBRARY="$root/t/packages/Loom/Devkit/gpui/target/release"
if [ "$RUNNER_OS" = Windows ]; then
    flags=(-Xcxx -D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH)
    PATH="$(cygpath "$calls/lib"):$(cygpath "$LOOM_HOST_LIBRARY"):$PATH"
else
    flags=(-Xswiftc -use-ld=lld -Xlinker -z -Xlinker nostart-stop-gc -Xlinker -lfreetype -Xlinker -lfontconfig)
    export LD_LIBRARY_PATH="$calls/lib:$LOOM_HOST_LIBRARY"
fi
plain=(); [ "$RUNNER_OS" = Windows ] && plain=(python -B "$here/plain.py")
bad=0
for one in $T_TESTS; do
    package=${one%%:*}; filter=(); [ "$package" = "$one" ] || filter=(--filter "${one#*:}")
    log="$root/tests/$package.log"; start=$SECONDS
    if [ ! -f "packages/$package/Package.swift" ]; then echo "$one: there is no such package"; bad=1; continue; fi
    all=(--manifest-cache none --package-path "packages/$package" --scratch-path "$root/p/$package" "${flags[@]}")
    { swift build --build-tests "${all[@]}" || { echo "Building again"; swift build --build-tests "${all[@]}"; }; } > "$log" 2>&1; result=$?
    built=$((SECONDS - start))
    if [ $result = 0 ]; then timeout 1800 "${plain[@]}" swift test --skip-build "${all[@]}" "${filter[@]}" >> "$log" 2>&1; result=$?; fi
    counts="$(grep -aoE 'Executed [0-9]+ tests?, with.*failures?|Test run with [0-9]+ tests?.*(passed|failed)' "$log" | sort -u | tr '\n' ';')"
    if [ $result = 0 ] && ! grep -qE '(Executed|with) [1-9][0-9]* test' <<< "$counts"; then result="0, but no test ran"; fi
    line="$one: exit $result, built in $built s, all in $((SECONDS - start)) s; $counts"
    echo "$line"; echo "- tests $line" >> "$GITHUB_STEP_SUMMARY"
    if [ "$result" != 0 ]; then bad=1; grep -aE 'error: |[Ff]atal|crashed' "$log" | sort -u | cut -c1-400 | head -30; tail -15 "$log" | cut -c1-400; fi
done
exit $bad
