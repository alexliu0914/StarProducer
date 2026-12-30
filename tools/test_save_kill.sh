#!/usr/bin/env bash
# 反覆以 SIGKILL 終止正在存檔的程序，確認已回報成功的進度都還在。
# 接著以第 10 版的存檔與正式的升級步驟，反覆終止升級後的第一次存檔，確認每一份舊格式的原檔都還有逐位元組相同的副本。
# 用法：tools/test_save_kill.sh [每組次數，預設 12]。四組同時執行，使用獨立的存檔目錄。
# 只能證明程序被終止的情況，不包含斷電。僅支援 Linux。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
ROUNDS="${1:-12}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

lane() { # 編號 寫入的模式 檢查的模式 整組至少要出現一次的結果
	export XDG_DATA_HOME="$WORK/$1"
	mkdir -p "$XDG_DATA_HOME"
	local worker=("$GODOT_BIN" --headless --path "$ROOT" --script res://tools/save_kill_worker.gd --)
	for ((round = 1; round <= ROUNDS; round++)); do
		"${worker[@]}" "$2" >"$WORK/write-$1.log" 2>&1 &
		local pid=$!
		# 啟動約需 0.5 秒，之後在 1 秒內隨機終止。
		sleep "$(awk -v seed="$RANDOM$1" 'BEGIN { srand(seed); print 0.5 + rand() }')"
		kill -KILL "$pid" 2>/dev/null || { echo "寫入程序提前結束"; cat "$WORK/write-$1.log"; return 1; }
		wait "$pid" 2>/dev/null || true
		local status=0
		timeout 60 "${worker[@]}" "$3" >"$WORK/check-$1.log" 2>&1 || status=$?
		grep -vE '^(Godot Engine.*)?$' "$WORK/check-$1.log" || true
		[[ $status -eq 0 ]] || { echo "失敗：已確認的進度遺失"; return 1; }
		# 腳本錯誤不會讓 Godot 結束，必須另外檢查，否則從未存檔也會被當成通過。
		if grep -qE '^(SCRIPT |USER )?ERROR:' "$WORK/write-$1.log" "$WORK/check-$1.log"; then
			echo "失敗：Godot 回報錯誤"
			cat "$WORK/write-$1.log" "$WORK/check-$1.log"
			return 1
		fi
	done
	grep -qE "$4" "$WORK/check-$1.log" || { echo "失敗：整組都沒有確認過任何進度"; return 1; }
}

phase() { # 名稱 寫入的模式 檢查的模式 整組至少要出現一次的結果
	local pids=() failed=0 number
	for number in 1 2 3 4; do
		lane "$1-$number" "$2" "$3" "$4" >"$WORK/lane-$1-$number.log" 2>&1 &
		pids+=($!)
	done
	for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
	cat "$WORK"/lane-"$1"-*.log
	return "$failed"
}

import_project
failed=0
phase save write check '^已確認第 ([2-9]|[1-9][0-9]+) 週' || failed=1
echo "強制終止 $(cat "$WORK"/lane-save-*.log | grep -c '^已確認') 次，其中 $(cat "$WORK"/lane-save-*.log | grep -c RECOVERED) 次由備份或中斷的新檔恢復"
# 至少要有兩份原檔，才表示升級與保留真的執行過。
phase upgrade upgrade check_upgrade '^原檔 ([2-9]|[1-9][0-9]+) 份' || failed=1
# 沒寫完的副本不會被移除，因此每一組最後一次檢查的數量，就是終止時間點落在寫入副本途中的次數。
unfinished=0
for log in "$WORK"/lane-upgrade-*.log; do
	count="$(grep '^原檔' "$log" | tail -1 | sed -E 's/.*副本 ([0-9]+) 份/\1/')"
	unfinished=$((unfinished + ${count:-0}))
done
echo "升級途中強制終止 $(cat "$WORK"/lane-upgrade-*.log | grep -c '^原檔') 次，其中 $unfinished 次落在寫入原檔副本的途中"
exit "$failed"
