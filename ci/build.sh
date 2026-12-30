#!/bin/bash
# LoomDesktop, which runs page tests on Linux and Windows and draws a page with its made-up data.
set -euo pipefail
out="$PWD/out"; mkdir -p "$out"; cd "$ROOT"
export LOOM_HOST_AVX2=0 CARGO_PROFILE_RELEASE_LTO=off
# Loom inside this checkout links the Rust library of the app. With the developer CLI, as tools/loom/loom builds it:
# without it expect() is worked out by a small evaluator that knows no formats.
export LOOM_DEVELOPER_CLI=1 LOOM_RUST_LIBRARY="$ROOT/rust/app/build"
[ "$RUNNER_OS" = Windows ] && export LOOM_RUST_LIBRARY="$(cygpath -m "$LOOM_RUST_LIBRARY")"
(cd rust/app && cargo fetch --locked -q && ./build.sh > "$out/rust.log" 2>&1) || { tail -40 "$out/rust.log"; exit 1; }
(cd packages/Loom/Devkit/desktop && bash package.sh > "$out/build.log" 2>&1) || { tail -60 "$out/build.log"; exit 1; }
echo "Built after $SECONDS s"
cp -R packages/Loom/Devkit/desktop/dist/LoomDesktop "$out/../desktop"
