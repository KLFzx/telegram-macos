#!/bin/bash
# sources.sh <folder> <part>: the planned commit in <folder> over HTTPS with the submodules that <part> needs.
set -euo pipefail
root=$1; part=$2
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }
mkdir -p "$root" && cd "$root"
git init -q .
again git fetch -q --depth 1 "https://github.com/$T_REPO" "$T_SHA"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$T_SHA" ]
git log -1 --format='Testing %H: %s'
git remote add origin https://github.com/TelegramMessenger/telegram-macos

own=(); inner=()
case $part in
    light) own=(packages/Loom) ;;
    codecs) own=(submodules/Sparkle); inner=(third-party/td/td) ;;
    webrtc) own=(submodules/Sparkle submodules/tg_owt); inner=(third-party/td/td) ;;
    engines) own=(submodules/Sparkle); inner=(third-party/wallet-engine/wallet-engine third-party/mtproto-engine) ;;
    nova) own=(submodules/Sparkle submodules/nova submodules/tlottie submodules/tinyasr third-party/twidget third-party/widget-sandbox); inner=(third-party/mtproto-engine) ;;
    full)
        own=(packages/Loom submodules/Sparkle submodules/libprisma submodules/nova submodules/tg_owt submodules/tgcalls submodules/tinyasr submodules/tlottie third-party/twidget third-party/widget-sandbox)
        inner=(third-party/td/td third-party/wallet-engine/wallet-engine third-party/mtproto-engine) ;;
    *) echo "unknown part $part"; exit 1 ;;
esac
again git submodule update -q --init --depth 1 --jobs 4 -- "${own[@]}"
if [ "$part" = full ]; then again git submodule update -q --init --recursive --depth 1 -- tools/agent-harness; fi
if [ "$part" != light ]; then
    # The commit that the repository names is not public. INSTALL.md names this branch instead.
    ios=submodules/telegram-ios
    mkdir -p $ios
    git init -q $ios
    git -C $ios remote add origin https://github.com/TelegramMessenger/Telegram-iOS.git
    again git -C $ios fetch -q --depth 1 origin "$T_IOS_SHA"
    git -C $ios checkout -q FETCH_HEAD
    again git -C $ios submodule update -q --init --depth 1 -- "${inner[@]}"
    # The local changes of XCODE27.md, made by the maintainers' own script. Files of submodules that this part leaves out are missing.
    bash scripts/xcode27.sh apply || [ "$part" != full ]
fi
df -h "$root" | tail -1
