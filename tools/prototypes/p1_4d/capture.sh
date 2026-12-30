#!/usr/bin/env bash
# 用法：tools/prototypes/p1_4d/capture.sh 輸出目錄
# 產生 P1.4D 週報版面原型的圖片：1280×720、20:9，以及大字加兩側瀏海。需要 Xvfb。圖片不加入版本庫。
source "$(dirname "${BASH_SOURCE[0]}")/../../common.sh"
require_godot
OUT="${1:?請指定輸出目錄}"
[[ -d "$ROOT/.godot/imported" ]] || import_project

capture() { # 解析度 子目錄 選項...
	local size="$1" folder="$2" home status=0
	shift 2
	home="$(mktemp -d)"
	XDG_DATA_HOME="$home" timeout 90 xvfb-run -a -s "-screen 0 ${size}x24" "$GODOT_BIN" --path "$ROOT" --audio-driver Dummy \
		--rendering-driver opengl3 --resolution "$size" --script res://tools/prototypes/p1_4d/run.gd -- "$OUT/$folder" "$@" >"$home/log" 2>&1 || status=$?
	grep -E '^(版面|完成)|ERROR' "$home/log" | sed "s/^/$folder /" || true
	rm -rf "$home"
	return "$status"
}

pids=()
capture 1280x720 1280x720 & pids+=($!)
capture 1600x720 1600x720 & pids+=($!)
capture 1280x720 large-notch --large --notch & pids+=($!)
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
exit "$status"
