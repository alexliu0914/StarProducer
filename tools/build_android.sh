#!/usr/bin/env bash
# 產生 Debug APK 到 build/android/，核對身分、簽章與內容，再整理成 build/android/delivery/。
# 預設為交付用：沒有登記的固定金鑰就失敗。只在自己的電腦測試時可以設定 ANDROID_KEY=local 改用臨時金鑰，
# 這種 APK 無法覆蓋安裝正式交付的版本，也不會產生 delivery/。
# 需要 JAVA_HOME，以及含 platform-tools 與 build-tools 的 ANDROID_HOME。
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
source "$ROOT/tools/android_identity.env"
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

trap clear_stamp EXIT
stamp_build
VERSION="$(game_version)"

# 測試金鑰只存在 .toolchain/，重複使用才能覆蓋安裝。不用於正式發布。
KEYSTORE="$TOOLCHAIN/debug.keystore"
if [[ "${ANDROID_KEY:-fixed}" == local ]]; then
	"$ROOT/tools/debug_keystore.sh" "$KEYSTORE"
else
	ANDROID_CERT_SHA256="$ANDROID_CERT_SHA256" "$ROOT/tools/debug_keystore.sh" "$KEYSTORE"
fi
unset ANDROID_DEBUG_KEYSTORE_BASE64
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

certs="$("$BUILD_TOOLS/apksigner" verify --verbose --print-certs "$APK")"
badging="$("$BUILD_TOOLS/aapt" dump badging "$APK")"
grep -E 'Verified using|certificate SHA-256|Number of signers' <<<"$certs"
grep -E '^(package|sdkVersion|targetSdkVersion|uses-permission|application-label:|native-code)' <<<"$badging"
code="$(sed -nE "s/^package:.* versionCode='([0-9]+)'.*/\1/p" <<<"$badging")"
# 臨時金鑰只和自己比較，其他項目仍然全部核對。
cert="$ANDROID_CERT_SHA256"
if [[ "${ANDROID_KEY:-fixed}" == local ]]; then cert="$(sed -nE 's/.*certificate SHA-256 digest: //p' <<<"$certs")"; fi
# versionCode 與版本的換算由 test_build_info.gd 核對，這裡確認匯出的結果就是設定的數字。
python3 "$ROOT/tools/art/check_apk.py" "$APK" --badging <(cat <<<"$badging") --certs <(cat <<<"$certs") \
	--application-id "$ANDROID_APPLICATION_ID" --version-name "$VERSION" --cert-sha256 "$cert" --commit "$BUILD_COMMIT" \
	--version-code "$(sed -nE 's/^version\/code=([0-9]+)$/\1/p' "$ROOT/export_presets.cfg")"
(cd "$OUT" && sha256sum -- *.apk | tee SHA256SUMS.txt)

if [[ "${ANDROID_KEY:-fixed}" == local ]]; then
	echo "這是以臨時金鑰簽章的 APK，不可交付"
	exit 0
fi
# 交付給試玩者的內容。檔名含版本與 commit，不會和別的建置混淆。
DELIVERY="$OUT/delivery"
NAME="StarProducer-$VERSION-$BUILD_COMMIT.apk"
mkdir "$DELIVERY"
cp "$APK" "$DELIVERY/$NAME"
cp "$ROOT/docs/TRIAL_GUIDE.md" "$DELIVERY/試玩說明與驗收表.md"
(cd "$DELIVERY" && sha256sum -- "$NAME" >SHA256SUMS.txt)
cat >"$DELIVERY/BUILD_INFO.txt" <<EOF
applicationId  $ANDROID_APPLICATION_ID
versionName    $VERSION
versionCode    $code
commit         $(git -C "$ROOT" rev-parse HEAD)
憑證 SHA-256   $ANDROID_CERT_SHA256
APK SHA-256    $(cut -d' ' -f1 "$DELIVERY/SHA256SUMS.txt")
APK 大小       $(stat -c %s "$APK") 位元組
EOF
cat "$DELIVERY/BUILD_INFO.txt"
