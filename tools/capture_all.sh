#!/usr/bin/env bash
# 產生 docs/images/p1-3b/ 的全部截圖、總覽與美術檢查圖。需要 Xvfb、Python 3 與 Pillow，在 Linux 以軟體繪圖執行。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
OUT="$ROOT/docs/images/p1-3b"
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
capture 3088x1440 "$OUT/3088x1440" --main &
wait
python3 "$ROOT/tools/art/build_review_sheets.py"
