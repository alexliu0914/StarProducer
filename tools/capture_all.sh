#!/usr/bin/env bash
# 產生 docs/images/p1-3e-2/ 的全部截圖與總覽。需要 Xvfb、Python 3 與 Pillow，在 Linux 以軟體繪圖執行。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
OUT="$ROOT/docs/images/p1-3e-2"
# 整個目錄都由這支腳本產生，先清空才不會留下過期的圖。
rm -rf "$OUT"
import_project

capture() { # 解析度 輸出目錄 選項...
	local size="$1" home
	shift
	# 各組使用自己的 user://，才能同時執行。
	home="$(mktemp -d)"
	XDG_DATA_HOME="$home" timeout 180 xvfb-run -a -s "-screen 0 ${size}x24" "$GODOT_BIN" --path "$ROOT" \
		--audio-driver Dummy --rendering-driver opengl3 --resolution "$size" --script res://tools/capture_screens.gd -- "$@" --jpg | grep -E '\.jpg'
	rm -rf "$home"
}

capture 1280x720 "$OUT/1280x720" &
capture 2400x1080 "$OUT/2400x1080" --main &
wait
capture 1280x720 "$OUT/large" --large &
wait
overview() { python3 "$ROOT/tools/build_overview.py" "$@"; }
overview "$OUT/1280x720" "$OUT/overview-preparation.jpg" 03 04 05 06
overview "$OUT/1280x720" "$OUT/overview-dialogue.jpg" 07 09
overview "$OUT/1280x720" "$OUT/overview-notes.jpg" 08
overview "$OUT/1280x720" "$OUT/overview-signing.jpg" 10 11 12 13 14
overview "$OUT/large" "$OUT/overview-large-text.jpg" 03c 07d 07g 07h 08f 08g 08h
overview "$OUT/2400x1080" "$OUT/overview-2400x1080.jpg"
# 大字模式只留總覽。
rm -rf "$OUT/large"
