#!/usr/bin/env bash
# 執行全部驗證。任何一步失敗即回傳非零。CI 與本機使用同一支腳本。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot

step() { echo; echo "== $1"; }

must_fail() { # 說明 指令...
	local label="$1"
	shift
	if "$@"; then
		echo "$label 應回傳非零，卻回傳 0" >&2
		exit 1
	fi
	echo "$label 已正確回傳非零"
}

step "匯入資源並編譯腳本"
import_project
run_godot --headless --import

step "headless 啟動"
boot_status=0
boot_log="$(run_godot --headless --quit-after 30)" || boot_status=$?
echo "$boot_log"
[[ $boot_status -eq 0 ]]
grep -q "啟動完成" <<<"$boot_log"

step "資料驗證"
run_godot --headless --script res://tools/validate_data.gd
must_fail "重複 ID 資料" run_godot --headless --script res://tools/validate_data.gd -- res://tests/fixtures/content/duplicate_id.json

step "美術需求文件"
run_godot --headless --script res://tools/build_asset_doc.gd -- --check
run_godot --headless --script res://tools/build_trait_doc.gd -- --check
run_godot --headless --script res://tools/build_course_doc.gd -- --check
python3 "$ROOT/tools/build_balance_report.py" --check

step "劇本文件"
python3 "$ROOT/tools/build_story_script.py" --check
routes="$(mktemp)"
run_godot --headless --script res://tools/story_routes.gd -- "$routes"
cmp "$routes" "$ROOT/docs/STORY_ROUTES.md"
run_godot --headless --script res://tools/negotiation_routes.gd -- "$routes"
cmp "$routes" "$ROOT/docs/NEGOTIATION_ROUTES.md"
rm -f "$routes"

step "規則與介面測試"
run_all_tests
must_fail "刻意失敗的測試" run_godot --headless --script res://tests/run_tests.gd -- --suite-dir=res://tests/fixtures/failing_suite

step "美術容量工具"
python3 -m unittest discover -s "$ROOT/tools/art/tests"
audit="$(mktemp)"
python3 "$ROOT/tools/art/audit_assets.py" --json "$audit"
python3 "$ROOT/tools/art/check_art_budget.py" --audit "$audit"
rm -f "$audit"

step "Android 測試金鑰檢查"
if command -v "${JAVA_HOME:+$JAVA_HOME/bin/}keytool" >/dev/null; then
	"$ROOT/tools/test_debug_keystore.sh"
elif [[ -n "${CI:-}" ]]; then
	echo "CI 必須有 JDK 才能檢查測試金鑰" >&2
	exit 1
else
	echo "未驗證：沒有 JDK，略過測試金鑰檢查"
fi

echo
echo "全部驗證通過"
