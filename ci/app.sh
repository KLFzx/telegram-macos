#!/bin/bash
# app.sh <folder> <derived data>: the Debug app of the scheme Telegram, with the flags of the maintainers' own job in .github/workflows/loom-pr.yml.
set -euo pipefail
root=$1; data=$2; log="$root.app.log"
cd "$root"
xcodebuild -showComponent MetalToolchain 2>/dev/null | grep -q 'Status: installed' || xcodebuild -downloadComponent MetalToolchain > "$root.metal.log" 2>&1 || { tail -20 "$root.metal.log"; exit 1; }
bash rust/app/build.sh > "$root.rust.log" 2>&1 || { tail -40 "$root.rust.log"; exit 1; }
(while sleep 300; do echo "$(date +%T) $(grep -cE '^(SwiftCompile|CompileC|SwiftDriver) ' "$log") compile steps, $(df -h / | awk 'END { print $4 }') free, $(sysctl -n vm.swapusage)"; done) & watcher=$!
trap 'kill $watcher' EXIT
code=0; start=$SECONDS
SWIFT_DETERMINISTIC_HASHING=1 xcodebuild -workspace Telegram-Mac.xcworkspace -scheme Telegram -configuration Debug -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$data" -skipPackagePluginValidation -skipMacroValidation -disableAutomaticPackageResolution -IgnoreFileSystemDeviceInodeChanges=YES \
    MACOSX_DEPLOYMENT_TARGET=12.0 CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build > "$log" 2>&1 || code=$?
echo "xcodebuild: exit $code after $((SECONDS - start)) s, $(grep -cE '^(SwiftCompile|CompileC|SwiftDriver) ' "$log" || true) compile steps"
du -sh "$data" || true
if [ $code != 0 ]; then
    grep -E '(error|fatal error): |Undefined symbol' "$log" | sort -u | cut -c1-400 | head -40 || true
    tail -30 "$log" | cut -c1-400
fi
exit $code
