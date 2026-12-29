# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`8bf4889595b52444944ae9a5fb88d5de7b4efd0c`，SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）與 ART-OPT-002 到 004B（PR #20、#21、#23、#31）已合併，存檔第 10 版，最低支援第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4-PRE 前置修正，2026-12-29，已合併（PR #28）
由 main `1a7a39b` 建立，已同步到 `34c4966`（SAVE-003）。存檔與玩法兩條工作線同時進行，各保留最近一次更新。**沒有改變存檔格式與版本、遊戲規則、數值、劇情與素材，沒有開始 P1.4 的畫面。**
### 完成範圍
* 五條路徑都改為深層副本：`GameSession.terms_of()`、`decided_option()`、`StoryPlayer.options()`、`step`、`scene`。後兩者不能由外部指定。
* `GameSession.choose()` 只接受節點 ID 與選項 ID，由正式劇情重新查找並確認條件。`read_step()` 與 `skip_step()` 也只接受 ID。做法見 [P1.4-PLAN](docs/P1.4-PLAN.md) 的「實作結果」。
* 選項顯示之後條件改變時，對話畫面停在同一句，重新列出可以選的選項。
* 主亂數不在初始狀態的存讀檔測試，與既有測試互補，沒有建立新的樣本，也沒有修改 SAVE-003 的樣本與指紋。只在測試中抽取，正式流程沒有增加亂數消耗。對照見 [TESTING](docs/TESTING.md) 的「主亂數的驗收依據」。
* 直接修改正式劇情或傳入自製節點的測試，改為注入測試劇情。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py domain/story_player
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|修正前|RED|在 `1a7a39b` 以舊介面重現，8 項全部失敗：五條路徑都能改變正式資料，偽造的效果、不存在或其他節點的選項、條件不成立的選項與自製節點都被執行|
|修正後|GREEN|`test_story_isolation.gd` 13 項、`test_rng_continuation.gd` 3 項、對話畫面 1 項|
|`tools/verify.sh`|PASS|本機 Linux，同步 SAVE-003 之後 605 項測試（main 588 項）與 18 項金鑰測試。`STORY_ROUTES.md` 與 `NEGOTIATION_ROUTES.md` 逐位元相同|
|變異檢查|見 PR|本次新增與受影響的 7 個程式檔的項目|
|效能|可接受|`test_story_coverage` 單獨執行由 35.0 秒增為 41.5 秒，`test_full_story` 由 20.0 秒增為 22.0 秒，上限 300 秒沒有改變。取得一個節點約 0.02 毫秒，整個場景約 0.5 毫秒，畫面不再複製場景|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* `Catalog`、`Story` 的公開內容與 `Story.scene_for()` 仍是正式物件，依規格不在這次的範圍。
* `start_scene` 可以由任何場景的起點開始，不檢查場景的進入條件。能不能進入由 `Story.scene_for()` 決定，與先前相同。
* GDScript 沒有真正的私有成員，以底線開頭的內部欄位仍可被刻意存取。
## 最近一次更新，存檔工作線：SAVE-004 帳本稽核獨立，2026-12-29，已合併（PR #29）
由 main `34c4966` 建立，已同步到 `9911d73`（P1.4-PRE）。**純重構：存檔格式、讀寫結果、接受與拒絕的判定、錯誤訊息都沒有改變。** 沒有修改遊戲規則、數值、資料與素材，沒有新增存檔欄位。
### 完成範圍
* 歷史帳本的讀取與稽核由 `save_codec.gd` 原樣移到新的 `ledger_audit.gd`（`LedgerAudit`）：七個函式、帳本專用的常數與「目前讀到最新的公式」的狀態。`SaveCodec` 以 `LedgerAudit.read()` 呼叫。
* `save_codec.gd` 由 726 行減為 518 行，`ledger_audit.gd` 285 行。兩者合計多 77 行：新模組的說明、入口，以及六個與 `SaveCodec` 相同的小型輔助函式。
* 新增 `tools/characterize_saves.sh`，記錄讀檔對大量輸入的每一項判定，用來比較修改前後。用法見 [TESTING](docs/TESTING.md)。
* 讀檔時依賴目前資料的項目完整盤點，寫入 [SAVE_FORMAT](docs/SAVE_FORMAT.md)，供 SAVE-005 使用。
### 重現指令
```bash
tools/verify.sh
tools/characterize_saves.sh /tmp/after.txt   # 與修改前的輸出比較
tools/characterize_saves.sh --time
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|修改前後的行為|相同|修改前（main `34c4966`）與修改後各記錄 108,913 項判定，兩份輸出逐位元組相同。同步 P1.4-PRE 之後再以 main `9911d73` 與同步後的分支各記錄一次，仍然相同，SHA-256 `0c2275a68efb8bd242b20a25c26a04478255891264786631ceb6377c08b40c86`|
|判定的內容|—|104 份樣本：95 份 `LOADED`、9 份 `RETIRED_SCHEMA`，含解碼後的狀態、再次編碼的位元組、亂數與接著玩到結束的結果。逐欄改壞 108,809 項：95,720 項 `REJECTED`、13,059 項 `LOADED`、30 項 `INCOMPATIBLE_CATALOG`|
|比對工具有效|已確認|在副本刻意改壞三處（疲勞不連續不檢查、現金不扣費用、截斷帳本的錯誤訊息），同一份樣本的 12,022 項判定分別有 231、10,403、8,552 項不同|
|`tools/verify.sh`|PASS|本機 Linux。同步 P1.4-PRE 之前 588 項，之後 605 項，都與當時的 main 相同；18 項金鑰測試|
|讀取時間|沒有退化|95 份樣本解碼並驗證：修改前中位數 199.7、201.8、201.0 毫秒，修改後 200.1、199.2、200.1 毫秒。520 週的讀檔：修改前 527.9、528.6、529.9 毫秒，修改後 511.0、517.4、521.6 毫秒|
|變異檢查|見 PR|`save_codec`、`ledger_audit`、`save_envelope`|
|實機|未執行|PENDING DEVICE VALIDATION|

這是純重構，沒有先失敗的測試。等價的證據是上面的前後比對，預期的那一份由修改前的程式產生。
### 畫面位置
沒有畫面的改變。
### 限制
* `LedgerAudit` 與 `SaveCodec` 各有一份相同的六個輔助函式（約 30 行）。它們各自記錄自己的第一個錯誤，合併需要改動 `SaveCodec` 的一百多處呼叫，這次不做。
* 沒有修改檔案的寫入流程，因此沒有重跑強制終止測試。
* 盤點時看到的既有情況，**沒有修正**：帳本不核對每一筆的收入、費用、租金金額與 `artist_income`，被迫休息的原因與原本排的行程也可以互換。這只影響手動修改而且自洽的存檔，[SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「已知限制」已經說明。是否要核對由 SAVE-005 決定，建議見 SAVE_FORMAT。
* 比對工具約需 3.5 分鐘，不在 `tools/verify.sh` 內。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。SAVE-004 已合併，以下的範圍由專案擁有者確認再開始：
1. SAVE-005 存檔第 11 版：依 SAVE_FORMAT 的盤點逐項決定，並處理不符合新規則的行程
2. P1.4 每週排程與養成，前置修正已合併
3. FIX-001 測試與 CI 的可信度
4. FIX-002 待機不重繪

第 3、4 項與其他項目沒有依賴。
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。

|問題|位置|處理|
|---|---|---|
|簽約後在背景被關閉，排程草稿與簽約後的劇情進度不保存|`game_service.gd` 的 `flush_exploration`|P1.4|
|設定與已讀紀錄直接覆寫原檔，寫入失敗仍回報成功|`settings_store.gd`、`read_log.gd`|P1.4|
|直接執行 `tests/run_tests.gd` 時，測試中途出錯仍顯示通過。`verify.sh` 與 CI 不受影響|`tests/run_tests.gd`|FIX-001|
|CI 的文件篩選漏掉 `TRAIT_CATALOG` 與 `COURSE_*`；main 上被取消的執行可能讓合併未經驗證；缺少簽章金鑰時建置仍成功|`.github/workflows/`、`tools/debug_keystore.sh`|FIX-001|
|第一次匯入素材失敗時，輸出被丟棄而且錯誤被忽略，之後才以找不到字型檔中斷，看不到真正的原因。2026-12-29 官方建置發生一次，重跑後通過|`tools/common.sh` 的 `import_project`|FIX-001|
|標題畫面的版本文字寫死為「P1.3E 開發版」|`title_screen.gd`|P1.4|
## 進行中的美術工作
獨立的工作線，不受開發順序變更影響。ART-OPT-002、003、004、004B（PR #20、#21、#23、#31）已合併，ART-OPT-005 待審查，各自的紀錄在 [docs/progress](docs/progress/) 的同名檔案。
* **壓縮**：人物與背景 Lossy 0.95，原始檔無損並禁止二次有損，字型精簡暫緩。WebP 無損強度目前為 100，加入第一批正式覆蓋圖時另開變更改為 99。
* **容量目標**：背景 900 KiB、立繪 600 KiB、覆蓋圖 80 KiB、頭像匯入 512×512。`city_map` 超過目標是已知的警告。
* **表情**：方案 B，基礎立繪加局部覆蓋圖。九種表情互不替代，每套服裝九張，包含 `neutral`。沒有覆蓋圖時顯示原始立繪。還沒有接進遊戲，整合需要另外核准。
* **美術現況**：四位藝人的九種表情設計稿都已核准，正式覆蓋圖尚未交付（NOT VERIFIED）。唐心妍基礎立繪 V4 與周以辰 V1 已正式核准，見 [BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)。周以辰可以進入表情試作；唐心妍要等側臉的做法正式採用。
* **側臉覆蓋圖原型**：ART-OPT-005，顏色延伸到人物輪廓，見 [EDGE_OVERLAY](docs/EDGE_OVERLAY.md)，待審查。沒有接進遊戲。
* **整批驗收工具**：ART-OPT-004B，用法見 [DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)。
## 索引
|需要|文件|
|---|---|
|順序、決策、PR 切分|[P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)、[04-Roadmap](docs/04-Roadmap.md)、[BACKLOG](BACKLOG.md)|
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|表情覆蓋圖|[EXPRESSION_OVERLAY](docs/EXPRESSION_OVERLAY.md)、[ART-OPT-003 紀錄](docs/progress/ART-OPT-003.md)、[EDGE_OVERLAY](docs/EDGE_OVERLAY.md)、[ART-OPT-005 紀錄](docs/progress/ART-OPT-005.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|美術交付|[CHARACTER_DELIVERY](docs/CHARACTER_DELIVERY.md)、[EXPRESSION_ALIGNMENT](docs/EXPRESSION_ALIGNMENT.md)、[ART-OPT-PLAN](docs/ART-OPT-PLAN.md)、[ART-OPT-004 紀錄](docs/progress/ART-OPT-004.md)、[DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)、[BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)、[ART-OPT-004B 紀錄](docs/progress/ART-OPT-004B.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
