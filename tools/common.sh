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

# 把測試分成幾組同時執行，每組使用自己的 user://，否則會互相刪除存檔。任何一組失敗就回傳非零。
run_all_tests() {
	local shards=6 workers home status=0 pids=() pid shard
	workers="$(nproc 2>/dev/null || echo 2)"
	home="$(mktemp -d)"
	for ((shard = 1; shard <= shards; shard++)); do
		# 同時執行的數量不超過處理器核心數，否則每一組都會變慢而超過時間上限。
		while (($(jobs -rp | wc -l) >= workers)); do sleep 0.3; done
		mkdir -p "$home/$shard"
		(
			export XDG_DATA_HOME="$home/$shard"
			# Windows 的 user:// 位於 APPDATA。
			if command -v cygpath >/dev/null; then APPDATA="$(cygpath -w "$home/$shard")"; export APPDATA; fi
			run_godot --headless --script res://tests/run_tests.gd -- "--shard=$shard/$shards" >"$home/$shard.log" 2>&1
		) &
		pids+=($!)
	done
	for pid in "${pids[@]}"; do wait "$pid" || status=1; done
	cat "$home"/*.log
	awk '/^測試 [0-9]+ 項/ { total += $2 } END { print "全部測試共", total, "項" }' "$home"/*.log
	rm -rf "$home"
	return "$status"
}

# 全新 checkout 時，主題會在字型匯入前載入而報錯，因此先暖好快取。
# 這一輪的錯誤刻意忽略，真正的錯誤會在之後經 run_godot 再次出現。
import_project() {
	"$GODOT_BIN" --path "$ROOT" --headless --import >/dev/null 2>&1 || true
}
