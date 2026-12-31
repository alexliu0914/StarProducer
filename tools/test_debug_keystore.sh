#!/usr/bin/env bash
# 測試 tools/debug_keystore.sh。每個情境有自己的目錄並同時執行。
# 失敗的情境都要確認既有金鑰不變、沒有殘留檔案。
# 輸出必須與期望訊息完全相同，因此任何 Secret 或金鑰內容外洩都會失敗。
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/debug_keystore.sh"
KEYTOOL="${JAVA_HOME:+$JAVA_HOME/bin/}keytool"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/samples" "$WORK/logs"

make_key() { # 檔名 別名 密碼 [其他 keytool 參數]
	"$KEYTOOL" -genkeypair -keystore "$WORK/samples/$1" -alias "$2" -storepass "$3" \
		-dname "CN=Test" -validity 100 "${@:4}" >/dev/null 2>&1
}

encode() { base64 -w0 "$WORK/samples/$1"; }

# 目錄內所有檔名與內容雜湊。
snapshot() { (cd "$1" && find . | sort && find . -type f -exec sha256sum {} + | sort); }

# 情境 期望原因 Secret：必須失敗，且有無既有金鑰都不留下痕跡。
rejects() {
	local dir output before
	for existing in yes no; do
		dir="$WORK/$1-$existing"
		mkdir "$dir"
		[[ $existing == no ]] || cp "$WORK/samples/old" "$dir/debug.keystore"
		before="$(snapshot "$dir")"
		if output="$(ANDROID_DEBUG_KEYSTORE_BASE64="$3" "$SCRIPT" "$dir/debug.keystore" 2>&1)"; then
			echo "應該失敗卻成功"
			return 1
		fi
		[[ "$output" == "測試金鑰無效：$2。既有金鑰未變更" ]] || { echo "預期原因「$2」，實際「$output」"; return 1; }
		[[ "$(snapshot "$dir")" == "$before" ]] \
			|| { echo "既有金鑰改變或留下暫存檔"; return 1; }
	done
}

# 情境 期望訊息 Secret 既有金鑰樣本或空字串 期望結果樣本或空字串：必須成功。
accepts() {
	local dir="$WORK/$1" output
	mkdir "$dir"
	[[ -z "$4" ]] || cp "$WORK/samples/$4" "$dir/debug.keystore"
	output="$(ANDROID_DEBUG_KEYSTORE_BASE64="$3" "$SCRIPT" "$dir/debug.keystore" 2>&1)" \
		|| { echo "應該成功卻失敗：$output"; return 1; }
	[[ "$output" == "$2" ]] || { echo "預期「$2」，實際「$output」"; return 1; }
	[[ "$(ls -A "$dir")" == debug.keystore ]] || { echo "留下暫存檔"; return 1; }
	[[ -z "$5" ]] || cmp "$WORK/samples/$5" "$dir/debug.keystore" || return 1
	"$KEYTOOL" -J-Duser.language=en -list -keystore "$dir/debug.keystore" -storepass android \
		-alias androiddebugkey 2>/dev/null | grep -q PrivateKeyEntry || { echo "結果不是可用的金鑰"; return 1; }
}

# 交付模式：指定預期指紋。情境 期望訊息 Secret 既有金鑰樣本或空字串 預期指紋 是否成功。失敗時不留下痕跡，也不顯示指紋以外的內容。
delivers() {
	local dir="$WORK/$1" output before status=0
	mkdir "$dir"
	[[ -z "$4" ]] || cp "$WORK/samples/$4" "$dir/debug.keystore"
	before="$(snapshot "$dir")"
	output="$(ANDROID_CERT_SHA256="$5" ANDROID_DEBUG_KEYSTORE_BASE64="$3" "$SCRIPT" "$dir/debug.keystore" 2>&1)" || status=1
	[[ "$output" == "$2" ]] || { echo "預期「$2」，實際「$output」"; return 1; }
	[[ "$status" == "$6" ]] || { echo "結束碼 $status"; return 1; }
	[[ "$status" == 0 || "$(snapshot "$dir")" == "$before" ]] || { echo "既有金鑰改變或留下檔案"; return 1; }
}

# 找不到 keytool 時說明真正的原因，不可誤說成金鑰不對。
no_keytool() {
	local dir="$WORK/no-keytool" output
	mkdir "$dir"
	cp "$WORK/samples/valid" "$dir/debug.keystore"
	if output="$(JAVA_HOME="$WORK/no-jdk" ANDROID_CERT_SHA256="$1" "$SCRIPT" "$dir/debug.keystore" 2>&1)"; then echo "應該失敗"; return 1; fi
	[[ "$output" == "找不到可用的 keytool，請安裝 JDK 17 以上" ]] || { echo "實際「$output」"; return 1; }
}

fingerprint() {
	"$KEYTOOL" -exportcert -keystore "$WORK/samples/$1" -storepass android -alias androiddebugkey 2>/dev/null | sha256sum | cut -d" " -f1
}

# 檢查途中收到訊號：既有金鑰不變，暫存目錄也要清掉。以會停住的假 keytool 固定中斷時機。
interrupted() {
	local dir="$WORK/interrupted" fake="$WORK/fake-jdk" before pid
	mkdir -p "$dir" "$fake/bin"
	# 只在查詢別名時停住，該步驟的輸出由 $(...) 擷取，與按 Ctrl+C 或關閉終端機時最容易殘留的時機相同。
	printf '#!/bin/sh\ncase "$*" in *-alias*) echo $$ >"%s/started"; exec sleep 5 ;; esac\n' "$fake" >"$fake/bin/keytool"
	chmod +x "$fake/bin/keytool"
	cp "$WORK/samples/old" "$dir/debug.keystore"
	before="$(snapshot "$dir")"
	JAVA_HOME="$fake" ANDROID_DEBUG_KEYSTORE_BASE64="$(encode valid)" "$SCRIPT" "$dir/debug.keystore" &
	pid=$!
	for _ in {1..100}; do
		[[ ! -s "$fake/started" ]] || break
		sleep 0.1
	done
	[[ -s "$fake/started" ]] || { echo "沒有進入檢查階段"; return 1; }
	kill -HUP "$pid" "$(cat "$fake/started")"
	if wait "$pid"; then echo "中斷後不應回傳成功"; return 1; fi
	[[ "$(snapshot "$dir")" == "$before" ]] || { echo "既有金鑰改變或留下暫存檔"; return 1; }
}

pids=()
make_key old androiddebugkey android -keyalg RSA & pids+=($!)
make_key valid androiddebugkey android -keyalg RSA & pids+=($!)
make_key ec androiddebugkey android -keyalg EC & pids+=($!)
make_key ed25519 androiddebugkey android -keyalg Ed25519 & pids+=($!)
make_key pss androiddebugkey android -keyalg RSASSA-PSS -keysize 2048 & pids+=($!)
make_key jceks androiddebugkey android -keyalg RSA -storetype JCEKS & pids+=($!)
make_key password androiddebugkey different -keyalg RSA & pids+=($!)
make_key alias someoneelse android -keyalg RSA & pids+=($!)
make_key keypass androiddebugkey android -keyalg RSA -storetype JKS -keypass different & pids+=($!)
for pid in "${pids[@]}"; do wait "$pid"; done
"$KEYTOOL" -exportcert -keystore "$WORK/samples/valid" -storepass android \
	-alias androiddebugkey -file "$WORK/samples/cert.der" >/dev/null 2>&1
"$KEYTOOL" -importcert -noprompt -keystore "$WORK/samples/certonly" -storepass android \
	-alias androiddebugkey -file "$WORK/samples/cert.der" >/dev/null 2>&1
# keytool 無法做出私鑰與憑證不成對的金鑰，改用一段 Java 組合。
cat >"$WORK/Mismatch.java" <<'JAVA'
import java.io.*;
import java.security.*;
import java.security.cert.Certificate;

class Mismatch {
	static KeyStore load(String path) throws Exception {
		return KeyStore.getInstance(new File(path), "android".toCharArray());
	}
	public static void main(String[] paths) throws Exception {
		char[] password = "android".toCharArray();
		KeyStore store = load(paths[0]);
		Key key = store.getKey("androiddebugkey", password);
		Certificate other = load(paths[1]).getCertificate("androiddebugkey");
		store.setKeyEntry("androiddebugkey", key, password, new Certificate[] {other});
		try (OutputStream out = new FileOutputStream(paths[2])) {
			store.store(out, password);
		}
	}
}
JAVA
"${KEYTOOL%keytool}java" "$WORK/Mismatch.java" "$WORK/samples/old" "$WORK/samples/valid" "$WORK/samples/mismatch" 2>/dev/null
printf 'not a keystore' >"$WORK/samples/garbage"
head -c 900 "$WORK/samples/valid" >"$WORK/samples/truncated"

names=()
pids=()
run() { # 說明 函式 情境...
	names+=("$1")
	"${@:2}" >"$WORK/logs/${#names[@]}" 2>&1 &
	pids+=($!)
}
run "無效 Base64" rejects base64 "不是正確的 Base64" '!!notbase64'
run "有效 Base64 但無效 Keystore" rejects garbage "無法讀取 Keystore，或密碼不符" "$(encode garbage)"
run "截斷的 Keystore" rejects truncated "無法讀取 Keystore，或密碼不符" "$(encode truncated)"
run "只有空白的 Secret" rejects blank "無法讀取 Keystore，或密碼不符" $'\n'
run "錯誤密碼" rejects password "無法讀取 Keystore，或密碼不符" "$(encode password)"
run "錯誤別名" rejects alias "找不到別名 androiddebugkey" "$(encode alias)"
run "只有憑證沒有私鑰" rejects certonly "別名 androiddebugkey 沒有私鑰" "$(encode certonly)"
run "私鑰密碼不同而無法簽章" rejects keypass "私鑰無法簽章" "$(encode keypass)"
run "私鑰與憑證不成對" rejects mismatch "私鑰與憑證不成對" "$(encode mismatch)"
run "APK 不支援的 RSASSA-PSS" rejects pss "APK 簽章只支援 RSA 或 EC 金鑰" "$(encode pss)"
run "apksigner 讀不到的 JCEKS 格式" rejects jceks "無法讀取 Keystore，或密碼不符" "$(encode jceks)"
run "APK 不支援的演算法" rejects ed25519 "APK 簽章只支援 RSA 或 EC 金鑰" "$(encode ed25519)"
run "檢查途中被中斷" interrupted
run "有效金鑰取代既有金鑰" accepts replace "使用固定的測試金鑰" "$(encode valid)" old valid
run "有效金鑰首次安裝" accepts install "使用固定的測試金鑰" "$(encode valid)" "" valid
run "有效的 EC 金鑰" accepts ec-key "使用固定的測試金鑰" "$(encode ec)" old ec
run "沒有 Secret 時沿用既有金鑰" accepts keep "沿用既有的測試金鑰" "" old old
run "沒有 Secret 也沒有金鑰時產生" accepts generate "已產生新的測試金鑰，這個 APK 無法覆蓋安裝其他金鑰簽出的版本" "" "" ""

MISSING="測試金鑰無效：交付用的 APK 需要固定的測試金鑰，沒有 ANDROID_DEBUG_KEYSTORE_BASE64 也沒有既有金鑰。既有金鑰未變更"
OTHER="測試金鑰無效：憑證指紋與登記的不同，簽出的 APK 無法覆蓋安裝。既有金鑰未變更"
run "交付：沒有固定金鑰時失敗，不產生臨時金鑰" delivers strict-missing "$MISSING" "" "" "$(fingerprint valid)" 1
run "交付：固定金鑰相符" delivers strict-valid "使用固定的測試金鑰" "$(encode valid)" "" "$(fingerprint valid)" 0
run "交付：Secret 是別的金鑰" delivers strict-other "$OTHER" "$(encode old)" valid "$(fingerprint valid)" 1
run "交付：沿用的金鑰相符" delivers strict-kept "沿用既有的測試金鑰" "" valid "$(fingerprint valid)" 0
run "交付：沿用的是臨時金鑰" delivers strict-temporary "$OTHER" "" old "$(fingerprint valid)" 1
run "交付：沿用的金鑰已損壞" delivers strict-broken "測試金鑰無效：無法讀取 Keystore，或密碼不符。既有金鑰未變更" "" truncated "$(fingerprint valid)" 1
run "交付：找不到 keytool" no_keytool "$(fingerprint valid)"

failed=0
for index in "${!pids[@]}"; do
	if wait "${pids[$index]}"; then
		echo "PASS ${names[$index]}"
	else
		failed=$((failed + 1))
		echo "FAIL ${names[$index]}"
		sed 's/^/     /' "$WORK/logs/$((index + 1))"
	fi
done
echo "金鑰測試 ${#names[@]} 項，失敗 $failed 項"
[[ $failed -eq 0 ]]
