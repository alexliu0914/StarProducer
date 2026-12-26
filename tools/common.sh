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

# 全新 checkout 時，主題會在字型匯入前載入而報錯，因此先暖好快取。
# 這一輪的錯誤刻意忽略，真正的錯誤會在之後經 run_godot 再次出現。
import_project() {
	"$GODOT_BIN" --path "$ROOT" --headless --import >/dev/null 2>&1 || true
}
