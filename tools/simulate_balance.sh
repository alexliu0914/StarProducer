#!/usr/bin/env bash
# 比較培訓平衡的候選方案，平行執行後產生 docs/COURSE_BALANCE_DATA.csv 與 docs/COURSE_BALANCE.md。約 1 到 2 分鐘。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
import_project
parts="$(nproc)"
work="$(mktemp -d)"
pids=()
for part in $(seq 1 "$parts"); do
	XDG_DATA_HOME="$work/user$part" "$GODOT_BIN" --headless --path "$ROOT" --script res://tools/simulate_balance.gd -- "$work/$part.csv" "$part/$parts" >"$work/$part.log" 2>&1 &
	pids+=($!)
done
for pid in "${pids[@]}"; do
	wait "$pid"
done
if grep -h "ERROR" "$work"/*.log; then
	echo "模擬發生錯誤" >&2
	exit 1
fi
{
	sed -n 's/^const COLUMNS: String = "\(.*\)"$/\1/p' "$ROOT/tools/simulate_balance.gd"
	sort "$work"/*.csv | cut -d, -f2-
} >"$ROOT/docs/COURSE_BALANCE_DATA.csv"
rm -rf "$work"
python3 "$ROOT/tools/build_balance_report.py"
