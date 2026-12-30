#!/bin/bash
# Unchanged upstream telegram-macos with its pinned Loom, or with the Loom commit in LOOM_REV. No other submodule.
set -euo pipefail
mkdir -p "$ROOT" && cd "$ROOT"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }
git init -q .
again git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$TM"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$TM" ]
again git submodule update -q --init --depth 1 -- packages/Loom
if [ -n "${LOOM_REV:-}" ]; then
    again git -C packages/Loom fetch -q --depth 1 https://github.com/TelegramMessenger/Loom "$LOOM_REV"
    git -C packages/Loom checkout -q FETCH_HEAD
    cargo metadata --manifest-path rust/Cargo.toml --format-version 1 > /dev/null # the newer Loom needs a newer lock file
    git diff --stat -- rust/Cargo.lock
fi
git log -1 --format='telegram-macos %H %s'
git -C packages/Loom log -1 --format='Loom %H %s'
