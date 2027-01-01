# 雲端環境盤點
2026-12-25 於 Claude Code Cloud 實測。容器會回收，資源數字可能隨工作階段改變。
|項目|實測|
|---|---|
|作業系統|Ubuntu 24.04.5 LTS，核心 6.18，x86_64|
|CPU|4 核，Intel Xeon 2.10 GHz|
|RAM|15 GiB，無 swap|
|磁碟|標示 252 GB，可用 61 GB。實際額度依工作階段而定|
|GPU|無。截圖以 Xvfb 與 Mesa llvmpipe 軟體繪圖完成|
|Git|2.43.0|
|Java|OpenJDK 21.0.13.1|
|Python|3.13.18|
|Godot|未預裝。以 `tools/install_godot.sh` 安裝 4.7.2|
|Android SDK|未預裝，`ANDROID_HOME` 未設定|
## 網路限制
|主機|結果|影響|
|---|---|---|
|github.com 發行檔、raw.githubusercontent.com|可用|可取得官方 Godot、匯出範本與字型|
|Ubuntu 套件庫|可用|可取得 apksigner、aapt|
|dl.google.com|被拒|無法安裝官方 Android SDK|
|downloads.godotengine.org|被拒|改用官方 GitHub 發行檔，無影響|
|GitHub Actions 紀錄與狀態|可讀|可在雲端補驗|
## Android 匯出條件
|條件|雲端容器|GitHub Actions|
|---|---|---|
|Godot 4.7.2 與 Android 範本|具備|具備|
|JDK 17 以上|具備，21|具備，17|
|官方 build-tools 36.1.0、platform-tools|缺少|由 sdkmanager 安裝|
|測試金鑰|沒有固定金鑰，只能以 `ANDROID_KEY=local` 產生臨時金鑰，不可交付|由 GitHub Secret 讀取固定金鑰，缺少或指紋不同就失敗|
|實機或模擬器|缺少|未設定|

若要在雲端直接安裝官方 SDK，需在環境的網路設定允許 `dl.google.com`。目前由 Actions 建置即可，不是必要條件。
