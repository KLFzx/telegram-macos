#!/bin/bash
# gpui.sh <folder>: lets Loom take the planned commit of gpui, as a change of its Cargo.toml and Cargo.lock would.
# It runs after the times of the files are restored, so that Cargo sees the change.
set -euo pipefail
[ -n "$T_GPUI_SHA" ] || exit 0
cd "$1/t/packages/Loom"
files=$(git grep -lE 'github\.com/TelegramMessenger/gpui' -- 'Devkit/gpui/Cargo.toml' 'Devkit/gpui/Cargo.lock')
sed -i -E \
    -e "s|(git = \"https://github.com/)TelegramMessenger/gpui\", rev = \"[0-9a-f]+\"|\1$T_GPUI_REPO\", rev = \"$T_GPUI_SHA\"|" \
    -e "s|git\+https://github.com/TelegramMessenger/gpui\?rev=[0-9a-f]+#[0-9a-f]+|git+https://github.com/$T_GPUI_REPO?rev=$T_GPUI_SHA#$T_GPUI_SHA|" $files
if grep -nE 'github\.com/TelegramMessenger/gpui' $files | grep -v "$T_GPUI_SHA"; then echo "These lines still name the old gpui"; exit 1; fi
git diff --stat
