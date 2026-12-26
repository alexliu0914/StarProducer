# 進度
## P0 雲端開發基礎，2026-12-25，待審查
分支 `claude/project-thread-5etnha`。P1 尚未開始。
### 完成範圍
* Godot 4.7.2 標準版專案，Compatibility Renderer，1280×720 橫向，離線繁中字型。
* 原創標題畫面：版本、開始遊戲（顯示開發中）、停用的讀檔、設定、離開。返回鍵先關面板。
* `data/opening.json` 驗證器，檢查型別、範圍、唯一 ID、外鍵與未知欄位。
* 可存檔的固定種子亂數、無畫面測試入口、CI 與兩個手動建置流程。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/build_windows.sh
ANDROID_HOME=<SDK 路徑> tools/build_android.sh
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|headless 啟動|PASS|雲端與 [CI](https://github.com/alexliu0914/StarProducer/actions/runs/51819182904)|
|資料驗證，錯誤資料回傳非零|PASS|同上|
|固定種子與介面測試，23 項|PASS|同上|
|測試失敗時回傳非零|PASS|同上，以刻意失敗的樣本確認|
|16:9 與 20:9 畫面|PASS（桌面繪圖）|`docs/images/`，按鈕邊界另有自動測試|
|Windows 測試版建置|PASS|[Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51819182962)|
|Windows 啟動|PASS（僅 headless）|同上，Windows Server 2025 主機|
|Debug APK 建置、簽章、無網路權限|PASS|[Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51819183070)|
|手動按鈕觸發建置|未驗證|GitHub 要求流程檔先進入 main。上述建置以暫時的分支觸發執行，該設定已移除|
|Windows 實機畫面、全螢幕|未驗證|沒有 Windows 桌面環境|
|Android 實機啟動、觸控、返回鍵、安全區、飛航模式|未驗證|沒有實機或模擬器|
### 畫面
`docs/images/` 內有標題、開發中提示、設定與大字模式。以 Xvfb 軟體繪圖擷取，非手機截圖。
### 限制
* 雲端容器連不到 `dl.google.com`，本機 APK 以 Ubuntu 的 apksigner 驗證過腳本。官方 build-tools 36.1.0 的結果來自 Actions。
* Actions 每次使用新的測試金鑰，APK 之間不能覆蓋安裝。
* 首月規則、存檔與探索流程都屬 P1，目前沒有可玩內容。
### 下一步
審查本階段並補測實機，再依 `prompts/START.md` 開始 P1。順序與待確認事項見 [BACKLOG.md](BACKLOG.md)。
