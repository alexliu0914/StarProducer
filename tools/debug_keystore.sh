#!/usr/bin/env bash
# 準備 Android 測試金鑰。用法：tools/debug_keystore.sh <金鑰路徑>
# 有 ANDROID_DEBUG_KEYSTORE_BASE64 時改用它，否則沿用既有金鑰，沒有才產生。
# 設定 ANDROID_CERT_SHA256 時為交付模式：沒有固定金鑰，或憑證指紋不同就失敗，絕不改用臨時金鑰。
# 新金鑰先放在暫存目錄，全部檢查通過才替換。任何失敗都不動既有金鑰。
set -euo pipefail

KEYSTORE="${1:?請指定金鑰路徑}"
KEYTOOL="${JAVA_HOME:+$JAVA_HOME/bin/}keytool"
ALIAS=androiddebugkey
PASSWORD=android

# 從環境移除，避免傳給後續程式。
secret="${ANDROID_DEBUG_KEYSTORE_BASE64:-}"
unset ANDROID_DEBUG_KEYSTORE_BASE64

expected="${ANDROID_CERT_SHA256:-}"

fail() {
	echo "測試金鑰無效：$1。既有金鑰未變更" >&2
	exit 1
}

# 固定英文輸出才能比對。不顯示 keytool 的訊息，只回報自己的判斷。
keytool_quiet() {
	"$KEYTOOL" -J-Duser.language=en "$@" 2>/dev/null </dev/null
}

need_keytool() {
	command -v "$KEYTOOL" >/dev/null || { echo "找不到可用的 keytool，請安裝 JDK 17 以上" >&2; exit 1; }
}

# 由 keytool 的列表取出憑證指紋，改成和 apksigner 相同的寫法。
check_fingerprint() {
	local found
	[[ -n "$expected" ]] || return 0
	found="$(sed -nE 's/^Certificate fingerprint \(SHA-256\): //p' <<<"$1" | tr -d ':' | tr '[:upper:]' '[:lower:]')"
	[[ "$found" == "$expected" ]] || fail "憑證指紋與登記的不同，簽出的 APK 無法覆蓋安裝"
}

if [[ -z "$secret" && ! -f "$KEYSTORE" && -n "$expected" ]]; then
	fail "交付用的 APK 需要固定的測試金鑰，沒有 ANDROID_DEBUG_KEYSTORE_BASE64 也沒有既有金鑰"
fi
if [[ -z "$secret" && -f "$KEYSTORE" ]]; then
	if [[ -n "$expected" ]]; then
		need_keytool
		kept="$(keytool_quiet -list -keystore "$KEYSTORE" -storepass "$PASSWORD" -alias "$ALIAS")" || fail "無法讀取 Keystore，或密碼不符"
		check_fingerprint "$kept"
	fi
	echo "沿用既有的測試金鑰"
	exit 0
fi
need_keytool

# 與目標同一個檔案系統，mv 才是單一步驟的替換。
workdir="$(mktemp -d "$(dirname "$KEYSTORE")/keystore.XXXXXX")"
trap 'rm -rf "$workdir"' EXIT
# 收到訊號時改走正常結束，才會執行上面的清理。
trap 'exit 1' HUP INT TERM
candidate="$workdir/candidate.keystore"

if [[ -n "$secret" ]]; then
	base64 --decode <<<"$secret" >"$candidate" 2>/dev/null || fail "不是正確的 Base64"
	message="使用固定的測試金鑰"
else
	keytool_quiet -genkeypair -keystore "$candidate" -storetype PKCS12 \
		-alias "$ALIAS" -storepass "$PASSWORD" -keypass "$PASSWORD" \
		-keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" \
		|| fail "無法產生"
	message="已產生新的測試金鑰，這個 APK 無法覆蓋安裝其他金鑰簽出的版本"
fi

# 指定 PKCS12 可擋下 apksigner 讀不到的 JCEKS。JDK 仍會相容讀取 JKS。
store=(-keystore "$candidate" -storetype PKCS12 -storepass "$PASSWORD")
keytool_quiet -list "${store[@]}" >/dev/null || fail "無法讀取 Keystore，或密碼不符"
entry="$(keytool_quiet -list "${store[@]}" -alias "$ALIAS")" || fail "找不到別名 $ALIAS"
grep -q "PrivateKeyEntry" <<<"$entry" || fail "別名 $ALIAS 沒有私鑰"
check_fingerprint "$entry"
# 以私鑰簽出憑證請求，再用憑證的公鑰驗章，證明私鑰可用且與憑證成對。
keytool_quiet -certreq "${store[@]}" -keypass "$PASSWORD" -alias "$ALIAS" -file "$workdir/request" >/dev/null \
	|| fail "私鑰無法簽章"
request="$(keytool_quiet -printcertreq -file "$workdir/request")" || fail "私鑰與憑證不成對"
grep -qE "Public Key: [0-9]+-bit (RSA|EC) " <<<"$request" || fail "APK 簽章只支援 RSA 或 EC 金鑰"

chmod 600 "$candidate"
mv "$candidate" "$KEYSTORE"
echo "$message"
