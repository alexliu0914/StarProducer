#!/usr/bin/env bash
# 產生 docs/images/p1-3f-2/ 的全部截圖與總覽。需要 Xvfb、Python 3 與 Pillow，在 Linux 以軟體繪圖執行。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
OUT="$ROOT/docs/images/p1-3f-2"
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

# 只拍這個階段改動的畫面，其他畫面見前一階段的目錄。3088×1440 是 S23 Ultra 的原始解析度。
SCREENS="08,13c,13h,13i,13j,13k"
for size in 1280x720 1920x1080 2340x1080 2400x1080 3088x1440; do
	capture "$size" "$OUT/$size" "$SCREENS"
done
capture 1280x720 "$OUT/large" "$SCREENS" --large
capture 1280x720 "$OUT/large-notch" "$SCREENS" --large --notch
capture 1280x720 "$OUT/component" x --radar
capture 1280x720 "$OUT/component-large" x --radar --large
overview() { python3 "$ROOT/tools/build_overview.py" "$@"; }
for folder in 1280x720 1920x1080 2340x1080 2400x1080 3088x1440 large large-notch; do
	overview "$OUT/$folder" "$OUT/overview-$folder.jpg" 08c 08d 08i 08g 08f 13
done
mv "$OUT/component/radar-demo.jpg" "$OUT/component-compare-and-growth.jpg"
mv "$OUT/component-large/radar-demo.jpg" "$OUT/component-compare-and-growth-large.jpg"
# 其他解析度只留總覽，原始解析度保留三張原圖。
find "$OUT/3088x1440" -name "*.jpg" ! -name "08c-*" ! -name "13c-*" ! -name "13h-*" -delete
rm -rf "$OUT"/{1920x1080,2340x1080,2400x1080,large,large-notch,component,component-large}
