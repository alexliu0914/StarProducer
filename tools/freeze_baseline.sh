#!/usr/bin/env bash
# 由重構前的正式程式凍結對照基準。說明見 docs/BASELINE.md。
#   tools/freeze_baseline.sh           第一次凍結，已經有結果時拒絕
#   tools/freeze_baseline.sh --check   重新計算並比較，不寫入檔案
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
cd "$ROOT"

baseline=e5a391d10fcb05bb8c9b0c783ddaad1aacf72f50
formal=(src data scenes project.godot)
# 正式程式與資料必須和基準的提交相同，包含沒有加入版本庫的檔案。遊戲內的工具另外以指紋再檢查一次。
if ! git cat-file -e "$baseline^{commit}" 2>/dev/null; then
	echo "找不到基準提交 $baseline，請先取得完整歷史" >&2
	exit 1
fi
if ! git diff --quiet "$baseline" -- "${formal[@]}" || [[ -n "$(git ls-files --others "${formal[@]}")" ]]; then
	echo "正式程式或資料與基準 $baseline 不同，不可產生對照基準" >&2
	exit 1
fi
if [[ "${1:-}" != "--check" ]]; then
	# 指令失敗時也要停止，因此先存成變數。
	dirty="$(git status --porcelain -- "${formal[@]}" tests/support tests/fixtures/saves tests/fixtures/golden tools)"
	if [[ -n "$dirty" ]]; then
		printf '產生工具、樣本與正式程式必須先提交，才能記錄來源：\n%s\n' "$dirty" >&2
		exit 1
	fi
fi
XDG_DATA_HOME="$(mktemp -d)"
export XDG_DATA_HOME
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
GODOT_TIMEOUT=600 run_godot --headless --script res://tools/freeze_baseline.gd -- "$@" "--commit=$(git rev-parse HEAD)"
