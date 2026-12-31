#!/usr/bin/env bash
# 產生 Windows x86_64 測試版到 build/windows/。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
"$ROOT/tools/install_godot.sh" windows

OUT="$ROOT/build/windows"
rm -rf "$OUT"
mkdir -p "$OUT"
touch "$ROOT/build/.gdignore"

trap clear_stamp EXIT
stamp_build
import_project
run_godot --headless --export-debug Windows "$OUT/StarProducer.exe"
[[ -s "$OUT/StarProducer.exe" ]]
(cd "$OUT" && sha256sum -- *.exe | tee SHA256SUMS.txt)
