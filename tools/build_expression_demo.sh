#!/usr/bin/env bash
# 組出並匯出表情展示原型。與正式遊戲分開的專案、分開的 Application ID，結果在 build/expression_demo/。
# 用法：tools/build_expression_demo.sh 美術分支解出的目錄 [pck|apk]
#   pck 只匯出內容並核對圖片，不需要 Android SDK。apk 另外需要 JAVA_HOME 與含 build-tools 的 ANDROID_HOME，做法與 build_android.sh 相同。
# 需要 Python 的 Pillow 與 numpy（tools/art/requirements.txt）。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_godot
ARCHIVE="${1:?請指定美術分支解出的目錄}"
MODE="${2:-pck}"
OUT="$ROOT/build/expression_demo"
PROJECT="$OUT/project"
PACKAGE="$OUT/StarProducer-expression-demo-debug.$MODE"
APPLICATION=com.starproducer.expressiondemo
[[ "$MODE" == pck || "$MODE" == apk ]] || { echo "第二個參數只能是 pck 或 apk" >&2; exit 1; }

mkdir -p "$OUT"
touch "$ROOT/build/.gdignore"
rm -f "$OUT"/StarProducer-expression-demo-debug.* "$OUT/SHA256SUMS.txt"
python3 "$ROOT/tools/art/build_expression_demo.py" --archive "$ARCHIVE" --output "$PROJECT"

if [[ "$MODE" == apk ]]; then
	: "${JAVA_HOME:?請設定 JAVA_HOME（JDK 17 以上）}"
	: "${ANDROID_HOME:?請設定 ANDROID_HOME}"
	BUILD_TOOLS="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS"
	[[ -x "$BUILD_TOOLS/apksigner" ]] || { echo "找不到 $BUILD_TOOLS/apksigner" >&2; exit 1; }
	"$ROOT/tools/install_godot.sh" android
	# 與遊戲使用同一把測試金鑰。Application ID 不同，因此不會互相覆蓋。
	KEYSTORE="$TOOLCHAIN/debug.keystore"
	"$ROOT/tools/debug_keystore.sh" "$KEYSTORE"
	unset ANDROID_DEBUG_KEYSTORE_BASE64
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEYSTORE" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
	PINNED_SDK="$TOOLCHAIN/android-sdk"
	rm -rf "$PINNED_SDK"
	mkdir -p "$PINNED_SDK/build-tools"
	ln -s "$BUILD_TOOLS" "$PINNED_SDK/build-tools/$ANDROID_BUILD_TOOLS"
	ln -s "$ANDROID_HOME/platform-tools" "$PINNED_SDK/platform-tools"
	cat >"$GODOT_DIR/editor_data/editor_settings-${GODOT_VERSION%.*}.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$PINNED_SDK"
EOF
fi

ROOT="$PROJECT" import_project
ROOT="$PROJECT" run_godot --headless --import
if [[ "$MODE" == pck ]]; then
	ROOT="$PROJECT" run_godot --headless --export-pack Android "$PACKAGE"
else
	ROOT="$PROJECT" run_godot --headless --export-debug Android "$PACKAGE"
	"$BUILD_TOOLS/apksigner" verify --verbose --print-certs "$PACKAGE"
	badging="$("$BUILD_TOOLS/aapt" dump badging "$PACKAGE")"
	grep -E '^(package|sdkVersion|targetSdkVersion|uses-permission|application-label:|native-code)' <<<"$badging"
	grep -q "^package: name='$APPLICATION' " <<<"$badging" || { echo "Application ID 必須是 $APPLICATION，否則會覆蓋其他程式" >&2; exit 1; }
	if grep -qE "android.permission.(INTERNET|ACCESS_NETWORK_STATE|READ_|WRITE_|MANAGE_)" <<<"$badging"; then
		echo "展示 APK 不得要求網路或儲存空間權限" >&2
		exit 1
	fi
fi
[[ -s "$PACKAGE" ]]
python3 "$ROOT/tools/art/build_expression_demo.py" --check-package "$PACKAGE"
(cd "$OUT" && sha256sum -- "$(basename "$PACKAGE")" | tee SHA256SUMS.txt && du -k -- "$(basename "$PACKAGE")")
