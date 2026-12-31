# 建置
|目標|指令|輸出|
|---|---|---|
|Windows x86_64 測試版|`tools/build_windows.sh`|`build/windows/`|
|Android arm64 Debug APK|`tools/build_android.sh`|`build/android/`|

兩者都附 `SHA256SUMS.txt`。輸出目錄不提交。首次執行會下載約 1.3 GB 匯出範本，只解出需要的檔案。
## GitHub Actions
|流程|觸發|內容|
|---|---|---|
|`ci.yml`|PR 與 main 更新|`scope` 判斷需要的測試，`verify`（`tools/verify.sh`）與 `art`（畫質工具的完整測試、遊戲內容的容量報告）同時執行，都通過之後才執行 `windows`|
|`build-android.yml`|手動|驗證後建置 APK，檢查簽章與權限，再產生 APK 容量報告|
|`build-windows.yml`|手動|驗證後建置，再於 Windows 主機啟動一次|

到 Actions 頁面選擇流程後按 Run workflow，完成後從該次執行的 Artifacts 下載，保留 14 天。GitHub 只有在流程檔進入 main 後才顯示手動按鈕。

權限僅 `contents: read`。Actions 以 commit SHA 固定，工具版本見 `tools/versions.env`。快取只包含 `.toolchain/godot-*`。
### 容量報告
在 Job Summary 顯示與基準的差異，JSON 與 Markdown 保存為 Artifact。只改說明文件的 PR 不執行。

|流程|量測對象|基準|
|---|---|---|
|`ci.yml`|遊戲內容包 PCK，含 ICU 資料，不含引擎執行檔。**不是 APK 的大小**|PR 的目標分支，或 main 的前一個版本|
|`build-android.yml`|實際的 Debug APK|`base` 欄位。留空時為 main，在 main 上則為前一個 commit|

`ci.yml` 的兩邊都用目前版本的 Godot。`build-android.yml` 依各自的 `tools/versions.env`，因此升級引擎時會標示 `NOT COMPARABLE`。圖片與字型在 APK 內不再壓縮，因此 PCK 報告的差異與 APK 相同，程式與資料則會比 APK 大。

* 基準無法取得或建置時標示 `BASELINE UNAVAILABLE`。
* Debug 與 Release、CPU 架構或 Godot 版本不同時標示 `NOT COMPARABLE`，不計算差異。
* 容量超標是 WARNING。原始底稿混入、圖片來源不明、匯入設定不符、原始檔已是有損或套件無法檢查是 ERROR，流程會失敗。

目標記在 `tools/art/art_budget.json`，背景見 [ART_SIZE_BASELINE](ART_SIZE_BASELINE.md)。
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
### 首發與之後的更新
規格，尚未實作。之後的內容一律以相同簽章的新版 APK 覆蓋更新，保留玩家進度，見 [RELEASE_SIGNING_PLAN](RELEASE_SIGNING_PLAN.md)。
* 套件名稱與簽章金鑰在首發之後不可改變。改用正式金鑰之後，不能覆蓋以測試金鑰安裝的版本。
* 每次對外交付都要增加 `version/code`。目前固定為 1。
## 安裝測試
* Windows：執行 `StarProducer.exe`。檔案未簽章，SmartScreen 可能警告。
* Android：允許安裝未知來源後開啟 APK，或執行 `adb install -r StarProducer-debug.apk`。
