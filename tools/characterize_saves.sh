#!/usr/bin/env bash
# 記錄讀檔對凍結樣本與逐欄改壞的內容的每一項判定，用來確認重構沒有改變行為。
# 用法：tools/characterize_saves.sh <輸出檔>      在修改之前與之後各執行一次，兩份輸出必須完全相同
#       tools/characterize_saves.sh --time        只量測讀取並驗證全部樣本的時間（舊版的先升級）
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
export GODOT_TIMEOUT=3600

if [[ "${1:-}" == "--time" ]]; then
	XDG_DATA_HOME="$(mktemp -d)" run_godot --headless --script res://tools/characterize_saves.gd -- --time | grep "解碼並驗證"
	exit 0
fi
[[ $# -eq 1 ]] || { echo "用法：$0 <輸出檔>" >&2; exit 1; }
OUT="$(realpath -m "$1")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

parts=(samples $(XDG_DATA_HOME="$WORK/list" run_godot --headless --script res://tools/characterize_saves.gd -- --list | grep '^schema_'))
workers="$(nproc 2>/dev/null || echo 2)"
pids=()
for part in "${parts[@]}"; do
	while (($(jobs -rp | wc -l) >= workers)); do sleep 0.5; done
	(
		export XDG_DATA_HOME="$WORK/home-$part"
		run_godot --headless --script res://tools/characterize_saves.gd -- "$WORK/$part.txt" "--only=$part" >"$WORK/$part.log" 2>&1
	) &
	pids+=($!)
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
if [[ $status -ne 0 ]]; then
	cat "$WORK"/*.log >&2
	exit 1
fi
# 依固定的順序合併，輸出才可以直接比較。
: >"$OUT"
for part in "${parts[@]}"; do cat "$WORK/$part.txt" >>"$OUT"; done
echo "記錄 $(wc -l <"$OUT") 項判定，SHA-256 $(sha256sum "$OUT" | cut -d' ' -f1)"
