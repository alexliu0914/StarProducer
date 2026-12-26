# 建置
|目標|指令|輸出|
|---|---|---|
|Windows x86_64 測試版|`tools/build_windows.sh`|`build/windows/`|
|Android arm64 Debug APK|`tools/build_android.sh`|`build/android/`|

兩者都附 `SHA256SUMS.txt`。輸出目錄不提交。首次執行會下載約 1.3 GB 匯出範本，只解出需要的檔案。
## GitHub Actions
|流程|觸發|內容|
|---|---|---|
|`ci.yml`|PR 與 main 更新|`tools/verify.sh`|
|`build-android.yml`|手動|驗證後建置 APK，檢查簽章與權限|
|`build-windows.yml`|手動|驗證後建置，再於 Windows 主機啟動一次|

到 Actions 頁面選擇流程後按 Run workflow，完成後從該次執行的 Artifacts 下載，保留 14 天。GitHub 只有在流程檔進入 main 後才顯示手動按鈕。

權限僅 `contents: read`。Actions 以 commit SHA 固定，工具版本見 `tools/versions.env`。快取只包含 `.toolchain/godot-*`。
## Android 需求
設定 `JAVA_HOME`（JDK 17 以上）與 `ANDROID_HOME`，並安裝：
```bash
sdkmanager --install "build-tools;36.1.0" "platform-tools"
```
APK 若含網路權限，建置會失敗。
## 測試金鑰
`tools/build_android.sh` 透過 `tools/debug_keystore.sh` 準備 `.toolchain/debug.keystore`，不提交也不進快取。同一台電腦會重複使用。

新金鑰先寫入暫存目錄，確認 Keystore 為 PKCS12 或 JKS 且可讀、密碼為 `android`、別名 `androiddebugkey` 存在且含私鑰、私鑰能簽章並通過驗章、演算法為 RSA 或 EC，全部通過才替換。任何一項失敗都會中止建置，既有金鑰不變，也不顯示 Secret 內容。

Actions 從 GitHub Secret `ANDROID_DEBUG_KEYSTORE_BASE64` 讀取固定金鑰。未設定時每次產生新金鑰，安裝另一次建置的 APK 前要先移除舊版，存檔會一併消失。設定方式：
1. 產生金鑰並轉成一行文字。
   ```bash
   keytool -genkeypair -keystore debug.keystore -storetype PKCS12 \
     -alias androiddebugkey -storepass android -keypass android \
     -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
   base64 -w0 debug.keystore
   ```
2. 到儲存庫的 Settings → Secrets and variables → Actions → New repository secret，名稱填 `ANDROID_DEBUG_KEYSTORE_BASE64`，內容貼上該行文字。
3. 重新執行 Build Android。紀錄出現「使用固定的測試金鑰」即生效，各次的 certificate SHA-256 應相同。

設定後第一次安裝仍需移除舊版。請自行備份金鑰，遺失後須重新安裝。正式簽章屬發布工作，尚未設定。
## 安裝測試
* Windows：執行 `StarProducer.exe`。檔案未簽章，SmartScreen 可能警告。
* Android：允許安裝未知來源後開啟 APK，或執行 `adb install -r StarProducer-debug.apk`。
