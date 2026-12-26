#!/usr/bin/env bash
# 在 Windows 的 Git Bash 下載固定版本的 Godot，執行與 Linux 相同的測試。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
cd "$ROOT"
directory="$(mktemp -d)"
trap 'rm -rf "$directory"' EXIT
archive="Godot_v${GODOT_TAG}_win64.exe.zip"
curl -fsSL --retry 3 -o "$directory/godot.zip" "https://github.com/godotengine/godot-builds/releases/download/$GODOT_TAG/$archive"
echo "$GODOT_WINDOWS_SHA512 *$directory/godot.zip" | sha512sum --check --quiet
# Git Bash 沒有 unzip，Windows 內建的 tar.exe 可以解壓縮 zip。
"$(cygpath -u "$SYSTEMROOT")/System32/tar.exe" -xf "$(cygpath -w "$directory/godot.zip")" -C "$(cygpath -w "$directory")"
# 下載完成後才關閉路徑轉換，避免 Git Bash 改寫 res:// 等參數。curl 需要轉換 /tmp。
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
GODOT_BIN="$directory/Godot_v${GODOT_TAG}_win64_console.exe"
# run_godot 會以 ROOT 指定專案，改用相對路徑以免格式不符。
ROOT=.

import_project
run_godot --headless --import
run_godot --headless --script res://tools/validate_data.gd
run_godot --headless --script res://tests/run_tests.gd
