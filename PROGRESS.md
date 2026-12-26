# 進度
## P1.3A UI 架構、美術規格與畫面原型，2026-12-26，待審查
分支 `claude/p1-3a-ui-prototype`，由含 P1.2 的 `main` 建立。
### 完成範圍
* 設計系統：顏色、字級、按鈕樣式與共用元件，主題由規格產生。
* 十個可互動畫面，由標題操作到簽約確認。換場效果、彈窗與 Android 返回鍵共用同一套處理。
* 存檔、讀檔與刪除畫面，使用 P1.2 的 `GameService`。新遊戲會取代自動存檔時先告知玩家。
* 美術載入：正式素材、占位圖、程式繪製三層備援。放入正式素材不需要改程式。
* 37 項美術需求清單，表情可獨立更換，服裝可擴充。
* 原創占位圖，不是正式美術定案。

設計見 [UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)、[ART_DIRECTION](docs/ART_DIRECTION.md) 與 [ASSET_MANIFEST](docs/ASSET_MANIFEST.md)。
### 審查後的修正
* ISSUE-003：恢復的存檔原本一律標示為備份，並說明「可能比你記得的早」。但中斷的存檔通常是最新進度。現在票根與確認視窗依實際來源顯示「從備份恢復」或「中斷存檔恢復」。
* 換場期間完全不接受鍵盤與手把。原本連按確認鍵會操作到幕後的新畫面，可能跳過劇情或覆蓋存檔。
### 原型範圍
開場、地點、對話與人物介紹使用原型文字。簽約只有畫面，不呼叫簽約指令，也不存檔。每個畫面上方都標示「畫面原型・占位美術」。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/capture_all.sh       # 重新產生截圖，需要 Xvfb
tools/check_mutations.py   # 需要 Python 3 與 JDK
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、137 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`。P1.2 以前的 92 項全部保留，只把標題畫面測試改用獨立的存檔目錄|
|由標題操作到簽約確認，兩位新人|PASS|`test_screen_flow.gd`，並確認遊戲狀態與存檔檔案都沒有改變|
|五種解析度、大字模式、兩側瀏海|PASS|`test_screen_layout.gd`，18 個畫面狀態，檢查觸控大小、重疊、截斷、臉部與背景比例|
|沒有任何圖片，或只交付部分正式圖|PASS|`test_screen_flow.gd`、`test_art_assets.gd`|
|只用鍵盤或手把操作、連按確認鍵|PASS|`test_screen_flow.gd`|
|恢復來源的票根、確認、取消與讀取|PASS|`test_saves_screen.gd`，使用真實的損壞與中斷檔案配置|
|匯出後的檔案能開啟所有畫面|PASS|雲端匯出後逐一開啟，37 項素材都能載入|
|Debug APK 建置、固定金鑰簽章、無網路權限|PASS（雲端本機）|53 MB，使用 Ubuntu 的 apksigner|
|測試有效性|PASS|`tools/check_mutations.py` 新增 30 處 UI 改動，全部抓到|
|實機的觸控、返回鍵、瀏海、螢幕翻轉、流暢度、飛航模式、存讀檔、背景恢復、覆蓋安裝|PASS（使用者回報）|使用者於 2026-12-26 以 P1.3A 的 APK（`5993992`）實機確認全部正常，沒有量測數據|
|`5993992` 之後的修正在實機的表現|未驗證|恢復來源提示與換場期間的按鍵攔截，尚未在實機重測|
### 畫面
`docs/images/p1-3a/`，全部由遊戲實際渲染，使用軟體繪圖。
* [16:9 總覽](docs/images/p1-3a/overview-16x9.png)、[20:9 總覽](docs/images/p1-3a/overview-20x9.png)
* `16x9/`、`20x9/` 為每個畫面的單張截圖，`s23-ultra-large-text/` 為 3088×1440、大字模式與模擬前鏡頭。
### 限制
* 人物資料直接顯示能力，尚未做試演揭露的流程。
* 沒有聲音，也沒有人物動態。
* 截圖使用軟體繪圖，顏色與手機可能略有差異。
### 下一步
等待視覺與技術審查。之後的順序見 [BACKLOG.md](BACKLOG.md)。
## P1.2 存檔、讀檔與自動備份，2026-12-26，審查通過，已合併
分支 `claude/p1-2-save-system`，PR #4，合併提交 `0c9d54a`。
### 完成範圍
* 三個手動槽、一個自動槽，各保留一份備份。版本化 JSON，含校驗碼。
* 安全替換：寫入暫存檔、重讀驗證、不覆蓋任何既有檔案的改名順序，失敗時還原。
* 讀檔：由帳本逐筆核對現金、能力、疲勞與負債週數，全部正確才替換目前遊戲。正式檔損壞時改用備份並明確回報，只是暫時讀不到時不退回舊進度。
* 較新格式、內容版本不同與無法升級的存檔，不覆寫也不改用舊進度。
* 版本遷移架構，目前只有第 1 版，沒有正式的舊版。
* 簽約、結算、關閉週報與結束後自動存檔。
* `GameService` 提供畫面需要的完整介面，本階段不含存讀檔畫面。

設計見 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 與 [SAVE_FORMAT](docs/SAVE_FORMAT.md)。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/test_save_kill.sh
tools/check_mutations.py   # 需要 Python 3 與 JDK
.toolchain/godot-4.7.2-stable/godot --headless --path . --script res://tools/bench_saves.gd
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、92 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`，P1.1 的 56 項全部保留|
|Windows 上執行同一組測試|PASS（headless）|CI 的 `windows` 工作，Windows Server 2025|
|四週連續遊玩與每步重新啟動讀檔，結果一致|PASS|`test_game_service.gd`，兩條路線|
|13 種檔案配置，每一步各失敗或中斷一次|PASS|`test_save_store.gd`|
|程序強制終止 48 次，已確認的進度都在|PASS（僅 Linux）|`tools/test_save_kill.sh`|
|磁碟空間不足時保留原存檔與備份|PASS（僅 Linux）|以 400 KB 的暫存磁碟手動測試|
|測試有效性|PASS|`tools/check_mutations.py` 改壞 88 處，全部抓到|
|Android 實機的存讀檔與背景恢復|PASS（使用者回報）|P1.3A 時實機確認|
|斷電後的恢復|未驗證|無法在雲端重現|
### 長期存檔
雲端 Linux 主機的中位數，不是手機數據。每週六份打工、兩堂課。
|週數|檔案大小|存檔|讀檔|內容一致|
|---|---|---|---|---|
|4|19 KB|4.4 ms|2.6 ms|是|
|52|254 KB|51.8 ms|31.7 ms|是|
|520|2561 KB|569.9 ms|363.6 ms|是|
|1560|7716 KB|1751.1 ms|1089.1 ms|是|
### 畫面
沒有新增畫面。標題的讀檔按鈕仍停用，P1.3 接上。
### 限制
* 斷電時最近一次存檔可能遺失，會改用備份。Godot 沒有強制寫入儲存裝置的函式，因此不保證斷電安全。
* 存檔在主執行緒執行，多年存檔在手機上可能明顯停頓。
* 只有一個自動槽，新遊戲會取代前一局的自動存檔。
## P1.1 遊戲核心、養成公式、時間系統，2026-12-26，審查通過，已合併
分支 `claude/admiring-euler-k3xkfc`，PR #3，合併提交 `943da28`。
### 完成範圍
* `GameSession` 指令：新遊戲、簽約、排程、預覽、執行、週報、前進下一週。拒絕錯誤階段、重複提交、舊週計畫與超額打工。
* 週結算：分帳、課程、疲勞、強制休息、能力上限、租金、救援期與破產，每筆附來源、金額、前後值與原因。
* 首月規則數值移入 `data/opening.json`，含排練加分、合演加分與事件觸發條件。
* 驗證器新增規則、事件與效果白名單檢查。休息必須免費、不受限制且能恢復疲勞。
* Android 建置可使用固定測試金鑰，替換前先驗證金鑰可用。
* 週報內容為副本，修改週報不影響帳本。帳本依週分頁。
### 首次審查後的修正
* ISSUE-001：週報直接引用帳本紀錄，改動週報會改到正式帳本。改為提供副本。
* ISSUE-002：只要 Base64 能解碼就覆蓋既有金鑰。改為全部檢查通過才替換。
* 第 4 週首次負債與四種休息的處理寫入正式規格並補上測試，原本的程式已符合。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/check_mutations.py   # 需要 Python 3 與 JDK
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、56 項規則與介面測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`，GitHub CI 結果見 PR 的檢查|
|兩條路線四週，每週淨增 1000，主能力 +24|PASS|`test_week_rules.gd`|
|全休息 28000、每週六份打工 76000|PASS|同上|
|疲勞 49/50/79/80、能力封頂、缺錢、負債與救援|PASS|同上|
|重複提交、舊週計畫、預覽不改狀態|PASS|`test_game_session.gd`|
|規則測試有效性|PASS|`tools/check_mutations.py` 故意改壞 36 處，全部抓到，含首次審查的 17 處|
|修改週報或預覽不影響帳本|PASS|`test_game_session.gd`，修正前失敗|
|無效金鑰不破壞既有金鑰|PASS|`tools/test_debug_keystore.sh`，修正前有 8 種無效金鑰會覆蓋既有金鑰，無效 Base64 會留下暫存檔|
|1560 週歷史下預覽一週|約 0.5 ms，修正前 5.2 ms|雲端 headless 中位數，非手機數據|
|固定金鑰的兩次 APK 建置憑證相同|PASS（雲端本機）|以 Ubuntu 的 apksigner 驗證，未設定時憑證不同|
|Actions 使用固定金鑰、實機覆蓋安裝|PASS|P1.3A 時由 [Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51901832096) 以固定金鑰建置，覆蓋安裝由使用者實機確認|
### 畫面
沒有新增畫面。標題的「開始遊戲」仍顯示開發中，介面從 P1.3 開始接上。
### 限制
* 徵選與合演的資料已就緒，但尚未執行，因此還不能驗證 398 分、446 分與 100000 元的完整樣例。目前驗證到不含徵選的 64000 元。
* 固定金鑰需先由專案擁有者設定 GitHub Secret，步驟見 [BUILD](docs/BUILD.md)。
## P0 雲端開發基礎，2026-12-25，審查通過，已合併
分支 `claude/project-thread-5etnha`，PR #2，合併提交 `8197359`。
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
|手動觸發建置|PASS|P1.3A 時以 workflow_dispatch 完成，見 [Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51901832096)|
|Windows 實機畫面、全螢幕|未驗證|沒有 Windows 桌面環境|
|Android 實機啟動、觸控、返回鍵、安全區、飛航模式|PASS（使用者回報）|P1.3A 時實機確認|
### 畫面
`docs/images/` 內有標題、開發中提示、設定與大字模式。以 Xvfb 軟體繪圖擷取，非手機截圖。
### 限制
* 雲端容器連不到 `dl.google.com`，本機 APK 以 Ubuntu 的 apksigner 驗證過腳本。官方 build-tools 36.1.0 的結果來自 Actions。
* 首月規則、存檔與探索流程都屬 P1，目前沒有可玩內容。
