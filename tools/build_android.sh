#!/usr/bin/env bash
# 產生 Debug APK 到 build/android/，並檢查簽章與權限。
# 需要 JAVA_HOME，以及含 platform-tools 與 build-tools 的 ANDROID_HOME。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
: "${JAVA_HOME:?請設定 JAVA_HOME（JDK 17 以上）}"
: "${ANDROID_HOME:?請設定 ANDROID_HOME}"
BUILD_TOOLS="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS"
if [[ ! -x "$BUILD_TOOLS/apksigner" ]]; then
	echo "找不到 $BUILD_TOOLS/apksigner，請用 sdkmanager 安裝 build-tools;$ANDROID_BUILD_TOOLS" >&2
	exit 1
fi
"$ROOT/tools/install_godot.sh" android

OUT="$ROOT/build/android"
APK="$OUT/StarProducer-debug.apk"
rm -rf "$OUT"
mkdir -p "$OUT"
touch "$ROOT/build/.gdignore"

# 測試金鑰只存在 .toolchain/，重複使用才能覆蓋安裝。不用於正式發布。
# CI 以 ANDROID_DEBUG_KEYSTORE_BASE64 傳入固定金鑰，未設定時才自行產生。
KEYSTORE="$TOOLCHAIN/debug.keystore"
if [[ -n "${ANDROID_DEBUG_KEYSTORE_BASE64:-}" ]]; then
	base64 --decode <<<"$ANDROID_DEBUG_KEYSTORE_BASE64" >"$KEYSTORE.new"
	mv "$KEYSTORE.new" "$KEYSTORE"
	echo "使用固定的測試金鑰"
elif [[ ! -f "$KEYSTORE" ]]; then
	"$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KEYSTORE" -storetype PKCS12 \
		-alias androiddebugkey -storepass android -keypass android \
		-keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
	echo "已產生新的測試金鑰，這個 APK 無法覆蓋安裝其他金鑰簽出的版本"
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android

# Godot 會自行挑選 build-tools 版本。只給它看固定版本，才能確定由哪一版簽章。
PINNED_SDK="$TOOLCHAIN/android-sdk"
rm -rf "$PINNED_SDK"
mkdir -p "$PINNED_SDK/build-tools"
ln -s "$BUILD_TOOLS" "$PINNED_SDK/build-tools/$ANDROID_BUILD_TOOLS"
ln -s "$ANDROID_HOME/platform-tools" "$PINNED_SDK/platform-tools"

# Godot 只從編輯器設定讀取 SDK 路徑。此檔位於 .toolchain/，不影響使用者的編輯器。
cat >"$GODOT_DIR/editor_data/editor_settings-${GODOT_VERSION%.*}.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$PINNED_SDK"
EOF

import_project
run_godot --headless --export-debug Android "$APK"

"$BUILD_TOOLS/apksigner" verify --verbose --print-certs "$APK"
badging="$("$BUILD_TOOLS/aapt" dump badging "$APK")"
grep -E '^(package|sdkVersion|targetSdkVersion|uses-permission|application-label:|native-code)' <<<"$badging"
if grep -q "android.permission.INTERNET" <<<"$badging"; then
	echo "APK 不得要求網路權限" >&2
	exit 1
fi
(cd "$OUT" && sha256sum -- *.apk | tee SHA256SUMS.txt)
