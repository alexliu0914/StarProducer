# 由其他腳本 source。所有工具都裝在專案內 .toolchain/，不改全機設定。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/tools/versions.env"

TOOLCHAIN="${STARPRODUCER_TOOLCHAIN:-$ROOT/.toolchain}"
GODOT_TAG="$GODOT_VERSION-$GODOT_STATUS"
GODOT_DIR="$TOOLCHAIN/godot-$GODOT_TAG"
GODOT_BIN="$GODOT_DIR/godot"
# 目錄內有 ._sc_ 時，Godot 會把設定與匯出範本放在 editor_data，不碰使用者家目錄。
TEMPLATES_DIR="$GODOT_DIR/editor_data/export_templates/$GODOT_VERSION.$GODOT_STATUS"

require_godot() {
	if [[ ! -x "$GODOT_BIN" ]]; then
		echo "找不到 Godot，請先執行 tools/install_godot.sh" >&2
		exit 1
	fi
}

# Godot 遇到腳本錯誤時仍可能以 0 結束，因此同時檢查結束碼與輸出。
run_godot() {
	local log status=0
	log="$(mktemp)"
	timeout "${GODOT_TIMEOUT:-300}" "$GODOT_BIN" --path "$ROOT" "$@" >"$log" 2>&1 || status=$?
	cat "$log"
	if grep -qE '^(SCRIPT |USER )?ERROR:|Parse Error|Compile Error' "$log"; then
		echo "Godot 輸出含有錯誤" >&2
		[[ $status -ne 0 ]] || status=1
	fi
	rm -f "$log"
	return "$status"
}

# 每個測試檔案各自一個程序，使用自己的 user://，否則會互相刪除存檔。任何一個失敗就回傳非零。
# 不分組，因此新增或變慢的測試不會讓剛好同組的其他檔案一起超過時間上限。
run_all_tests() {
	local workers home status=0 pids=() pid file name
	workers="$(nproc 2>/dev/null || echo 2)"
	home="$(mktemp -d)"
	for file in "$ROOT"/tests/test_*.gd; do
		name="$(basename "$file" .gd)"
		# 同時執行的數量不超過處理器核心數，否則每一個都會變慢。
		while (($(jobs -rp | wc -l) >= workers)); do sleep 0.3; done
		mkdir -p "$home/$name"
		(
			export XDG_DATA_HOME="$home/$name"
			# Windows 的 user:// 位於 APPDATA。
			if command -v cygpath >/dev/null; then APPDATA="$(cygpath -w "$home/$name")"; export APPDATA; fi
			run_godot --headless --script res://tests/run_tests.gd -- "--files=$name" >"$home/$name.log" 2>&1
		) &
		pids+=($!)
	done
	for pid in "${pids[@]}"; do wait "$pid" || status=1; done
	for file in "$home"/*.log; do
		cat "$file"
		# 逾時或中途結束的檔案沒有總結。單看輸出不容易發現，因此點名。
		grep -q '^測試 [0-9]* 項' "$file" || { echo "沒有跑完：$(basename "$file" .log)"; status=1; }
	done
	awk '/^測試 [0-9]+ 項/ { total += $2 } END { print "全部測試共", total, "項" }' "$home"/*.log
	rm -rf "$home"
	return "$status"
}

# 全新 checkout 時，主題會在字型匯入前載入而報錯，因此先暖好快取。
# 這一輪的錯誤刻意忽略，真正的錯誤會在之後經 run_godot 再次出現。
import_project() {
	"$GODOT_BIN" --path "$ROOT" --headless --import >/dev/null 2>&1 || true
}

# 把 commit 寫進遊戲，標題才能顯示。只在建置期間存在，呼叫端以 trap 清除。
BUILD_STAMP="$ROOT/data/build_info.json"
stamp_build() {
	BUILD_COMMIT="$(git -C "$ROOT" rev-parse --short=7 HEAD)"
	# 有未提交的修改或還沒加入的檔案時，commit 對不上實際的內容，匯出時都會包進去。
	if [[ -n "$(git -C "$ROOT" status --porcelain)" ]]; then
		echo "有未提交的內容，無法標示這一份是由哪個 commit 建置" >&2
		return 1
	fi
	printf '{"commit": "%s"}\n' "$BUILD_COMMIT" >"$BUILD_STAMP"
}
clear_stamp() { rm -f "$BUILD_STAMP"; }

game_version() { sed -nE 's/^config\/version="(.*)"$/\1/p' "$ROOT/project.godot"; }
