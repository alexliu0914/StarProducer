#!/usr/bin/env bash
# 產生容量報告到 build/art/report/，並與基準 commit 比較。
# 用法：tools/art/size_report.sh pck [基準 commit]     PR 用。只匯出遊戲內容，不需要 Android SDK 與金鑰
#       tools/art/size_report.sh apk [基準專案目錄]    先執行 tools/build_android.sh。以相同工具建置基準的 APK
# 基準無法取得或建置時，報告標示 BASELINE UNAVAILABLE，不算失敗。發現底稿混入時回傳 1。
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"
require_godot
cd "$ROOT"

MODE="${1:?請指定 pck 或 apk}"
BASE="${2:-}"
TOOLS="$ROOT/tools/art"
OUT="$ROOT/build/art/report"
APK=build/android/StarProducer-debug.apk
# 共用工具目錄與測試金鑰。pck 模式兩邊都用目前的 Godot。apk 模式依各自的 versions.env，升級引擎時會標示 NOT COMPARABLE。
export STARPRODUCER_TOOLCHAIN="$TOOLCHAIN"
rm -rf "$OUT"
mkdir -p "$OUT"
touch "$ROOT/build/.gdignore"

WORK="$(mktemp -d)"
cleanup() {
	git worktree remove --force "$WORK/base" 2>/dev/null || true
	rm -rf "$WORK"
}
trap cleanup EXIT

export_pack() { # 專案目錄 輸出檔
	ROOT="$1" import_project
	ROOT="$1" run_godot --headless --export-pack Android "$2" >"$WORK/export.log" 2>&1 || { tail -30 "$WORK/export.log"; return 1; }
	[[ -s "$2" ]]
}

build_base() { # 失敗時由呼叫端標示沒有基準
	[[ -n "$BASE" ]] || return 1
	if [[ "$MODE" == pck ]]; then
		git worktree add --quiet --detach "$WORK/base" "$BASE" || return 1
		export_pack "$WORK/base" "$WORK/base.pck" || return 1
		python3 "$TOOLS/analyze_apk.py" "$WORK/base.pck" --commit "$(git rev-parse "$BASE")" --json "$OUT/base.json"
	else
		"$BASE/tools/build_android.sh" >"$WORK/base.log" 2>&1 || { tail -30 "$WORK/base.log"; return 1; }
		python3 "$TOOLS/analyze_apk.py" "$BASE/$APK" --commit "$(git -C "$BASE" rev-parse HEAD)" --json "$OUT/base.json"
	fi
}

case "$MODE" in
	pck)
		export_pack "$ROOT" "$WORK/head.pck"
		HEAD_FILE="$WORK/head.pck"
		;;
	apk) HEAD_FILE="$ROOT/$APK" ;;
	*) echo "未知的模式：$MODE" >&2; exit 2 ;;
esac
# PR 測試的是合併結果，HEAD_SHA 記錄 PR 分支本身的 commit。
python3 "$TOOLS/analyze_apk.py" "$HEAD_FILE" --commit "${HEAD_SHA:-$(git rev-parse HEAD)}" --json "$OUT/head.json"
python3 "$TOOLS/audit_assets.py" --json "$OUT/audit.json"
build_base || { echo "沒有可比較的基準"; rm -f "$OUT/base.json"; }

status=0
python3 "$TOOLS/generate_art_report.py" --head "$OUT/head.json" --base "$OUT/base.json" --audit "$OUT/audit.json" --output "$OUT" || status=$?
# 成品可能無法下載，因此報告也寫進執行紀錄。
if [[ -f "$OUT/report.md" ]]; then cat "$OUT/report.md"; fi
if [[ -n "${GITHUB_STEP_SUMMARY:-}" && -f "$OUT/report.md" ]]; then cat "$OUT/report.md" >>"$GITHUB_STEP_SUMMARY"; fi
exit "$status"
