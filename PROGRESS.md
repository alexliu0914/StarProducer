# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`73287848673a8f043e40c83056006501420c0acd`，P1.3F-4 與 ART-OPT-001 已合併，存檔第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新：開發順序與規劃文件修訂，2026-12-28，待審查
只修改規劃與流程文件。**沒有修改 `src`、`data`、素材、測試、`project.godot` 與 CI 設定，沒有移除任何升級程式或測試，也沒有修改數值。**
### 完成範圍
* 新增 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)：九項決策與被取代的內容、工作順序、12 個後續 PR、PR #22 的成果移轉清單、存檔原則與 SAVE-001 的驗收條件、首月規模、數值平衡方向、美術規格與五種驗收。
* [P1.4-PLAN](docs/P1.4-PLAN.md) 新增「中斷恢復」：四種中斷情況、安全保存點、恢復的邊界與對存檔格式的影響。
* [04-Roadmap](docs/04-Roadmap.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)、[P1.4-PLAN](docs/P1.4-PLAN.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)、[TESTING](docs/TESTING.md)、[BACKLOG](BACKLOG.md) 依新順序修訂。被取代的內容保留並標示，沒有刪除。
* 本檔原本的 932 行移到 [docs/progress/2026-12.md](docs/progress/2026-12.md)，只修正連結路徑。
* `CLAUDE.md` 的閱讀規則改為先讀本檔與 P1-DELIVERY-PLAN。
### 重現指令
```bash
tools/verify.sh
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|`tools/verify.sh`|PASS|本機 Linux，532 項測試與 18 項金鑰測試，文件修訂之後執行|
|文件的相對連結|PASS|以腳本檢查本次修改的文件，沒有失效的連結|
|殘留的舊順序與凍結規則|已檢查|只出現在標示為歷史或已被取代的段落|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
沒有新的畫面。
### 限制
* 全部是規劃，後續的 PR 都還沒有開始。
* PR #22（P1.3G-1a 對照基準）決定不照原案合併，成果的移轉清單見 P1-DELIVERY-PLAN 的「PR #22 的成果移轉」。本次只盤點，沒有移轉任何測試，PR #22 與來源分支保持原狀。
* SAVE-005 需要的「讀檔時依賴目前資料的項目」盤點尚未進行。
* P1.4 的中斷恢復目前判斷不需要新增存檔欄位。若畫面設計需要保存新的內容，必須併入 SAVE-005 或另外升版。
* 512×512 的頭像、`low_processor_mode` 與圖片載入在手機上的效果都沒有量測。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。第一批可以同時開始、彼此沒有依賴：
1. FIX-001 測試與 CI 的可信度
2. SAVE-001 存檔保護
3. FIX-002 待機不重繪
4. P1.4-PRE 前置修正

SAVE-002 接在 SAVE-001 之後，SAVE-003 再接在其後。SAVE-001 的驗收條件見 P1-DELIVERY-PLAN 的「SAVE-001 的驗收條件」。
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。

|問題|位置|處理|
|---|---|---|
|規則或數值改動後，有效的存檔被判為損壞並在下一次存檔被移走|`save_store.gd` 的 `_parse`|SAVE-001|
|讀取另一局後覆寫自動槽與備份，沒有警告|`game_service.gd`|SAVE-002|
|簽約後在背景被關閉，排程草稿與簽約後的劇情進度不保存|`game_service.gd` 的 `flush_exploration`|P1.4|
|設定與已讀紀錄直接覆寫原檔，寫入失敗仍回報成功|`settings_store.gd`、`read_log.gd`|P1.4|
|直接執行 `tests/run_tests.gd` 時，測試中途出錯仍顯示通過。`verify.sh` 與 CI 不受影響|`tests/run_tests.gd`|FIX-001|
|CI 的文件篩選漏掉 `TRAIT_CATALOG` 與 `COURSE_*`；main 上被取消的執行可能讓合併未經驗證；缺少簽章金鑰時建置仍成功|`.github/workflows/`、`tools/debug_keystore.sh`|FIX-001|
|標題畫面的版本文字寫死為「P1.3E 開發版」|`title_screen.gd`|P1.4|
## 進行中的美術工作
獨立的工作線，不受開發順序變更影響。已決定的項目見 [docs/progress/2026-12.md](docs/progress/2026-12.md) 的「ART-OPT-001」：人物與背景 Lossy 0.95、WebP 最高強度、原始檔無損並禁止二次有損、字型精簡暫緩、表情採方案 B。ART-OPT-002 到 004 為進行中的 PR（#20、#21、#23）。背景的單檔目標與頭像的匯入尺寸尚未決定，頭像暫定 512×512。
## 索引
|需要|文件|
|---|---|
|順序、決策、PR 切分|[P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)、[04-Roadmap](docs/04-Roadmap.md)、[BACKLOG](BACKLOG.md)|
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
