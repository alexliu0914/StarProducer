#!/usr/bin/env bash
# 產生 docs/images/p1-3a/ 的全部截圖與總覽。需要 Xvfb，在 Linux 以軟體繪圖執行。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
OUT="$ROOT/docs/images/p1-3a"
# 整個目錄都由這支腳本產生，先清空才不會留下過期的圖。
rm -rf "$OUT"
import_project

godot_window() { # 解析度 腳本 參數...
	local size="$1" script="$2" home
	shift 2
	# 各組使用自己的 user://，才能同時執行。
	home="$(mktemp -d)"
	XDG_DATA_HOME="$home" timeout 120 xvfb-run -a -s "-screen 0 ${size}x24" "$GODOT_BIN" --path "$ROOT" \
		--audio-driver Dummy --rendering-driver opengl3 --resolution "$size" --script "$script" -- "$@" | grep -E '\.png'
	rm -rf "$home"
}

godot_window 1280x720 res://tools/capture_screens.gd "$OUT/16x9" &
godot_window 1600x720 res://tools/capture_screens.gd "$OUT/20x9" &
# S23 Ultra 原始解析度、大字模式與模擬前鏡頭，只保留代表性的畫面以控制儲存庫大小。
for name in 03-office 07b-dialogue 09-contract; do
	godot_window 3088x1440 res://tools/capture_screens.gd "$OUT/s23-ultra-large-text" "$name" --large --notch &
done
wait
godot_window 1280x720 res://tools/capture_overview.gd "$OUT/16x9" "$OUT/overview-16x9.png"
godot_window 1280x720 res://tools/capture_overview.gd "$OUT/20x9" "$OUT/overview-20x9.png"
