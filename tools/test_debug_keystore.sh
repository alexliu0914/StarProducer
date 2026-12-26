#!/usr/bin/env bash
# 測試 tools/debug_keystore.sh。每個情境有自己的目錄並同時執行。
# 失敗的情境都要確認：既有金鑰不變、沒有殘留檔案、輸出不含 Secret。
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

no_leak() { # 輸出 Secret
	[[ "$1" != *"PRIVATE KEY"* ]] && { [[ -z "$2" ]] || [[ "$1" != *"${2:0:24}"* ]]; }
}

# 目錄內所有檔名與內容雜湊。
snapshot() { (cd "$1" && find . | sort && find . -type f -exec sha256sum {} + | sort); }

# 情境 期望訊息 Secret：必須失敗，且有無既有金鑰都不留下痕跡。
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
		[[ "$output" == *"$2"* ]] || { echo "預期「$2」，實際「$output」"; return 1; }
		no_leak "$output" "$3" || { echo "輸出含有 Secret"; return 1; }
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
	[[ "$output" == *"$2"* ]] || { echo "預期「$2」，實際「$output」"; return 1; }
	no_leak "$output" "$3" || { echo "輸出含有 Secret"; return 1; }
	[[ "$(ls -A "$dir")" == debug.keystore ]] || { echo "留下暫存檔"; return 1; }
	[[ -z "$5" ]] || cmp "$WORK/samples/$5" "$dir/debug.keystore" || return 1
	"$KEYTOOL" -J-Duser.language=en -list -keystore "$dir/debug.keystore" -storepass android \
		-alias androiddebugkey 2>/dev/null | grep -q PrivateKeyEntry || { echo "結果不是可用的金鑰"; return 1; }
}

pids=()
make_key old androiddebugkey android -keyalg RSA & pids+=($!)
make_key valid androiddebugkey android -keyalg RSA & pids+=($!)
make_key ec androiddebugkey android -keyalg EC & pids+=($!)
make_key ed25519 androiddebugkey android -keyalg Ed25519 & pids+=($!)
make_key password androiddebugkey different -keyalg RSA & pids+=($!)
make_key alias someoneelse android -keyalg RSA & pids+=($!)
make_key keypass androiddebugkey android -keyalg RSA -storetype JKS -keypass different & pids+=($!)
for pid in "${pids[@]}"; do wait "$pid"; done
"$KEYTOOL" -exportcert -keystore "$WORK/samples/valid" -storepass android \
	-alias androiddebugkey -file "$WORK/samples/cert.der" >/dev/null 2>&1
"$KEYTOOL" -importcert -noprompt -keystore "$WORK/samples/certonly" -storepass android \
	-alias androiddebugkey -file "$WORK/samples/cert.der" >/dev/null 2>&1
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
run "有效 Base64 但無效 Keystore" rejects garbage "無法讀取 Keystore" "$(encode garbage)"
run "截斷的 Keystore" rejects truncated "無法讀取 Keystore" "$(encode truncated)"
run "只有空白的 Secret" rejects blank "無法讀取 Keystore" $'\n'
run "錯誤密碼" rejects password "密碼不符" "$(encode password)"
run "錯誤別名" rejects alias "找不到別名" "$(encode alias)"
run "只有憑證沒有私鑰" rejects certonly "沒有私鑰" "$(encode certonly)"
run "私鑰密碼不同而無法簽章" rejects keypass "私鑰無法簽章" "$(encode keypass)"
run "APK 不支援的演算法" rejects ed25519 "只支援 RSA 或 EC" "$(encode ed25519)"
run "有效金鑰取代既有金鑰" accepts replace "使用固定的測試金鑰" "$(encode valid)" old valid
run "有效金鑰首次安裝" accepts install "使用固定的測試金鑰" "$(encode valid)" "" valid
run "有效的 EC 金鑰" accepts ec-key "使用固定的測試金鑰" "$(encode ec)" old ec
run "沒有 Secret 時沿用既有金鑰" accepts keep "沿用既有的測試金鑰" "" old old
run "沒有 Secret 也沒有金鑰時產生" accepts generate "已產生新的測試金鑰" "" "" ""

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
