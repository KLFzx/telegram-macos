#!/bin/bash
# Unchanged upstream telegram-macos with its pinned Loom. No other submodule.
set -euo pipefail
mkdir -p "$ROOT" && cd "$ROOT"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }
git init -q .
again git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$TM"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$TM" ]
again git submodule update -q --init --depth 1 -- packages/Loom
git log -1 --format='telegram-macos %H %s'
git -C packages/Loom log -1 --format='Loom %H %s'
