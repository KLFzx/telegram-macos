#!/bin/bash
# sources.sh <folder>: the planned commit in <folder>/t with the submodules that packages/TelegramHost/README.md names, over HTTPS.
set -euo pipefail
root=$1
mkdir -p "$root/t" && cd "$root/t"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }

git init -q .
again git fetch -q --depth 1 "https://github.com/$T_REPO" "$T_SHA"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$T_SHA" ]
git log -1 --format='Building %H: %s'
git remote add origin https://github.com/TelegramMessenger/telegram-macos
again git submodule update -q --init --depth 1 --jobs 4 -- packages/Loom third-party/widget-sandbox submodules/tlottie submodules/tinyasr submodules/libprisma submodules/tg_owt submodules/tgcalls
# stage.py reads old commits of telegram-ios, so this one keeps its history.
clone() { rm -rf submodules/telegram-ios; git clone -q --filter=blob:none --no-checkout --single-branch --branch loom-macos-pin https://github.com/TelegramMessenger/Telegram-iOS.git submodules/telegram-ios; }
again clone
again git -C submodules/telegram-ios checkout -q "$T_IOS_SHA"
again git -C submodules/telegram-ios submodule update -q --init --depth 1 -- third-party/mtproto-engine third-party/td/td

if [ -n "$T_LOOM_SHA" ]; then
    again git -C packages/Loom fetch -q --depth 1 "https://github.com/$T_LOOM_REPO" "$T_LOOM_SHA"
    git -C packages/Loom checkout -q "$T_LOOM_SHA"
    git -C packages/Loom log -1 --format="Loom of $T_LOOM_REPO %H: %s"
fi
git -C packages/Loom log -1 --format='Loom %H'
df -h "$root/" | tail -1
