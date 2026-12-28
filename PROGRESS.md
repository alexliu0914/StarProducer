# 進度
## ART-OPT-001：美術容量管理，2026-12-28，待審查
分支 `claude/art-opt-001`，由 main `e5a391d` 建立。只新增工具、流程與文件，**沒有修改遊戲程式、數值、存檔、正式素材與匯入設定**。
### 完成範圍
* 容量基準：APK 52.90 MiB，引擎 51.8%、字型 32.1%、美術 10.7%。底稿沒有進入 APK。見 [ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)。
* `tools/art/`：盤點素材、拆解 APK 與 PCK、檢查容量與底稿隔離、比較版本、量測畫質。
* CI 每次產生容量報告。Build Android 另外比較實際的 APK。
* 壓縮實驗、表情分層原型與記憶體策略，見 [ART_COMPRESSION_REPORT](docs/ART_COMPRESSION_REPORT.md)、[CHARACTER_LAYERING_POC](docs/CHARACTER_LAYERING_POC.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)。
### 重現指令
```bash
tools/verify.sh
tools/art/size_report.sh pck origin/main
tools/build_android.sh && python3 tools/art/analyze_apk.py build/android/StarProducer-debug.apk --json build/art/package.json
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|遊戲原有測試 532 項、金鑰測試 18 項|PASS|本機 `tools/verify.sh`|
|美術容量工具測試 75 項|PASS|本機，含畫質與圖層。另以 18 種故意改壞的版本確認抓得到|
|獨立審查|已修正|四位審查者共 21 項，經第二位審查者重現後全部成立並修正|
|Linux 與 Windows CI|PASS|[Actions 52291086255](https://github.com/alexliu0914/StarProducer/actions/runs/52291086255)|
|官方 APK 建置與容量比較|PASS|[Actions 52291075964](https://github.com/alexliu0914/StarProducer/actions/runs/52291075964)，與 main 相同，55,468,948 位元組|
|底稿沒有進入 APK|PASS|本機實際 APK 逐檔核對|
|反覆開啟 85 個畫面五輪，記憶體不成長|PASS（桌面）|`tools/art/measure_memory.gd`|
|手機畫面、記憶體與載入時間|PENDING DEVICE VALIDATION|未執行|
### 畫面位置
`docs/images/art-opt/`。`layering-simulated.jpg` 是模擬圖，不是正式美術。
### 限制
* 手機的畫面、記憶體與載入時間沒有量測：PENDING DEVICE VALIDATION。
* 真正的表情圖尚未交付，分層只以模擬圖驗證。
* 七張正式美術目前都超過初始的單檔目標，列為 WARNING。
### 需要決定
1. 人物立繪改用 Lossy 0.95。
2. 表情改用局部覆蓋圖（方案 B），以及六種表情與劇本現有五種的對應。
3. 背景的單檔目標由 500 KiB 改為 900 KiB。
4. 字型是否只保留常用字，可省 11.4 MiB。
5. 頭像匯入尺寸由 1024 改為 512。
## P1.3F-4 修訂 2：每週堂數與已知天賦的隔離，2026-12-28，待最終複審
依專案擁有者 2026-12-28 的決策修正，仍在 PR #17，由審查基準 `ae707b8` 接續。
### 決策
|項目|決定|
|---|---|
|平衡方案|採用 B，同一位藝人的同一項能力每週最多成功上 3 堂。暫不採用 E|
|分段成長|維持修訂 1 的公式|
|善於模仿與完美主義在 400 的反轉|暫時接受，最多 1.8 點，列為已知的設計限制|
|課程名稱|「靈感採集」|
|固定對手 440 分、作品收入與經濟|不調整|
|實機驗收|Android 與 Windows 延後到 P1.4 完成後統一進行，不阻擋開發與合併|
### 完成範圍
* **每週堂數**：上限放在 `data/courses.json` 的 `weekly_limit`。超過的課由規則改為免費休息，不收費、不成長、不發現天賦，並有獨立的停課原因 `weekly_limit`。只有真的上了的課才計算。規則見 [COURSE_SYSTEM](docs/COURSE_SYSTEM.md) 的「每週堂數」。
* 次數由當週的結算紀錄推算，沒有另外保存。新增查詢 `weekly_lessons`，`courses_at` 增加已上堂數與上限。
* **`known_traits`**：修正前，改動查詢結果會改到正式天賦、之後的查詢、預覽與結算。現在回傳連同效果與能力清單一起複製的副本。
* **存檔第 10 版**：沒有新增欄位，只多一種停課原因。必須提高版本，否則修訂 1 的測試 APK 會把新存檔當成損壞。第 1 到 9 版都能升級，過去的週次不重算，超額的未執行行程原樣保留。
* **P1.4 的正式規格**：[P1.4-PLAN](docs/P1.4-PLAN.md)。沒有製作畫面。
* 課程價格、基礎成長、疲勞、天賦、潛力、收入與美術素材都沒有改變。
### 正式結算與候選模擬的比較
正式規則和方案 B 當時的模擬是兩份獨立的程式。750 種經營組合的能力、到達週次、費用、現金與破產**完全相同**。其中 36 種只有停課的說明不同：到達潛力上限的那一週，正式規則優先說明「沒有成長空間」。修訂 1 的 3,930 列數據重新執行後也完全相同。

江沐禾、公司 70%、一般天賦：每週 3 堂最高等級由採用前的最快第 15 週改為第 21 週到 900，每週 2 堂基礎仍為第 59 週。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、532 項測試、18 項金鑰測試|PASS|`tools/verify.sh`，Linux 本機|
|第 3 到 6 堂、混合等級、六項能力、跨週、不同藝人、失敗不計次、超額免費休息、不發現天賦|PASS|`test_courses.gd`|
|修改行程後重新判斷，安排不會消失，預覽等於結算|PASS|`test_courses.gd`|
|`known_traits` 深層隔離|PASS|`test_traits.gd` 的 `test_changing_a_known_trait_never_reaches_the_game`|
|第 1 到 9 版升級、超額行程的舊存檔、竄改拒絕|PASS|`test_save_migration.gd`、`test_save_codec.gd`，第 9 版樣本由 `ae707b8` 寫出|
|正式結算與方案 B 的模擬相同|PASS|`test_trial_rules.gd`、[COURSE_BALANCE](docs/COURSE_BALANCE.md)|
|測試有效性|PASS|`tools/check_mutations.py`，本次新增與受影響的 95 項全部抓到，過程中補強 4 處測試|
|開發端內部審查|PASS|兩份獨立審查，5 項意見都查證成立並已修正，不取代 ChatGPT 的複審|
|Windows 的相同結果|待確認|以 PR 的 CI 為準|
|Android 與 Windows 實機|DEFERRED|15 項清單見 [TESTING](docs/TESTING.md) 的「延後的實機驗收」|
### 測試
原有 520 項保留 519 項。`test_the_control_group_is_the_official_game` 原本確認「不限制的模擬等於正式遊戲」，正式規則改變後擴充為 `test_the_official_rules_match_the_adopted_option`，同時核對方案 B 與不限制兩種情況。另外新增 12 項，共 532 項。
### 同類型公開查詢的盤點
|查詢|結果|影響範圍|
|---|---|---|
|`known_abilities`、`latest_gains`、`promises_to`、`weekly_lessons`|安全|每次建立新的清單|
|`preview`、`report`、`courses_at`、`known_traits`|安全|回傳副本|
|`terms_of`|直接回傳正式的合約條款|談判畫面只讀取最低分成與級距。被改動時會影響開價、提案與簽約。目前沒有呼叫者修改它|
|`decided_option`、`StoryPlayer.options`|直接回傳正式劇情的選項|選項要原樣傳回 `choose` 比對，因此需要改變介面才能隔離。目前沒有呼叫者修改它|

後兩項不在這次的範圍，只回報，建議在 P1.4 開始前決定。
### 剩餘風險
1. 每週 3 堂最高等級在 26 週到 940，仍比目標的 700～800 快，原因是高階課程的成長量。方案 E 等 P1.5 之後再評估。
2. 主能力到達上限後仍然沒有花錢的地方，要等作品與徵選。
3. 固定對手 440 分的驗算勝率為 54%（不計算天賦），留給 P1.5。
4. 存檔沒有停課紀錄的週次不檢查堂數，因為舊存檔可以合法超過 3 堂。手動竄改成每週 5 堂而數字自洽的紀錄因此無法分辨。
5. 沒有實機結果，Android 的觸控、存讀檔與效能風險延後到 P1.4 才會知道。
### 下一步
等待 ChatGPT 最終複審。PR #17 尚未合併，P1.3G 與 P1.4 都尚未開始。

## P1.3F-4 修訂 1：跨階段分段成長、資料隔離與平衡方案，2026-12-27，ChatGPT 已複審，接續修訂 2
依 ChatGPT 對 PR #17（`9b9219c`）的第一輪審查與專案擁有者的決策修正，仍在原 PR。
### 審查問題與結果
|編號|查證|修正|
|---|---|---|
|ISSUE-001 課程查詢資料隔離|重現。修改查詢結果的任何欄位都會改到正式課程，改 `ability` 會讓結算出錯|查詢結果改為課程副本，13 個欄位逐一測試。每次查詢約多 0.04 毫秒，佔 2%|
|ISSUE-002 第 7 版存檔升級|不合法的零頭原本就會在讀檔時拒絕，因此只補測試。真正的缺口是帶有第 8 版欄位而值為 0 的存檔會被接受|升級時拒絕 `formula`、`gain`、`stage`、`condition`，以及第 8 版才有的課程與停課原因|
|ISSUE-003 跨能力階段的反轉|重現四組數字|改為分段成長，見下表|
|ISSUE-004 課程與天賦同名|重現|`idea_sparks` 改名「靈感採集」，載入時拒絕同名|

|課程（天賦 180%）|上課前|修正前|修正後|
|---|---|---|---|
|基礎|399／400|420.60／416.20|415.45／416.20|
|進階|549／550|573.30／566.20|565.53／566.20|
|專業|699／700|722.40／711.70|711.20／711.70|
|專業|849／850|860.70／854.68|854.28／854.68|

* 計算方式、精度、整數範圍與手算過程見 [COURSE_SYSTEM](docs/COURSE_SYSTEM.md) 的「成長公式」。
* 善於模仿與完美主義以 400 為條件，仍會在剛好跨過 400 的那一堂造成小幅反轉：單獨一種最多 0.9 點，兩種都有最多 1.8 點。這是天賦的設計，效果沒有修改。
* 存檔第 9 版，帳本記錄跨過的每個階段。`legacy` 與 `staged` 的舊紀錄仍以當時的公式核對。
* 比較四組平衡方案（A 到 D）與另外提出的 E，推薦方案 B，已在修訂 2 採用。
* 老師、大師課程與行程播放只寫入 [BACKLOG](BACKLOG.md)。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、520 項測試、18 項金鑰測試|PASS|`tools/verify.sh`，Linux 本機|
|查詢結果與正式資料隔離|PASS|`test_courses.gd` 的 `test_changing_an_offer_never_reaches_the_game`|
|分段成長：手算、所有門檻、六項能力、順序、獨立算法核對、整數範圍、上限|PASS|`test_courses.gd`|
|預覽、行程查詢、結算、週報與帳本一致|PASS|`test_courses.gd`、`test_traits.gd`、`test_save_codec.gd`|
|第 1 到 8 版升級，三種公式並存，修改課程資料後舊存檔仍可讀|PASS|`test_save_migration.gd`、`test_save_codec.gd`，第 8 版樣本由審查基準寫出|
|平衡模擬的對照組與正式結算逐欄相同|PASS|`test_trial_rules.gd`|
|測試有效性|PASS|`tools/check_mutations.py`，本次新增與受影響的 158 項全部抓到。過程中補強 8 處測試不足，並刪除 1 段重複的程式|
|開發端內部審查|PASS|三份獨立審查，8 項意見都查證成立並已修正，不取代 ChatGPT 的複審|
|Windows 的相同結果|PASS|`ae707b8` 的 CI，Linux 與 Windows 都通過|
|Android 與 Windows 實機|DEFERRED|延後到 P1.4，清單見 [TESTING](docs/TESTING.md) 的「延後的實機驗收」|
### 測試
原有 494 項全部保留，新增 26 項，共 520 項。因公式改變而調整預期數字的有：首月樣例第 4 週主能力 413 改為 412，途中解鎖的例子 407 改為 405，課程的跨平台固定指紋。
### 重現
```bash
tools/verify.sh
tools/simulate_balance.sh
godot --headless --script res://tools/simulate_courses.gd -- 輸出.md
```

## P1.3F-4 六大培訓課程與成長平衡，2026-12-27，第一輪審查後已修訂，見上方
PR #16 以 Merge Commit `ffa58f4` 合併，內容與核准的 `a2b0fff` 完全相同，合併後的基準驗證全部通過。由該版 main 建立分支 `claude/p1-3f-4-courses`。
### 完成範圍
* 六項能力各有基礎、進階、專業課程，共 18 種，全部由 `data/courses.json` 定義。規則見 [COURSE_SYSTEM](docs/COURSE_SYSTEM.md)，規格表見 [COURSE_CATALOG](docs/COURSE_CATALOG.md)。
* 成長由基礎成長、天賦、疲勞與能力階段決定，全程以整數計算到百萬分之一點。
* 門檻依執行到那一格時的能力判斷，同一週可以途中解鎖。疲勞、沒有成長空間、門檻不足與沒錢都改為免費休息，帳本分別記錄。
* 58 種天賦全部有效，原本等待課程的 23 種也已生效。
* 提供 P1.4 使用的 `GameSession.courses_at`，不洩漏天賦與潛力上限。沒有製作行程畫面。
* 存檔第 8 版（修訂 1 改為第 9 版）。帳本記錄公式版本，舊紀錄不以新公式重算。第 1 到 7 版都能升級，舊零頭等值轉換。
* 4 到 156 週的長期模擬與平衡分析，見 [COURSE_SIMULATION](docs/COURSE_SIMULATION.md)。
* 十五項培訓的後續規格寫入 [BACKLOG](BACKLOG.md)。經濟數值、潛力與天賦都沒有改變。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、494 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|18 種課程、門檻、八個能力階段的所有邊界、途中解鎖|PASS|`test_courses.gd`|
|公式精度、高低倍率的零頭、上限、五種停課原因|PASS|`test_courses.gd`、`test_week_rules.gd`|
|58 種天賦的實際效果，只有真的上課才累積發現進度|PASS|`test_courses.gd`|
|預覽、行程查詢與正式結算一致，不洩漏天賦與上限|PASS|`test_courses.gd`、`test_traits.gd`|
|舊的 40% 與新的 50% 到 85% 合約|PASS|`test_courses.gd`、`test_month_journey.gd`|
|第 1 到 7 版升級、新舊公式並存的帳本、竄改拒絕|PASS|`test_save_migration.gd`、`test_save_codec.gd`|
|兩個平台結果相同|PASS|`9b9219c` 的 CI，Linux 與 Windows 都通過|
|測試有效性|PASS|`tools/check_mutations.py`，與課程、成長、帳本與升級相關的 97 項全部抓到。過程中有 2 項原本沒抓到，補了測試樣本後重跑通過|
|開發端內部審查|PASS|三份獨立審查。規則與存檔沒有發現問題，模擬與文件的 7 項意見都已修正，不取代 ChatGPT 的獨立審查|
|Android 與 Windows 實機|DEFERRED|延後到 P1.4，清單見 [TESTING](docs/TESTING.md) 的「延後的實機驗收」|
### 保留與替換的測試
原有 466 項中保留 464 項，另外 2 項因課程資料搬移而改寫，沒有停用任何測試：
|測試|原本|現在|
|---|---|---|
|`test_content.gd` 的未知能力與不完整訓練|檢查 `opening.json` 的 `stat`、`gain`|訓練內容只能寫在課程資料，改由 `test_rejects_training_outside_the_course_data` 與 `test_courses.gd` 檢查|
|`test_content.gd` 的疲勞成長不可高於正常|`gain_tired` 不可高於 `gain`|改為百分比，最高 100%，由 `test_courses.gd` 檢查|
|`test_week_rules.gd` 首月樣例|第 4 週主能力 416|413，因為第 8 堂課前已經 404，效率 75%|
|`test_week_rules.gd`、`test_abilities.gd` 的上限|由 895 一堂課到 900|高能力成長變慢，改由 899 開始，並確認到達後不收費|
|`test_month_journey.gd`|12 點 × 天賦|再乘上能力階段|
|`test_traits.gd` 的零頭|以百分之一點表示|以百萬分之一點表示，數值相同|
|`test_traits.gd` 的效果文字|寫出課程還沒有開放|已全部開放，不再顯示|
|舊存檔的比對|以目前規則重玩後比較|以獨立寫出的舊公式重建後比較|
### APK 可以驗證的內容
本階段沒有新的操作畫面。
|可以驗證|無法驗證|
|---|---|
|覆蓋安裝後舊存檔可以讀取，能力與天賦不變|課程、門檻、費用與成長，因為每週行程還沒有開放|
|天賦頁籤不再出現「課程還沒有開放」|訓練後的週報|
|探索、試演、談判與簽約維持原樣|長期平衡|
### 重現
```bash
tools/verify.sh
godot --headless --script res://tools/build_course_doc.gd
godot --headless --script res://tools/simulate_courses.gd -- 輸出.md
```

## P1.3F-3 天賦與人物特質，2026-12-27，玩家實機驗收通過，已合併（PR #16，`ffa58f4`）
由 main（`71344ed`，已含 PR #12、#13、#15）建立分支 `claude/p1-3f-3-traits`。
### 完成範圍
* 每位人物 2 個固定核心、2 個隨機正面、1 個隨機弱點，共 58 種，全部由 `data/traits.json` 定義。規則見 [TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)，清單見 [TRAIT_CATALOG](docs/TRAIT_CATALOG.md)。
* 成長倍率以百分比相加，限制在 60% 到 180%。不足 1 點的成長依人物與能力保存，預覽與結算完全相同。
* 試演得知一項核心、簽約得知兩項核心，其餘三項在訓練中發揮作用 3 到 4 堂課後得知。還沒發現的照常生效，畫面只顯示問號。
* 人物資料新增「天賦」頁籤，圖示以程式繪製，稀有度同時以文字、顏色與菱形數量表示。
* 存檔第 7 版。第 1 到 6 版都能升級，原本的能力、成長與帳本不變，不追溯過去的訓練。
* 記錄三項設計決策：新人筆記維持音量表、`company_id` 是唯一的歸屬資料、帳本保留期限與永久生涯紀錄，見 [P1.3G-PLAN](docs/P1.3G-PLAN.md)。都沒有實作。
* 十四項後續規格寫入 [BACKLOG](BACKLOG.md)。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、466 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|數量、核心天賦、稀有度、互斥、重現性、固定指紋|PASS|`test_traits.gd`|
|倍率上下限、零頭、上限不囤積、預覽等於結算|PASS|`test_traits.gd`|
|逐步揭露、未揭露的內容不影響任何畫面|PASS|`test_traits.gd`、`test_trait_screens.gd`|
|第 1 到 6 版升級、重複讀取相同、損壞內容拒絕|PASS|`test_save_migration.gd`、`test_save_codec.gd`|
|每人 100,000 次產生，沒有重複、互斥或無法生成|PASS|[TRAIT_SIMULATION](docs/TRAIT_SIMULATION.md)|
|五種解析度、大字、兩側瀏海、方向鍵、返回鍵、轉場設定|PASS|`test_screen_layout*.gd`、`test_radar_chart.gd`、`test_screen_flow.gd`、`test_transitions.gd`、[截圖](docs/images/p1-3f-3)|
|測試有效性|PASS|`tools/check_mutations.py`，與天賦、成長、存檔升級相關的 97 項，全部抓到|
|開發端內部審查|PASS|三份獨立審查，成立的意見都已修正，不取代 ChatGPT 的獨立審查|
|Android 實機|PASS|使用者回報天賦介面及操作正常，2026-12-27|
|Windows 實機|未驗證|CI 的 Windows 測試不包含視窗與字體的目視檢查|
### 保留與替換的測試
原有 433 項全部保留，沒有刪除或停用。依賴固定成長的測試使用 `tests/support/baseline.gd` 的無天賦基準角色，預期數字不變。以下測試使用正式人物，因此調整：
|測試|原本|現在|
|---|---|---|
|`test_abilities.gd` 的成長上限|`trained` 回傳能力|`train` 回傳能力與零頭，預期的能力不變|
|`test_month_journey.gd`|每週固定 +24|由帳本的倍率加總計算，並確認高於 24|
|`test_radar_chart.gd` 的成長來源|歌藝 +36、演技 +24|與週報相同，且歌藝高於 36|
|`test_save_migration.gd` 第 5 版接著玩|演技 +24|高於 24，且結算等於預覽|
|`test_save_migration.gd` 第 1 到 6 版樣本|重新寫出後逐欄相同|扣除第 7 版新增欄位後逐欄相同，新增欄位另外檢查|
|`test_scouting_flow.gd` 關係數值不影響文字|比對整個畫面|新增的天賦畫面只比對天賦內容，因為已簽約的印象依設計反映忠誠度|
|`test_game_session.gd` 週報欄位|歌藝課程|改用天生好嗓，零頭才有非預設值|
### 錄影
[江沐禾](docs/videos/p1-3f-3/traits-mu.mp4)、[許知遠](docs/videos/p1-3f-3/traits-yuan.mp4)：從五項都不知道、試演、簽約，到練習兩週後發現隨機天賦。兩週結算由正式規則執行，因為每週行程的畫面還沒有開放。
### 重現
```bash
tools/verify.sh
tools/capture_all.sh
godot --headless --script res://tools/build_trait_doc.gd
godot --headless --script res://tools/simulate_traits.gd -- 輸出.md
godot --resolution 1280x720 --write-movie 輸出.avi --fixed-fps 30 --script res://tools/record_walkthrough.gd -- --traits=mu
```
### 審查中發現並修正
* 觀察許知遠後的線索寫著「臨場反應快」，正好是他還沒揭露的核心天賦名稱。改寫線索，另一句劇情也避開天賦名稱，並檢查所有線索與劇情。
* 大字加上兩側瀏海時，方向鍵走不到「天賦」頁籤。
* 對手的天賦頁籤原本仍說之後會慢慢發現。
* 「換課」與「連上」每週重新計算，說明原本沒有寫出「這週」。
* 驗證器補上核心天賦彼此互斥，以及試演與簽約各揭露一項的檢查。
### 限制與需要決定
* 目前只有歌藝與演技課程。42 種正面天賦與 12 種弱點中，只影響其他四項能力的還沒有作用，也無法發現，畫面與清單都有標示。要等 P1.3F-4 開放課程。
* 正式遊戲還不能操作每週行程，因此玩家在 APK 中只看得到試演與簽約得知的核心天賦，訓練發現的部分以測試與錄影驗證。
* 加入天賦後，標準攻略到達 900 上限由第 25 週提早到約第 14 到 22 週。課程數值依指示沒有改變，留給 P1.3F-4 平衡。
* 60% 的倍率下限以目前的資料達不到，最低為 80%。
### 下一步
已接續 P1.3F-4。

## P1.3F-2 六邊形雷達圖與人物資料，以及長期架構規劃，2026-12-27，玩家實機驗收通過，已合併（PR #15）
由 P1.3F-1（`e12078b`，玩家實機驗收通過）建立分支 `claude/p1-3f-2-radar`，並併入 P1.3E-4 的長期經濟分析與 PR #14 的 CI 分流。
### 完成範圍
* 新元件 `RadarChart`，Godot 原生繪圖，規格見 [UI_DESIGN](docs/UI_DESIGN.md) 的「雷達圖」。
* 人物資料重新設計：左側人物，中央雷達圖，右側六項數值、等級、成長與刻度切換，另有「情報」頁籤。
* 500 與 1000 兩種刻度，可選自動、500、1000。外圈改變時說明能力沒有變。
* 未知能力顯示「？」與虛線，不當成 0。六項齊全才填色。
* 成長只取自實際結算的帳本。目前遊戲中還不能操作每週行程，因此新遊戲看不到成長。
* 多藝人、演藝圈與 P1.3G 的設計文件，只有規劃，沒有改動底層架構：[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)。
* 規則只新增兩個查詢（已知能力、最近一次成長），存檔格式與遊戲數值都沒有改變。
### 專案擁有者的決策
|項目|決定|
|---|---|
|P1.5 對手|整個演藝圈，依自身條件成長，不依玩家能力調整。380 與 440 分保留為驗算樣例|
|雷達圖|500 與 1000 兩種刻度，可手動切換|
|培訓津貼|不採用，維持原有經濟數值|
|後續順序|見 [04-Roadmap](docs/04-Roadmap.md)|
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、433 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|六個方向、兩種刻度、共用刻度、不截斷|PASS|`test_radar_chart.gd`|
|未知能力沒有座標與連線，潛力與未揭露能力不影響畫面|PASS|`test_radar_chart.gd`、`test_scouting_flow.gd`|
|成長來自帳本，沒有成長時不畫上週|PASS|`test_radar_chart.gd`|
|五種解析度、大字、兩側瀏海、每個按鈕至少 96 單位|PASS|`test_screen_layout*.gd`、[截圖](docs/images/p1-3f-2)|
|返回鍵、柔和與關閉轉場|PASS|`test_screen_flow.gd`、`test_transitions.gd`|
|開發端內部審查|PASS|三份獨立審查，成立的意見都已修正，不取代 ChatGPT 的獨立審查|
|測試有效性|PASS|`tools/check_mutations.py`，雷達圖、人物資料與兩個新查詢共 28 項，全部抓到|
|Android 實機|PASS|使用者回報通過，2026-12-27|

因畫面重新設計而調整的測試：關係數值不影響文字的檢查，新增的四個已簽約人物畫面與原本的一個相同，印象依設計反映忠誠度，由 `test_loyalty.gd` 另外檢查。情報改在頁籤內，因此先切換再比對。
### 錄影
[江沐禾](docs/videos/p1-3f-2/profile-mu.mp4)、[許知遠](docs/videos/p1-3f-2/profile-yuan.mp4)：從什麼都不知道、試演揭露一項、切換刻度，到簽約後六項全開。最後一段的一週結算由正式規則執行，因為每週行程的畫面還沒有開放。
### 重現
```bash
tools/capture_all.sh
godot --resolution 1280x720 --write-movie 輸出.avi --fixed-fps 30 --script res://tools/record_walkthrough.gd -- --profile=mu
```
### 審查中發現並修正
* 只用方向鍵或手把時，人物資料的返回鈕走不到，大字模式的刻度按鈕會跳到下方的主要按鈕。
* 最窄的螢幕加上全部 1000 的能力時，名稱會超出圖形範圍。目前的課程還練不到這麼高。
* 圖例的虛線看起來像實線。
* 多藝人文件原本的帳本摘要無法發現缺漏，改為記錄每週名單，並由開局串到目前。另補上六處遺漏的單人假設。
### 限制與需要決定
* 新人筆記在簽約前維持音量表，比較旗下藝人時才使用雙人雷達圖（已決定）。
* 刻度的選擇在關閉遊戲後回到自動。
* 多藝人的歸屬只記在人物身上（已決定），見 [MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)。
* 帳本是多人存檔的瓶頸，已決定保留最近 8 週明細、52 週的每週摘要與永久的每年摘要，並以每週名單與核對點維持目前的檢查能力，見 [P1.3G-PLAN](docs/P1.3G-PLAN.md)。
### 下一步
已接續 P1.3F-3。

## P1.3F-1 六維能力與混合潛力，2026-12-27，玩家實機驗收通過，已合併（PR #13）
由 P1.3E-4（`28f6f74`）建立分支 `claude/p1-3f-1-abilities`。規則見 [ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)，後續階段的規劃與雷達圖提案見 [P1.3F-PLAN](docs/P1.3F-PLAN.md)。
* 歌藝、演技之外新增舞藝、魅力、口才、創作，九個等級，門檻都在資料中。
* 每一局開始時決定兩位新人的初始值、隱藏潛力與資質，之後不再抽取。人物只指定能力模板，新增人物不必改程式。
* 每次抽取都有自己的亂數來源，名單順序、新增人物與其他亂數都不影響結果。
* 簽約前只有試演揭露的一項，簽約後公開六項。潛力與資質永遠不顯示。
* 存檔第 6 版。第 1 到 5 版都能升級，原本的歌藝、演技、成長與上限不變。升級前的原檔另外永久保留。
* 人物資料、新人筆記與工作室改為顯示六項。正式雷達圖屬於 P1.3F-2。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料、文件一致、420 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|六項範圍、兩端都抽得到、資質比例與各資質的平均潛力|PASS|`test_abilities.gd`、[ABILITY_SIMULATION](docs/ABILITY_SIMULATION.md)，每人 100,000 次|
|九個等級的所有邊界，成長不超過個人上限與 1000|PASS|`test_abilities.gd`|
|相同種子結果相同，不受名單順序、新增人物、其他能力、畫面操作影響|PASS|`test_abilities.gd`、`test_scouting_flow.gd`|
|遇見到結算、存讀檔、重新啟動都不重新抽取|PASS|`test_abilities.gd`、`test_save_migration.gd`|
|Linux 與 Windows 結果相同|PASS|同一個固定指紋，兩邊的 CI|
|第 1 到 5 版存檔升級，含未簽約、談判中、週報、排程與結束|PASS|`test_save_migration.gd`，第 5 版樣本由已核准的 `02da1ed` 寫出|
|簽約前後的資訊隔離|PASS|`test_scouting.gd`、`test_scouting_flow.gd`|
|合約、忠誠度與首月結算不受影響|PASS|`test_month_journey.gd`、`test_loyalty.gd`|
|五種解析度、大字、兩側瀏海|PASS|`test_screen_layout*.gd`、[截圖](docs/images/p1-3f-1)|
|開發端內部審查|PASS|三份獨立審查，成立的意見都已修正，不取代 ChatGPT 的獨立審查|
|測試有效性|PASS|`tools/check_mutations.py`，改動檔案的 330 項全部抓到。過程中兩項漏抓都已補上測試|
|Android 實機|未驗證|需使用者以 APK 確認|

### 因規格修改而替換的測試
|原本的測試|改為|原因|
|---|---|---|
|直接使用歌藝 320、演技 180|`Baseline` 基準角色，數字不變|正式新遊戲改為隨機，手算樣例保留|
|能力超過上限的資料被拒|人物資料不可再寫固定能力，範圍由 `abilities.json` 檢查|能力不再寫在人物資料|
|揭露的數值來自 `Catalog`|來自這一局的 `potential`，並檢查其餘五項仍未知|每局不同|
|畫面不可出現 180、900、500|不可出現這一局任何未公開的能力、六項潛力與資質名稱|範圍更完整|
|舊存檔重新寫出的內容相同|去掉第 6 版新增的欄位後相同|存檔升級|
### 重現
```bash
godot --headless --script res://tools/simulate_abilities.gd -- docs/ABILITY_SIMULATION.md
python3 tools/radar_wireframe.py
tools/capture_all.sh
```
### 審查中發現並修正
* 讀取舊的探索存檔後直接簽約，自動清除探索槽時會刪掉升級前的原檔。現在先保留再清除。
* 新人筆記改為可捲動後，左右方向鍵不能直接在兩位新人之間移動，已恢復。
* 缺少或多出能力的舊存檔會被默默補成正常內容，現在拒絕。
### 限制與需要決定
* 主能力改為 300 到 340 之後，P1.5 預定的對手 380 與 440 分會讓約 7% 與 36% 的開局落敗，需要重新設計。
* 許知遠約 20% 的開局魅力高於演技，約 34% 的開局魅力或口才至少一項高於演技。這是規格的初始範圍重疊的結果，演技的潛力仍至少 900。
* 舊存檔的弱項上限仍為 500，低於新遊戲的範圍，依規格保留。
* 目前只有歌藝與演技課，其他四項要到 P1.3F-4 才能訓練。
* 天賦、雷達圖與六類課程只有規劃，沒有實作。
### 下一步
等待 ChatGPT 審查與玩家試玩。P1.3F-2 與 P1.4 尚未開始。

## P1.3E-4 整合與平衡，2026-12-27，待審查
由已合併的 main（`02da1ed`）建立分支 `claude/p1-3e-4-integration`。只加入整合驗收與經濟比較，**沒有修改任何遊戲規則、數值、畫面或存檔格式**。
|項目|狀態|證據|
|---|---|---|
|兩人八種分成，由真實劇情談成後經營完首月，每一步存讀檔|PASS|`test_month_journey.gd`|
|預覽等於正式結算，雙方所得相加等於總收入，現金與手算相同|PASS|`test_month_journey.gd`|
|合約與忠誠度在首月內不改變|PASS|`test_month_journey.gd`|
|啟動、資料、文件一致與 395 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|手機介面：五種解析度、大字、兩側瀏海、連點、返回鍵|PASS|版面與畫面測試。畫面與實機驗收過的 `4ed1620` 完全相同|
|八種分成的四週經濟與三個改善方案的比較|完成|[ECONOMY_SIMULATION](docs/ECONOMY_SIMULATION.md)|
|12、26、52 週經濟，含訓練優先、高疲勞、資金不足與救援|完成|[ECONOMY_LONG_TERM](docs/ECONOMY_LONG_TERM.md)，結論見 [CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md) 的「長期經濟」|
|是否採用改善方案|不採用|專案擁有者於 2026-12-27 決定維持原有數值|
### 重現
```bash
tools/verify.sh
godot --headless --script res://tools/simulate_contracts.gd -- docs/ECONOMY_SIMULATION.md
godot --headless --script res://tools/simulate_long_term.gd -- docs/ECONOMY_LONG_TERM.md
```
### 限制
* 每週行程與週報的畫面屬於 P1.4，因此四週經營由規則測試驗證，還不能在手機上操作。
### 下一步
以此為基準建立 P1.3F-1 六維能力的獨立分支。

## P1.3E-3 修訂 1：素人分成、議價空間與忠誠度，2026-12-27，已核准並合併
ChatGPT 第一輪審查通過核心架構，專案擁有者決定提高素人合約的公司分成。直接在 PR #11 的分支上修改，審查基準為 `1e53804`。規則見 [CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)。
* 新合約改為公司 50% 到 85%。評價公式、人格、事件記憶、隱藏上限、破裂與修復、防止刷分都不變。
* 開價離上限更遠：江沐禾 10% 到 20%，許知遠 5% 到 15%。說明規劃之後一定能在 3 次內談到上限。江沐禾一次最多退 10%，而且沒聽到規劃就被要求提高較多時會失去耐心。
* 台詞依四個分成區間而不同。談到 75% 以上時，對方會提出問題，玩家必須回答。
* 新增忠誠度，只在簽約成功時依讓利結算一次，不顯示數字，也不影響評價。
* 條款版本化。舊合約維持原本的分成，談到一半的舊談判依舊規則談完，之後才改用新條款，而且每人最多一次。
* 存檔第 5 版。第 1 到 4 版都能升級。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、審稿文件一致、393 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|八種新分成的所有評價邊界，最低 50%、最高 85%|PASS|`test_relationships.gd`、`test_negotiation.gd`|
|兩人八種分成的真實成交與收入|PASS|`test_negotiation.gd`、[NEGOTIATION_ROUTES](docs/NEGOTIATION_ROUTES.md)|
|3 次內可達上限，兩人 20 到 100 分每一個評價|PASS|`test_the_ceiling_is_always_within_three_counters`|
|新合約拒絕 25% 到 45%，舊合約 25% 到 60% 持續有效|PASS|`test_negotiation.gd`、`test_save_codec.gd`、`test_save_migration.gd`|
|忠誠度每一級、只結算一次、讀檔與重試不重複|PASS|`test_loyalty.gd`|
|談判桌、口語、合約、確認視窗與寫入結果一致|PASS|`test_every_share_reads_the_same_everywhere`|
|第 1 到 4 版存檔升級，八種舊合約的分成、帳本與之後的收入|PASS|`test_save_migration.gd`，第 4 版樣本由交付試玩的 `1e53804` 寫出|
|舊談判的條件、次數與耐心不變，不能藉由更新重複取得次數|PASS|`test_contract_terms.gd`|
|五種解析度、大字、兩側瀏海、連點、返回鍵|PASS|`test_screen_layout*.gd`、`test_talks_screens.gd`、[截圖](docs/images/p1-3e-3-r1)|
|開發端內部審查|PASS|兩輪共五份，成立的意見都已修正，不取代 ChatGPT 的獨立審查|
|測試有效性|PASS|`tools/check_mutations.py`，改動檔案的 306 項加上分帳與結算的 18 項，全部抓到。過程中三項漏抓都已補上測試|
|Android 實機|未驗證|需使用者以 APK 確認|

### 因規格修改而替換的測試
|原本的測試|改為|原因|
|---|---|---|
|八種分成 25% 到 60% 的收入、開價、回應、重新開價|50% 到 85%。收入計算另外保留 25% 到 45%|新合約的範圍|
|評價門檻對照|同時檢查新條款與舊條款|舊條款仍供舊存檔使用|
|`test_only_the_lowest_share_cannot_cover_rent`|`test_only_the_oldest_lowest_share_cannot_cover_rent`|新合約不再有付不出租金的分成|
|談判桌最低 25% 並提醒租金|最低 50% 沒有提醒。舊談判仍為 25% 到 60% 並提醒|移除新合約的警告，保留舊存檔的處理|
|`test_the_two_people_negotiate_differently`|改以新條款的幅度檢查，另加「沒有說明規劃時失去耐心」|談判個性調整|
|`test_reads_the_recorded_schema_4_files`|`test_reads_every_recorded_schema_4_file`，樣本由 2 份增加為 15 份|第 4 版已成為舊版本|
|40% 的標準攻略與單週樣例|不變，改以舊條款簽約|保留原始規則的驗收結果|

### 經濟
租金、課程費用、工作收入與成長都沒有修改。四週結果見 [ECONOMY_SIMULATION](docs/ECONOMY_SIMULATION.md)。標準攻略四週後的現金由原本 40% 的 64,000 元，變成 50% 的 76,000 元到 85% 的 118,000 元，首月壓力明顯降低。改善方案列在 [CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md) 的「經濟影響」，等待審查，沒有實作。
### 錄影
[江沐禾談到 85%](docs/videos/p1-3e-3-r1/talks-mu.mp4)、[許知遠談到上限後讓利到 75%](docs/videos/p1-3e-3-r1/talks-yuan.mp4)。以固定影格輸出，不代表手機的流暢度，圓圈是錄影時標示的點擊位置。
### 重現
```bash
godot --headless --script res://tools/negotiation_routes.gd -- docs/NEGOTIATION_ROUTES.md
godot --headless --script res://tools/simulate_contracts.gd -- docs/ECONOMY_SIMULATION.md
tools/capture_all.sh
```
### 途中發現並修正的既有問題
* 換場恰好在按下返回鍵的同一格結束時，動畫中按的返回鍵會生效，把玩家帶回上一頁。這是 P1.3E-2 修訂 1 就存在的問題，Windows CI 的一次失敗讓它現形。改為按下當時就決定能不能返回，重現用的探針由 316 次中 13 次出錯變成 236 次中 0 次。
* 測試依檔名分組執行，較慢的檔案剛好同組時，在較慢的 Windows 機器上會超過 300 秒。改為每個檔案各自一個程序，沒有減少測試或放寬上限。
* 變異檢查會把測試的輸出全部讀進記憶體，遇到無限輸出的改動會耗盡記憶體。改為逐行判斷。
### 限制
* 變異檢查分兩批執行，之後又改過的檔案以新版重跑，沒有在最終版本一次全部重跑。
* 忠誠度目前只影響台詞與印象。續約、挖角與離職都沒有實作。
* 每週行程、預覽與週報的畫面屬於 P1.4，還沒有開放，收入整合由自動測試與模擬驗證。
* 答應過的事只是劇情約定，沒有數值效果。
* 未來各階段的合約制度只寫入 [CONTRACT_ROADMAP](docs/CONTRACT_ROADMAP.md)。
### 下一步
2026-12-27 玩家實機驗收通過，ChatGPT 複審通過，以 Merge Commit `02da1ed` 合併 PR #11。

## P1.3E-3 動態合約談判，2026-12-26，第一輪審查通過，數值由修訂 1 取代
由已合併的 main（`00e3efa`）建立分支 `claude/p1-3e-3-negotiation`。規則見 [CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)。
* 人格、關係、做過的承諾與看過的劇情，決定對方的開價、態度與願意接受的分成。上限不顯示，也不自動套用。
* 談判桌可以接受、提高、讓利、問顧慮、談培養方向、暫緩與結束。每次開價最多 3 次反提案。
* 次數由談判經過推導，離開、換日、結束後重談與讀自動存檔都不會回復。只有在談判以外加深關係，對方才重新開價。
* 八種分成都真的影響收入。預覽、結算、週報與帳本使用同一個分帳函式。
* 存檔第 4 版。第 1 到 3 版都能升級，已簽約的維持公司 40%，帳本不變。

### 八種分成的實際成交
兩人都有由真實劇情談成 25% 到 60% 的路線，簽約後的打工、預覽、週報與帳本都以該比例計算。完整對話與收入見 [NEGOTIATION_ROUTES](docs/NEGOTIATION_ROUTES.md)。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、審稿文件一致、361 項測試、18 項金鑰測試|PASS|`tools/verify.sh`|
|開價、每一種回應、三次用完、破裂、重談、重新開價、收回條件|PASS|`test_negotiation.gd`，含 300 局隨機操作後檢查全部保證|
|八種分成的成交與收入，兩位新人|PASS|同上，以真實劇情談成後排入工作|
|離開、換日、結束、強制關閉與讀檔都不回復次數|PASS|同上、`test_talks_screens.gd`、`test_game_service.gd`|
|開價與談判桌不洩漏上限|PASS|同上|
|第 1 到 3 版存檔升級，已簽約維持 40%，帳本不變|PASS|`test_save_migration.gd`，第 3 版樣本由合併後的 main 寫出|
|連點、返回鍵、鍵盤與手把、存檔失敗與重試|PASS|`test_talks_screens.gd`|
|五種解析度、大字、兩側瀏海|PASS|`test_screen_layout.gd`、[截圖](docs/images/p1-3e-3)|
|開發端內部審查|PASS|三輪共十份，成立的意見都已修正，不取代 ChatGPT 的獨立審查。第二輪有一份的工作副本中途被誤刪，第三輪已重做|
|測試有效性|PASS|`tools/check_mutations.py`，這次改動的檔案共 313 項，全部抓到。過程中有 14 項漏抓，13 項補上測試，1 項是執行不到的程式，已移除|
|Android 實機|未驗證|需使用者以 APK 確認|

錄影：[江沐禾](docs/videos/p1-3e-3/talks-mu.mp4)、[許知遠](docs/videos/p1-3e-3/talks-yuan.mp4)，以固定影格輸出，不代表手機的流暢度。圓圈是錄影時標示的點擊位置。

重現審稿文件：
```bash
godot --headless --script res://tools/negotiation_routes.gd -- docs/NEGOTIATION_ROUTES.md
tools/capture_all.sh
```
### 限制
* 每週行程、預覽與週報的畫面屬於 P1.4，還沒有開放。因此收入整合目前只能由自動測試與上述文件驗證，試玩時看得到的是談判桌與合約上的試算。
* 答應過的事只是劇情約定，沒有數值效果，合約上已標明。
* 讓利不會增加好感，續約與違約也沒有實作，都列在 [BACKLOG](BACKLOG.md)。
* 變異檢查分批執行，後來又改過的檔案以新版重跑，沒有在最終版本把全部項目一次重跑。
* 公司名稱暫用「二樓經紀」，在 `data/world.json` 可以直接修改。
### 下一步
等待 ChatGPT 獨立審查與玩家試玩。P1.3E-4 與 P1.4 尚未開始。

## P1.3E-2 深度劇情與準備期日期，2026-12-26，已合併
ChatGPT 複審通過，玩家以 `658876d` 完成 Android 實機試玩並確認滿意。依序以 Merge Commit 合併，每一步都確認 HEAD 與核准版本相同、CI 通過、沒有未解決的意見與衝突。
|PR|核准的 HEAD|合併後的 main|
|---|---|---|
|#7 P1.3C 正式探索|`f38274d`|`0fa9ff5`|
|#8 P1.3D 探索自動存檔|`5e28079`|`b21c864`|
|#9 P1.3E-1 人格與關係|`2a245fb`|`d951b00`|
|#10 P1.3E-2 深度劇情與轉場|`658876d`|`00e3efa`|

每次合併後，main 的檔案內容與該 PR 的核准版本完全相同。合併後的內容重跑 `tools/verify.sh`，311 項測試與 18 項金鑰測試全部通過。

### 修訂 1，2026-12-26
ChatGPT 審查 `bfd8134`：劇情方向、人物設定、分支、準備期與新人筆記通過。玩家反映斜切翻頁的轉場不舒服，因此優先修改。
* 移除斜切遮幕，改為交叉淡化。背景相同時不動，新舊文字不交疊，只有結束今天會變暗。時間集中在 `Motion`，見 [UI_DESIGN](docs/UI_DESIGN.md)。
* 設定新增「轉場效果：柔和／關閉」，存在裝置設定，與遊戲存檔無關。
* 柔和與關閉都保留連點、確認鍵與返回鍵的保護。彈窗剛開啟時的連點也不算確認。
* 查證合約銜接時發現兩個問題，都已修正：
  * 評價不到 20 時原本仍可簽約。現在由規則層拒絕，由對方親口說明。
  * 冒犯到底並用完修復劇情後，評價永遠停在 0 到 2。新增每天一次的「重新來過」，3 天可回到願意談，只到最低的 25%，不能刷分。
* 八種分成上限在兩人身上都有實際路線，見 [STORY_ROUTES](docs/STORY_ROUTES.md)。

#### 轉場比較
|項目|修改前|柔和|關閉|
|---|---|---|---|
|地圖到河岸廣場|520 毫秒，中間約 300 毫秒看不到畫面|250 毫秒，背景始終看得見|立即|
|整段貼圖記憶體峰值|44.8 MB|44.9 MB|44.8 MB|
|回到工作室後的貼圖|28.8 MB|28.8 到 29.0 MB，連續 8 輪沒有累積|28.8 MB|
|工作室到地圖，最長一格|115 毫秒|127 毫秒|125 毫秒|
|地圖到河岸廣場，最長一格|136 毫秒|133 毫秒|134 毫秒|
|河岸廣場到對話，最長一格|50 毫秒|49 毫秒|35 毫秒|
|結束今天，最長一格|82 毫秒|91 毫秒|87 毫秒|

以 `tools/measure_transitions.gd` 在雲端以 1600×720 軟體繪圖量測，每項各一次，只供前後比較，不代表手機。最長的一格都是載入新畫面，發生在動畫開始之前。記憶體峰值出現在新舊兩張背景同時存在時，修改前只有一格，柔和模式最長 0.25 秒。
#### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、劇本文件一致、311 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|柔和模式：時間、背景不動、文字不交疊、不變亮、不移動縮放|PASS|`test_transitions.gd` 逐格檢查，錄影與逐格圖|
|關閉模式：立即切換，仍擋住連點、確認鍵與返回鍵|PASS|同上，以真實點擊與按鍵事件|
|載入較慢時動畫不被跳過，保護時間不提早結束|PASS|同上，模擬載入停頓 0.26 秒|
|設定重新啟動後仍有效，舊設定檔使用預設，存檔格式不變|PASS|同上，以及既有的存檔樣本測試|
|評價不到 20 無法簽約，任何低點都回得來，不能刷分|PASS|`test_full_story.gd`，含每人 60 條偏向冒犯的路線與全部見底|
|八種分成上限都走得到|PASS|同上|
|手把 A 確認、B 返回|PASS|同上，以手把按鍵事件。先前的版本只有方向鍵有作用，實體手把未驗證|
|獨立審查|PASS，屬實的問題都已處理|第一輪轉場、規則、劇本與規格三個角度，修正後再複查一輪。Codex 的意見已修正|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的 191 項全部抓到。第一輪有 5 處測試缺口與 5 項逾時，補上測試與迴圈上限後重驗通過|
|Android 實機|PASS（使用者回報）|使用者於 2026-12-26 以 `658876d` 的固定簽章 APK 試玩，新版轉場與遊戲體驗滿意。探索自動存檔已在 P1.3D 實機驗證通過|
|實體手把|未驗證|只以模擬的手把按鍵事件測試|

錄影：[柔和](docs/videos/p1-3e-2-r1/soft.mp4)、[關閉](docs/videos/p1-3e-2-r1/off.mp4)、[修改前後並排](docs/videos/p1-3e-2-r1/before-after.mp4)、[逐格比較](docs/videos/p1-3e-2-r1/frames.jpg)。每段 41.6 秒，以固定影格輸出，可確認動畫內容，不代表手機的流暢度。圓圈是錄影時標示的點擊位置，遊戲中沒有。
### 首次交付（`bfd8134`）
以下為修訂前的結果，節點數已更新。
分支 `claude/p1-3e-2-story`，建立在 P1.3E-1（`2a245fb`）之上。
### 完成範圍
* 兩位新人的完整劇本，取代 P1.3C 的短劇情。江沐禾 448 個節點、有影響的選擇 36 個。許知遠 408 個節點、有影響的選擇 31 個。見 [完整劇本](docs/STORY_SCRIPT.md)、[分支流程圖](docs/STORY_FLOW.md)、[三種相處方式的實際對話](docs/STORY_ROUTES.md)。
* 角色會主動提問、拒答私事、主動邀約，並記得玩家做過的事。道歉時會說出真正得罪對方的那句話。
* 開業準備期：畫面顯示「準備期 第 N 天」，由玩家決定何時結束今天。不花錢、不算養成週數，換日前先存檔。角色依實際相隔天數說「昨天」「前幾天」或「上次」。
* 對話可回顧紀錄、快轉讀過的台詞、調整文字速度。選項在整句出現後才開放。
* 新人筆記顯示已知情報與目前印象，不顯示任何關係數值。
* 背景設定合併到 GDD、人格資料、地圖文字與邀約台詞。後續構想寫入 [BACKLOG](BACKLOG.md)。
### 隱藏故事
|故事|條件|內容|
|---|---|---|
|江沐禾：五萬元|第一次深談之後，信任達 64，沒有未修復的失望|唱片公司先要求改歌名，後來出價買斷並要她放棄署名|
|江沐禾：在工作室錄音|流言事件之後，信任達 64，沒有未修復的失望|她主動邀約，並露出熟悉後的另一面|
|江沐禾：公車站|錄音之後，信任達 76，沒有未修復的失望|外婆與歌名的由來|
|許知遠：舊節目單|第一次深談之後，信任達 72，沒有未修復的失望|頂替主角的那四分鐘|
|許知遠：坐在媽媽旁邊|順位的衝突之後，信任達 76，沒有未修復的失望|他邀請玩家陪媽媽看最後一場|

隨意回答時約三到四成的人會看到，用心相處都看得到。每個故事都不會因為等待而解鎖。
### 重現指令
```bash
tools/verify.sh
tools/capture_all.sh        # 重新產生截圖，需要 Xvfb 與 Pillow
python3 tools/build_story_script.py
godot --headless --script res://tools/story_routes.gd -- docs/STORY_ROUTES.md
```
畫面在 [docs/images/p1-3e-2](docs/images/p1-3e-2)。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、劇本文件一致、285 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|高、中、低關係路線|PASS|`test_full_story.gd`。用心相處 60%、普通相處 45%、一再冒犯會被暫時拒絕|
|每句台詞都走得到、每天最多一段、等待與重複沒有好處|PASS|同上|
|中途離開一定能接著看完，不會遺失隱藏故事|PASS|同上，兩人各 60 次隨機離開|
|準備期日期與存檔|PASS|`test_scouting_flow.gd`、`test_save_codec.gd`、`test_save_migration.gd`。第 1、2 版存檔接續新劇情，不必重做試演|
|回顧不改變遊戲狀態、快轉停在沒讀過的台詞或選擇|PASS|`test_scouting_flow.gd`|
|大字模式加瀏海時，全部台詞與選項放得下|PASS|`test_screen_layout.gd` 逐句檢查|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的規則、存檔與畫面共 289 項全部抓到。過程中找到 13 處測試缺口或無上限的測試迴圈，都已補上並重新確認|
|獨立審查|PASS，屬實的問題都已處理|共三輪：規則與存檔、介面、劇本、規格，最後一輪以真實輸入事件由標題玩到簽約。Codex 的意見已修正並結案|
|首次體驗 8 到 15 分鐘|推估|單一角色單次約 2,000 到 3,300 字加上選項，以每分鐘約 350 字估算為 7 到 12 分鐘。需玩家試玩確認|
|Android 實機|PASS（使用者回報）|使用者於 2026-12-26 以修訂 1 的 `658876d` 實機驗證通過|
### 審查後的主要修正
* 說錯話後中途離開，條件改變會讓那一段永遠看不完。現在一定先接續沒看完的段落。
* 文字還在出現時按下去，或連點兩下，會直接替玩家選定選項。現在整句出現並稍待片刻後才能選。
* 方向鍵與手把只能選第一個選項。現在每個選項、「紀錄」與「快轉」都到得了。
* 角色提到玩家沒做過、沒聽過的事，或前後時間與道具對不上，共五十多處，逐條修正。
* 一句空泛的稱讚也會讓角色心灰意冷。現在只有明顯的冒犯才算失望。
* 多數路線原本看不到相隔天數的差別。現在隔一天、四天、一個月都不同，由測試檢查。
### 記錄的假設
* 每位新人每天最多推進一段新劇情，同一天可以兩位都聊。
* 沒有天數上限，也不會因為久沒拜訪而扣分。
### 限制
* 節點數超過規格的每人 200 到 300 個、合計 400 到 600 個，原因是大量台詞依選擇與日期分支。單次路線的閱讀量在規格內。
* 表情仍使用預設立繪，等待 ChatGPT 的十張表情。媽媽沒有立繪，她說話時畫面不顯示許知遠。
* 簽約仍固定 40%，動態分成屬於 P1.3E-3，尚未開始。
### 下一步
已通過審查並合併，接著進行 P1.3E-3。
## P1.3E-1 人格與關係系統，2026-12-26，已合併
分支 `claude/p1-3e-relationships`，建立在 P1.3D 之上。分析、計畫、經濟模擬與待確認事項見 [P1.3E-PLAN](docs/P1.3E-PLAN.md)。
### 完成範圍
* 兩位新人的完整人格資料，以及對 30 種做法各自的反應，見 [RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)。程式沒有依名字的分支。
* 六項隱藏關係數值、事件記憶、失望與修復、防止刷分，以及整數計算的合約評價與分成上限。
* 劇情新增七種條件與兩種效果，支援四個選項與玩家自己的台詞。影響關係的選擇以第一次為準。
* 存檔升級到第 3 版。第 1、2 版都能讀取，不必重做試演或重新簽約。
* 兩人各一段新版相遇與再訪的樣章，以正式規則檢查過。已在 P1.3E-2 併入[完整劇本](docs/STORY_SCRIPT.md)。
* 八種分成的經濟模擬，沒有修改任何經濟數值。
### 遊戲內的變化
目前劇情還沒有標示做法，因此玩家看到的內容與 P1.3D 相同，簽約仍為 40%。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、249 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|相同做法、不同人物與不同順序的反應|PASS|`test_relationships.gd`|
|評價公式與全部門檻邊界|PASS|同上，以手算數字固定|
|高、中、低評價與拒絕都走得到，兩人的攻略不通用，對誰都客氣也不划算|PASS|同上|
|中途離開再重來，不能多拿任何效果|PASS|同上，以及 `test_scouting_flow.gd` 的按鈕操作|
|關係數值不出現在任何畫面|PASS|`test_scouting_flow.gd`，只改變數值時各畫面文字完全相同|
|第 1、2、3 版存檔樣本|PASS|`test_save_migration.gd`|
|樣章的 24 條路線、每句台詞都走得到、再訪記得第一次的選擇|PASS|`test_relationships.gd`|
|樣章在大字模式加瀏海下放得下|PASS|`test_screen_layout.gd`|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的 15 個檔案全部抓到，包含權重、門檻、喜好交換、戒心方向、重複刷分與存檔欄位|
|獨立審查|PASS，屬實的問題都已處理|技術、劇情、平衡與規格四個角度，修正後再由新的審查者複查一次|
|劇情風格|已確認|玩家與 ChatGPT，2026-12-26|
### 審查後的主要修正
* 中途離開再重來，可以把每條分支的好感都拿一遍。現在會留下記憶的場景重看時，完整重演當時的路線，略過的節點也記在存檔，並以 150 組隨機改寫的劇情驗證。
* 會留下記憶的場景若含有可以反悔的問題，選錯一次就再也無法簽約。驗證器要求這類場景每條路線的結果相同。
* 對誰都說客氣話，九句內就能得到 55%。加入接近頂點的遞減，並讓反應更依個性。
* 小小得罪再道歉反而加分。現在最多補回失去的 80%。
* 樣章依查證結果修改，包含冷淡與親切的台詞接連出現、答非所問、選項與計分不符，以及台灣不自然的用語。
### 限制
* 不建議單獨發布給玩家：目前劇情沒有標示做法，探索不會累積關係，見計畫文件。
### 下一步
確認計畫文件列出的四件事後，開始 P1.3E-2。
## P1.3D 探索自動存檔，2026-12-26，已合併
分支 `claude/p1-3d-explore-autosave`，建立在尚未合併的 P1.3C（`f38274d`）之上。
### 完成範圍
* 新增探索專用的自動存檔槽，與正式自動存檔互不覆蓋。每次遇見、觀察、交談、試演或做出選擇的當下寫入。
* 切到背景、關閉視窗或回標題前，補存還沒寫入的已讀紀錄。
* 簽約並成功寫入正式自動存檔後，才清除屬於這一局的探索存檔。
* 新遊戲分別提醒兩份自動存檔。寫入持續失敗時只提醒一次，不打斷劇情。
* 存讀檔畫面改為五個欄位。存檔格式不變，仍為第 2 版。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、209 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|探索存檔不影響正式自動存檔與它的備份|PASS|`test_game_service.gd` 比對檔案內容|
|對話途中突然關閉後接續|PASS|`test_scouting_flow.gd`，只留下磁碟上的檔案後重新開啟|
|切到背景與關閉視窗|PASS|同上，以系統通知模擬|
|簽約存檔失敗時保留探索存檔|PASS|注入寫入失敗，再重試|
|程序強制終止|PASS，48 次|`tools/test_save_kill.sh`|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的 7 個檔案全部抓到|
|獨立審查|PASS，7 項問題已修正|刪除後誤報已保存、選擇寫入失敗沒有補存、讀取別局探索時沒有提醒、同一局的探索存檔殘留、換局後不再提醒失敗、一個欄位讀不出來時漏掉另一個的取代提醒、離開時寫入失敗到標題才說明|
|手機切到背景與強制關閉|PASS（使用者回報）|使用者完成 Android 實機驗證，2026-12-26 回報通過|
### 限制
* 兩個自動槽各只有一份，新遊戲會先後取代它們。
### 下一步
等待審查。P1.3E 的分析、計畫與劇情樣章見 [P1.3E-PLAN](docs/P1.3E-PLAN.md)。
## P1.3C 探索、試演與正式簽約，2026-12-26，已合併
分支 `claude/p1-3c-scouting`，由含 P1.3B 的 `main` 建立。
### 完成範圍
* 玩家可以由開始遊戲走到正式簽約：開場、探索、相遇、觀察、交談、試演、比較、簽約、回到工作室、存檔。兩條角色路線都完整。
* 觀察與交談順序不限。可重複拜訪、婉拒後再回來、兩位都試演後再決定。探索不花錢也不過週。
* 逐步揭露：外表、線索、個人資料、主能力，簽約後才全部公開。沒揭露的能力顯示「？」，潛力上限不出現在任何畫面。
* 資料驅動的對話系統，26 個場景、123 個節點，只接受白名單條件與效果。
* 正式簽約由規則層把關，必須先完成試演且只能一次。另一位加入岸線娛樂。成功後自動存檔，失敗時說明原因並可重試。
* 簽約後的工作室顯示藝人、能力、疲勞、資金、週次與對手。兩個地點與兩人的台詞隨身分改變。
* 新增「新人筆記」並排比較兩位新人。
* 存檔升級到第 2 版。第 1 版的五種階段都能讀取，不必重新簽約。
* 移除畫面上的原型標示。每週行程仍標示未開放。

設計見 [SCOUTING_SYSTEM](docs/SCOUTING_SYSTEM.md) 與 [DIALOGUE_SYSTEM](docs/DIALOGUE_SYSTEM.md)。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py    # 約數十分鐘，需要 Python 3 與 JDK
tools/capture_all.sh        # 重新產生截圖，需要 Xvfb 與 Pillow
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、187 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|兩條完整路線、不同順序、比較、婉拒、返回、略過|PASS|`test_scouting_flow.gd` 以按鈕操作，`test_scouting.gd` 檢查規則|
|未知能力保護|PASS|逐一檢查簽約前各畫面的文字|
|重複試演與重複簽約|PASS|能力、金錢與標記不變，只簽約與存檔一次|
|自動存檔失敗與重試|PASS|注入寫入失敗，再恢復|
|各階段存讀檔|PASS|七個階段存檔、回標題、讀回後完全相同|
|第 1 版存檔升級|PASS|`test_save_migration.gd`，樣本由 P1.3B 的程式寫出|
|所有台詞在大字模式與兩側瀏海下放得下|PASS|`test_screen_layout.gd` 逐句檢查|
|測試有效性|PASS|`tools/check_mutations.py` 改壞 173 處，全部抓到。首次隔離執行時漏掉 6 處：補上 5 處測試，移除 1 處多餘的檢查，並重跑受影響的檔案|
|手機上的完整遊玩|PASS（使用者回報）|使用者於 2026-12-26 以 `f38274d` 的 APK 實機驗證通過|
### 新舊測試對照
P1.3B 的 144 項中，139 項保留。以下 5 項只描述原型行為，由正式流程取代：
|移除|取代|
|---|---|
|`test_plays_from_title_to_contract_for_both_artists`|`test_full_game_from_title_to_signed_studio`，並真正簽約與存檔|
|`test_skipping_dialogue_keeps_the_final_choice`|`test_skipping_reaches_the_same_result` 等 3 項|
|`test_signed_game_cannot_sign_again`|`test_signing_twice_is_impossible`、`test_places_and_people_change_after_signing`|
|`test_restarting_clears_prototype_progress`|`test_starting_over_forgets_the_previous_exploration`|
|`test_story_only_refers_to_existing_content`|`test_world_and_story_only_refer_to_existing_content`|

其他測試改為先完成試演再簽約，斷言不變。存檔欄位的測試加入第 2 版的欄位。
### 畫面
`docs/images/p1-3c/`，由遊戲實際渲染：[探索與揭露](docs/images/p1-3c/overview-scouting.jpg)、[試演與簽約](docs/images/p1-3c/overview-signing.jpg)、[20:9](docs/images/p1-3c/overview-2400x1080.jpg)。單張在 `1280x720/` 與 `2400x1080/`。
### 工具修正
變異檢查平行執行時共用同一個 `user://`，測試會互相刪除存檔，可能把干擾誤判成抓到改動。現在各自使用獨立目錄。先前階段的結果可能因此偏樂觀，這次已連同舊項目全部重跑。
### 限制
* 探索途中不會自動存檔，由 P1.3D 補上。
* 十張表情尚未交付，劇情已指定表情，畫面一律顯示原圖的神情。
* 簽約成功劇情只播放一次。播放途中關閉遊戲，重開後不會補播，簽約不受影響。
* 沒有聲音，試演以文字演出。
### 下一步
等待獨立審查。之後的順序見 [BACKLOG.md](BACKLOG.md)。
## P1.3B 第一輪正式美術整合，2026-12-26，審查通過，已合併
分支 `claude/p1-3b-art-integration`，PR #6，合併提交 `d1b8e5b`。
### 完成範圍
* 使用者核准的七張原圖全部進入遊戲：五張場景、江沐禾與許知遠的全身立繪。原圖保存在 `art_sources/p13b/`，校驗碼由測試檢查。
* 背景逐像素保留，依螢幕比例只裁上下，不拉伸。人物清理 Alpha 並平移到規格畫布，不縮放。
* 地圖圖釘、站位、人物大小、半身構圖與裁切焦點，全部依正式圖重新校準。
* 腳下改為淡出的影子。直接壓在場景上的亮色文字加上描邊，地圖上緣加深。
* 移除不再使用的占位背景、人物、表情與頭像。「占位美術」字樣改為「畫面原型」。
* 存檔票根的頭像在正式頭像交付前，由全身立繪裁出臉部。
### 素材處理
|素材|原圖|遊戲使用|打包後|
|---|---|---|---|
|標題、經紀公司、城市地圖、河岸廣場、小劇場|1672×941 PNG|1672×941 無損 WebP，像素相同|569～1062 KB，品質 0.95，PSNR 34.6～41.9 dB|
|江沐禾、許知遠|1024×1536 PNG，含 Alpha|1136×1704 無損 WebP，原生像素|1054、782 KB，無損|

不放大到 2048×3072 或 3200×1440 的理由見 [ART_DIRECTION](docs/ART_DIRECTION.md)。
### 重現指令
```bash
tools/verify.sh
python3 tools/art/build_official_art.py   # 由原圖重新產生素材，需要 Pillow 與 numpy
tools/capture_all.sh                      # 重新產生截圖，需要 Xvfb 與 Pillow
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、144 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|原圖未改動，背景逐像素相同，人物可見像素相同|PASS|`test_art_assets.gd`|
|日後交付表情的流程|PASS|在獨立副本照文件加入試驗表情，測試通過。直接放入未處理的原圖會被擋下。試驗圖沒有提交|
|去背、頭頂、腳底與臉部定位|PASS|`test_art_assets.gd`，並在白、黑、灰、深藍、酒紅與兩個場景上實際檢查|
|五種解析度、大字模式、兩側瀏海|PASS|`test_screen_layout.gd`，新增頭頂與雙腳檢查|
|換場沒有白閃或空白|PASS|逐格檢查三次換場的畫面亮度|
|離開畫面後釋放大型圖片|PASS|`test_screen_flow.gd`，每個畫面只保留自己的背景與人物|
|原圖不打包|PASS|列出 APK 內容，沒有 `art_sources` 與已移除的占位圖|
|Debug APK|PASS（雲端本機）|55.15 MB，P1.3A 為 53.29 MB，增加 1.86 MB|
|測試有效性|PASS|`tools/check_mutations.py` 新增 5 處改動，全部抓到|
|實機操作與畫面|PASS（使用者回報）|使用者於 2026-12-26 以 `9026e1e` 的 APK 實機驗證通過，沒有量測數據|
### 貼圖記憶體
`tools/measure_art.gd` 在雲端以 1600×720 軟體繪圖量測，含字型，供前後比較，不代表手機。
|畫面|P1.3A|P1.3B|
|---|---|---|
|標題|36.7 MB|21.8 MB|
|城市地圖|37.2 MB|22.5 MB|
|河岸廣場與江沐禾|101.4 MB|32.5 MB|
|資料卡|104.8 MB|38.3 MB|
|存檔（兩張頭像取自全身立繪）|51.7 MB|48.5 MB|

換頁時間多在 80～135 毫秒，與 P1.3A 相同或更短，發生在幕遮住畫面時。
### 畫面
`docs/images/p1-3b/`，由遊戲實際渲染：`1280x720/`、`2400x1080/`、`3088x1440/` 各 13 個主要畫面。
* 總覽：[16:9](docs/images/p1-3b/overview-1280x720.jpg)、[20:9](docs/images/p1-3b/overview-2400x1080.jpg)、[S23 Ultra](docs/images/p1-3b/overview-3088x1440.jpg)
* 檢查：[前後比較](docs/images/p1-3b/before-after.jpg)、[去背](docs/images/p1-3b/cutout-check.jpg)、[臉部與細節](docs/images/p1-3b/character-details.jpg)、[地標定位](docs/images/p1-3b/landmarks.jpg)
### 限制
* 十張表情與兩張頭像尚未交付。對話中的表情指定不變，畫面一律顯示原圖的神情。
* S23 Ultra 上背景放大約 1.85 倍、半身約 1.9 倍，近看比原生解析度柔和。
* 20:9 看不到圖片上下約 20%：地圖上緣的演唱會場館被裁掉，其餘重點都保留。
* 打包後的背景為有損壓縮，肉眼難以分辨。
## P1.3A UI 架構、美術規格與畫面原型，2026-12-26，審查通過，已合併
分支 `claude/p1-3a-ui-prototype`，PR #5，合併提交 `d891571`。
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
開場、地點、對話與人物介紹使用原型文字。簽約只有畫面，不呼叫簽約指令，也不存檔。每個畫面上方都標示「畫面原型・占位美術」，P1.3B 起改為「畫面原型」。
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
|只用鍵盤操作、連按確認鍵|PASS|`test_screen_flow.gd`。手把的 A 與 B 當時沒有作用，P1.3E-2 修訂 1 才補上|
|恢復來源的票根、確認、取消與讀取|PASS|`test_saves_screen.gd`，使用真實的損壞與中斷檔案配置|
|匯出後的檔案能開啟所有畫面|PASS|雲端匯出後逐一開啟，37 項素材都能載入|
|Debug APK 建置、固定金鑰簽章、無網路權限|PASS（雲端本機）|53 MB，使用 Ubuntu 的 apksigner|
|測試有效性|PASS|`tools/check_mutations.py` 新增 30 處 UI 改動，全部抓到|
|實機的觸控、返回鍵、瀏海、螢幕翻轉、流暢度、飛航模式、存讀檔、背景恢復、覆蓋安裝|PASS（使用者回報）|使用者於 2026-12-26 以 P1.3A 的 APK（`5993992`）實機確認全部正常，沒有量測數據|
|由 `5993992` 更新到 `1b11890`，覆蓋安裝與存檔保留|PASS（使用者回報）|使用者於 2026-12-26 實機確認|
|恢復來源提示與換場期間的按鍵攔截在實機的表現|未驗證|難以在手機上觸發，由自動測試涵蓋|
### 畫面
`docs/images/p1-3a/`，全部由遊戲實際渲染，使用軟體繪圖。
* [16:9 總覽](docs/images/p1-3a/overview-16x9.png)、[20:9 總覽](docs/images/p1-3a/overview-20x9.png)
* `16x9/`、`20x9/` 為每個畫面的單張截圖，`s23-ultra-large-text/` 為 3088×1440、大字模式與模擬前鏡頭。
### 限制
* 人物資料直接顯示能力，尚未做試演揭露的流程。
* 沒有聲音，也沒有人物動態。
* 截圖使用軟體繪圖，顏色與手機可能略有差異。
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
