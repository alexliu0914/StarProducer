#!/usr/bin/env bash
# 反覆以 SIGKILL 終止正在存檔的程序，確認已回報成功的進度都還在。
# 用法：tools/test_save_kill.sh [每組次數，預設 12]。四組同時執行，使用獨立的存檔目錄。
# 只能證明程序被終止的情況，不包含斷電。僅支援 Linux。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
ROUNDS="${1:-12}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

lane() { # 編號
	export XDG_DATA_HOME="$WORK/$1"
	mkdir -p "$XDG_DATA_HOME"
	local worker=("$GODOT_BIN" --headless --path "$ROOT" --script res://tools/save_kill_worker.gd --)
	for ((round = 1; round <= ROUNDS; round++)); do
		"${worker[@]}" write >"$WORK/write-$1.log" 2>&1 &
		local pid=$!
		# 啟動約需 0.5 秒，之後在 1 秒內隨機終止。
		sleep "$(awk -v seed="$RANDOM$1" 'BEGIN { srand(seed); print 0.5 + rand() }')"
		kill -KILL "$pid" 2>/dev/null || { echo "寫入程序提前結束"; cat "$WORK/write-$1.log"; return 1; }
		wait "$pid" 2>/dev/null || true
		local status=0
		timeout 60 "${worker[@]}" check >"$WORK/check-$1.log" 2>&1 || status=$?
		grep -vE '^(Godot Engine.*)?$' "$WORK/check-$1.log" || true
		[[ $status -eq 0 ]] || { echo "失敗：已確認的進度遺失"; return 1; }
		# 腳本錯誤不會讓 Godot 結束，必須另外檢查，否則從未存檔也會被當成通過。
		if grep -qE '^(SCRIPT |USER )?ERROR:' "$WORK/write-$1.log" "$WORK/check-$1.log"; then
			echo "失敗：Godot 回報錯誤"
			cat "$WORK/write-$1.log" "$WORK/check-$1.log"
			return 1
		fi
	done
	grep -qE '^已確認第 ([2-9]|[1-9][0-9]+) 週' "$WORK/check-$1.log" || { echo "失敗：整組都沒有確認過任何進度"; return 1; }
}

import_project
pids=()
for number in 1 2 3 4; do
	lane "$number" >"$WORK/lane-$number.log" 2>&1 &
	pids+=($!)
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
cat "$WORK"/lane-*.log
echo "強制終止 $(cat "$WORK"/lane-*.log | grep -c '^已確認') 次，其中 $(cat "$WORK"/lane-*.log | grep -c RECOVERED) 次由備份或中斷的新檔恢復"
exit "$failed"
