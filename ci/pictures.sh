#!/bin/bash
# Both pages with their made-up data in LoomDesktop, before and after.
set -euo pipefail
out="$PWD/out"; here="$PWD/ci"; mkdir -p "$out"; cd "$ROOT"
export LOOM_HOST_AVX2=0 CARGO_PROFILE_RELEASE_LTO=off
# Loom inside this checkout links the Rust library of the app.
(cd rust/app && cargo fetch --locked -q && ./build.sh > "$out/rust.log" 2>&1) || { tail -40 "$out/rust.log"; exit 1; }
(cd packages/Loom/Devkit/desktop && bash package.sh > "$out/build.log" 2>&1) || { tail -60 "$out/build.log"; exit 1; }
echo "Built after $SECONDS s"
python=python3; [ "$RUNNER_OS" = Windows ] && { python=python; out="$(cygpath -m "$out")"; here="$(cygpath -m "$here")"; }
"$python" "$here/pictures.py" "$out"
