# 建置
|目標|指令|輸出|
|---|---|---|
|Windows x86_64 測試版|`tools/build_windows.sh`|`build/windows/`|
|Android arm64 Debug APK，試玩交付|`tools/build_android.sh`|`build/android/delivery/`：APK、`BUILD_INFO.txt`、SHA-256、試玩說明與驗收表|

兩者都附 `SHA256SUMS.txt`。輸出目錄不提交。首次執行會下載約 1.3 GB 匯出範本，只解出需要的檔案。
## 版本識別
* **版本只寫在 `project.godot` 的 `config/version`**，格式為 `主.次.修訂`。標題、存檔與 APK 的 `versionName` 都沿用它。
* **`versionCode`** = 主 × 10000 + 次 × 100 + 修訂，寫在 `export_presets.cfg`，`test_build_info.gd` 確認兩者一致。0.1.0 為 100，先前的建置固定為 1。
* **每次交付新的內容都要提高版本**，次與修訂最多到 99。手機只接受 `versionCode` 較大或相同的覆蓋安裝，因此不可倒退。
* **commit** 由建置腳本寫入 `data/build_info.json`，只在建置期間存在，不提交。有未提交的修改或還沒加入的檔案時不能建置。標題顯示前 7 碼，直接由專案執行時顯示「開發環境」。
* 階段名稱在 `BuildInfo.STAGE`，換階段時一併修改。

交付一個新版本：修改 `config/version` 與 `version/code` → 合併 → 在 Actions 執行 Build Android → 下載 `StarProducer-android-trial-<commit>`。
## GitHub Actions
|流程|觸發|內容|
|---|---|---|
|`ci.yml`|PR 與 main 更新|`scope` 判斷需要的測試，`verify`（`tools/verify.sh`）與 `art`（畫質工具的完整測試、遊戲內容的容量報告）同時執行，都通過之後才執行 `windows`|
|`build-android.yml`|手動|驗證後建置 APK，核對身分、簽章、權限、commit 與內容，通過才上傳，再產生 APK 容量報告|
|`build-windows.yml`|手動|驗證後建置，再於 Windows 主機啟動一次|
|`expression-demo.yml`|修改展示原型的 PR，或手動|[表情展示原型](progress/ART-OPT-008A.md)的 APK，不是遊戲。只取核准的素材，檢查簽章、權限、Application ID 與封裝內容|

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
建置完成後以 `tools/art/check_apk.py` 核對，任何一項不符就失敗，不會產生 `delivery/`：
* 套件名稱、`versionName`、`versionCode` 與遊戲內的 commit。
* 簽章只有一個，而且憑證是 `tools/android_identity.env` 登記的指紋。
* 沒有網路權限，架構只有 arm64。
* 內容只來自 `assets/`、`data/`、`scenes/`、`src/`，沒有測試、工具、原型、文件、驗收圖片與原始底稿。
## 測試金鑰
**交付用的建置一定要有固定金鑰。** 沒有金鑰，或憑證指紋與登記的不同，會在匯出之前失敗，不會改用臨時金鑰。指紋是公開資訊，任何人都能由 APK 讀出。

沒有固定金鑰的電腦可以執行 `ANDROID_KEY=local tools/build_android.sh` 自行測試。這種 APK 使用臨時金鑰，無法與交付的版本互相覆蓋，也不產生 `delivery/`。

`tools/build_android.sh` 透過 `tools/debug_keystore.sh` 準備 `.toolchain/debug.keystore`，不提交也不進快取。同一台電腦會重複使用。

新金鑰先寫入暫存目錄，確認 Keystore 為 PKCS12 或 JKS 且可讀、密碼為 `android`、別名 `androiddebugkey` 存在且含私鑰、私鑰能簽章並通過驗章、演算法為 RSA 或 EC，全部通過才替換。任何一項失敗都會中止建置，既有金鑰不變，也不顯示 Secret 內容。

Actions 從 GitHub Secret `ANDROID_DEBUG_KEYSTORE_BASE64` 讀取固定金鑰。未設定時建置失敗。設定方式：
1. 產生金鑰並轉成一行文字。
   ```bash
   keytool -genkeypair -keystore debug.keystore -storetype PKCS12 \
     -alias androiddebugkey -storepass android -keypass android \
     -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
   base64 -w0 debug.keystore
   ```
2. 到儲存庫的 Settings → Secrets and variables → Actions → New repository secret，名稱填 `ANDROID_DEBUG_KEYSTORE_BASE64`，內容貼上該行文字。
3. 重新執行 Build Android。紀錄出現「使用固定的測試金鑰」與「APK 核對通過」即生效。更換金鑰時要同時修改登記的指紋，之後的版本就不能覆蓋以舊金鑰安裝的版本。

設定後第一次安裝仍需移除舊版。請自行備份金鑰，遺失後須重新安裝。正式簽章屬發布工作，尚未設定。
### 首發與之後的更新
版本換算與交付前的核對已由 PR #51 實作，正式簽章尚未實作。之後的內容一律以相同簽章的新版 APK 覆蓋更新，保留玩家進度，見 [RELEASE_SIGNING_PLAN](RELEASE_SIGNING_PLAN.md)。
* 套件名稱與簽章金鑰在首發之後不可改變。改用正式金鑰之後，不能覆蓋以測試金鑰安裝的版本。
* 每次交付新的內容都要提高 `config/version`，`version/code` 依上方「版本識別」換算，不是每次加 1。之後的安排見 RELEASE_SIGNING_PLAN 的「版本如何保持遞增」。
## 安裝測試
* Windows：執行 `StarProducer.exe`。檔案未簽章，SmartScreen 可能警告。
* Android：見 [TRIAL_GUIDE](TRIAL_GUIDE.md)，包含覆蓋安裝與四週驗收表。
