#!/bin/bash
# The commit of the contribution with its base and Loom, no other submodule.
set -euo pipefail
mkdir -p "$ROOT" && cd "$ROOT"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }
git init -q .
again git fetch -q --depth 2 "https://github.com/$GITHUB_REPOSITORY" "$CHANGE"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$CHANGE" ]
[ "$(git rev-parse --short=10 HEAD~1)" = "$BASE" ]
git log -2 --format='%H %s'
git diff --stat HEAD~1 HEAD
again git submodule update -q --init --depth 1 -- packages/Loom
git -C packages/Loom log -1 --format='Loom %H'
