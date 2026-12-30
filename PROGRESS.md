# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`5bef67195c2a4aecbcd2fa4634bf64a40b2b7979`，SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）、ART-OPT-002 到 004（PR #20、#21、#23）、ART-OPT-004B（PR #31）、SAVE-005 設計（PR #30）與 SAVE-005A（PR #33）已合併，存檔第 10 版，最低支援第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4B 查詢與保存，2026-12-30，待審查
PR #35，疊在 P1.4A（PR #32）之上，已同步到 main `5bef671`。**沒有改變存檔格式、遊戲規則與平衡數值，沒有新的畫面。** 前一次的紀錄見 [P1.4A](docs/progress/P1.4A.md)。
### 完成範圍
* `GameSession` 新增每週行程、預覽與週報需要的唯讀查詢，契約見 [P1.4B-QUERIES](docs/P1.4B-QUERIES.md)。`check_plan` 改用 `plan_problems`，供 SAVE-005C 沿用。
* 簽約後換頁、進入背景與關閉遊戲時，保存排程草稿與劇情。寫入失敗的進度在下一個保存點補存，跨過一週也一樣。
* 讀取的進度會取代自動槽裡排好的行程時先提醒，包含同一週的另一份草稿與前一週的週報。
* `opening.json` 的活動加入名稱，排練標示為暫時不列為選項（P4-D3）。
### 重現指令
```bash
tools/verify.sh
tools/test_save_kill.sh
tools/check_mutations.py services/game_service   # 其他受影響的檔案見 PR
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|實作前|RED|查詢 23 項中 19 項失敗，保存 9 項中 8 項失敗，畫面 6 項全部失敗。審查找到的缺陷也都先以測試重現|
|實作後|GREEN|`test_week_queries` 27 項、`test_draft_saving` 18 項、`test_progress_screens` 6 項、`test_content` 新增 1 項|
|`tools/verify.sh`|PASS|本機 Linux，681 項測試（main 628 項）與 18 項金鑰測試|
|`tools/test_save_kill.sh`|PASS|本機 Linux，每週三個保存點（草稿、結算、關閉週報），48 次強制終止全部可以接續，其中 3 次由備份或中斷的新檔恢復。升級途中 48 次，原檔沒有遺失|
|變異檢查|PASS|本機 Linux，受影響的 14 個檔案共 322 項，未抓到 0 項。分批執行，抓到的項目遇到第一個失敗就停止|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
沒有新畫面。工作室返回標題的說明與存讀檔的提醒文字有修改。
### 限制
* 非預期終止只保證回到最後一個成功的保存點。
* 讀檔仍然一律回工作室，重看簽約劇情只有查詢沒有入口，都由 P1.4C、P1.4D 完成。
* 變異檢查原本把 `game_session.gd` 的每一項改動都誤判成抓到：`test_radar_chart` 沒有還原模擬瀏海，與 `test_talks_screens` 一起執行必定失敗。已修正，工具也改為先確認未改動時會通過。**main 先前對 `game_session.gd` 與 `profile_screen.gd` 的變異檢查結論因此不可靠**，前者已重跑，並補上 3 項真正沒被抓到的測試。
* 模擬兩側瀏海時，談判桌的「反提案」按鈕寬度會隨分成在 200 與 206 像素之間改變。P1.3 既有的情況，沒有修正。
* 設定與已讀紀錄的安全寫入、標題的版本文字建議另開獨立 PR。
## 最近一次更新，存檔工作線：SAVE-005A 原檔保留與已發布 ID 的保護，2026-12-30，已合併（PR #33）
由 main `3a35b89` 建立。**存檔仍是第 10 版，內容版本不變，沒有加入任何正式的升級步驟。** 沒有修改遊戲規則、數值、資料與凍結樣本。
### 完成範圍
* **升級前原檔的保留**：`SaveStore._keep_original` 改為與封存副本共用 `_keep_copy`。既有的檔案一律不移除不覆寫；讀不到就失敗；內容不同改用下一個名稱；新副本必須重讀沒有錯誤而且逐位元組相同。保留不成就不寫入新格式。
* **已發布的持久化 ID**：`tests/fixtures/published_ids.json` 登記 11 類 ID，`tests/test_published_ids.gd` 以資料、清單與 95 份凍結樣本互相對照。沒有重新產生清單的工具。
* `tools/test_save_kill.sh` 新增第二階段：以測試專用的舊格式，在升級後的第一次存檔途中強制終止。
* 說明在 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「升級前的原檔」與「已發布的持久化 ID」。
### 重現指令
```bash
tools/verify.sh
tools/test_save_kill.sh
python3 tools/check_mutations.py save_store
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|RED|已取得|修正前 `test_original_keeping.gd` 14 項中 8 項失敗：移除或覆寫既有的副本、不檢查讀取錯誤、名稱用盡仍然繼續|
|GREEN|PASS|修正後 14 項全部通過，連同既有的 `test_save_store`、`test_save_protection`、`test_save_retirement` 共 75 項|
|ID 保護對真實資料有效|已實測|在拋棄式副本把課程、天賦與劇情選項各改名一個：測試失敗並指出三者。連清單一起修改：凍結樣本的檢查仍然失敗|
|`tools/verify.sh`|PASS|本機 Linux，628 項測試（比 main 多 22 項）與 18 項金鑰測試|
|`tools/test_save_kill.sh`|PASS|本機 Linux。一般存檔強制終止 48 次，7 次由備份或中斷的新檔恢復。升級途中強制終止 48 次，原檔 0 份遺失，其中 3 次落在寫入副本的途中|
|變異檢查 `save_store`|PASS|本機 Linux，45 項改動，未抓到 0 項|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* 原檔的保留只能以測試專用的舊格式驗證，正式的第 10 版升級步驟要到 SAVE-005B 才存在。
* 強制終止只代表程序被終止，不包含斷電。
* ID 的檢查發現不了「沿用同一個 ID 而改變意義」，要靠審查，界線寫在 SAVE_SYSTEM。
* 劇情節點只保護 194 個改名會改變結果的節點，其餘台詞改名不會被發現，影響只有已讀的標示。
* PR #22 維持原狀。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。每一項由專案擁有者核准後才開始：
1. SAVE-005B 第 11 版，005A 已合併
2. SAVE-005C 舊行程的相容與修正，可以平行
3. P1.4C 排程畫面，在 P1.4A（PR #32）與 P1.4B 審查合併之後，由專案擁有者核准才開始。不等待 SAVE-005B
4. FIX-001 測試與 CI 的可信度、FIX-002 待機不重繪，與其他項目沒有依賴
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。

|問題|位置|處理|
|---|---|---|
|設定與已讀紀錄直接覆寫原檔，寫入失敗仍回報成功|`settings_store.gd`、`read_log.gd`|另開獨立 PR，與排程沒有依賴|
|直接執行 `tests/run_tests.gd` 時，測試中途出錯仍顯示通過。`verify.sh` 與 CI 不受影響|`tests/run_tests.gd`|FIX-001|
|CI 的文件篩選漏掉 `TRAIT_CATALOG` 與 `COURSE_*`；main 上被取消的執行可能讓合併未經驗證；缺少簽章金鑰時建置仍成功|`.github/workflows/`、`tools/debug_keystore.sh`|FIX-001|
|第一次匯入素材失敗時，輸出被丟棄而且錯誤被忽略，之後才以找不到字型檔中斷，看不到真正的原因。2026-12-29 官方建置發生一次，重跑後通過|`tools/common.sh` 的 `import_project`|FIX-001|
|標題畫面的版本文字寫死為「P1.3E 開發版」|`title_screen.gd`|同上|
## 進行中的美術工作
獨立的工作線，不受開發順序變更影響。ART-OPT-002 到 005（PR #20、#21、#23、#31、#34）已合併，ART-OPT-006 待審查，各自的紀錄在 [docs/progress](docs/progress/) 的同名檔案。
* **壓縮**：人物與背景 Lossy 0.95，原始檔無損並禁止二次有損，字型精簡暫緩。WebP 無損強度目前為 100，加入第一批正式覆蓋圖時另開變更改為 99。
* **容量目標**：背景 900 KiB、立繪 600 KiB、覆蓋圖 80 KiB、頭像匯入 512×512。`city_map` 超過目標是已知的警告。
* **表情**：方案 B，基礎立繪加局部覆蓋圖。九種表情互不替代，每套服裝九張，包含 `neutral`。沒有覆蓋圖時顯示原始立繪。還沒有接進遊戲，整合需要另外核准。
* **美術現況**：四位藝人的九種表情設計稿都已核准，正式覆蓋圖尚未交付（NOT VERIFIED）。唐心妍基礎立繪 V4 與周以辰 V1 已正式核准，見 [BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)。周以辰可以進入表情試作，正式匯入時使用品質 0.98（0.95 時臉部 39.28 dB，未達 40）。唐心妍先只製作 `troubled`，通過驗收後才展開其餘七種。
* **覆蓋方案與驗收工具**：ART-OPT-006 把核准的方案導入正式工具（顏色延伸到人物輪廓、對齊後零殘影、試作登記、個別立繪品質、逐位置的異常基準），待審查，見 [ART-OPT-006 紀錄](docs/progress/ART-OPT-006.md)。用法見 [DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)。沒有接進遊戲。
* **下一步**：合併後交付唐心妍的 `troubled`，以正式工具驗收。
## 索引
|需要|文件|
|---|---|
|順序、決策、PR 切分|[P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)、[04-Roadmap](docs/04-Roadmap.md)、[BACKLOG](BACKLOG.md)|
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[P1.4A-DESIGN](docs/P1.4A-DESIGN.md)、[P1.4B-QUERIES](docs/P1.4B-QUERIES.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|表情覆蓋圖|[EXPRESSION_OVERLAY](docs/EXPRESSION_OVERLAY.md)、[ART-OPT-003 紀錄](docs/progress/ART-OPT-003.md)、[EDGE_OVERLAY](docs/EDGE_OVERLAY.md)、[ART-OPT-005 紀錄](docs/progress/ART-OPT-005.md)、[ART-OPT-006 紀錄](docs/progress/ART-OPT-006.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|美術交付|[CHARACTER_DELIVERY](docs/CHARACTER_DELIVERY.md)、[EXPRESSION_ALIGNMENT](docs/EXPRESSION_ALIGNMENT.md)、[ART-OPT-PLAN](docs/ART-OPT-PLAN.md)、[ART-OPT-004 紀錄](docs/progress/ART-OPT-004.md)、[DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)、[BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)、[ART-OPT-004B 紀錄](docs/progress/ART-OPT-004B.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
