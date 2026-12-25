#!/usr/bin/env bash
# 用法：tools/install_godot.sh [android] [windows]
# 安裝固定版本的 Godot，並視參數只解出需要的匯出範本。可重複執行。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

BASE_URL="https://github.com/godotengine/godot-builds/releases/download/$GODOT_TAG"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

fetch() { # 檔名 SHA512 輸出路徑
	curl -fsSL --retry 3 -o "$3" "$BASE_URL/$1"
	echo "$2  $3" | sha512sum --check --quiet
}

if [[ ! -x "$GODOT_BIN" ]]; then
	fetch "Godot_v${GODOT_TAG}_linux.x86_64.zip" "$GODOT_LINUX_SHA512" "$TMP_DIR/godot.zip"
	unzip -q "$TMP_DIR/godot.zip" -d "$TMP_DIR"
	mkdir -p "$GODOT_DIR"
	touch "$GODOT_DIR/._sc_"
	mv "$TMP_DIR/Godot_v${GODOT_TAG}_linux.x86_64" "$GODOT_BIN"
fi

wanted=()
for platform in "$@"; do
	case "$platform" in
		android) files=(android_debug.apk) ;;
		windows) files=(windows_debug_x86_64.exe windows_debug_x86_64_console.exe) ;;
		*) echo "未知平台：$platform（可用 android、windows）" >&2; exit 2 ;;
	esac
	for file in "${files[@]}"; do
		[[ -f "$TEMPLATES_DIR/$file" ]] || wanted+=("templates/$file")
	done
done

if [[ ${#wanted[@]} -gt 0 ]]; then
	archive="${GODOT_TEMPLATES_ARCHIVE:-$TMP_DIR/templates.tpz}"
	if [[ -n "${GODOT_TEMPLATES_ARCHIVE:-}" ]]; then
		echo "$GODOT_TEMPLATES_SHA512  $archive" | sha512sum --check --quiet
	else
		fetch "Godot_v${GODOT_TAG}_export_templates.tpz" "$GODOT_TEMPLATES_SHA512" "$archive"
	fi
	mkdir -p "$TEMPLATES_DIR"
	unzip -q -o -j "$archive" templates/version.txt "${wanted[@]}" -d "$TEMPLATES_DIR"
fi

"$GODOT_BIN" --version
