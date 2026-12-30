# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`3a35b89d5f5c3bad69f6166511e877b3d8580569`，SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）、SAVE-005 技術設計（PR #30）與 ART-OPT-002 到 004B（PR #20、#21、#23、#31）已合併，存檔第 10 版，最低支援第 10 版|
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
## 最近一次更新，存檔工作線：SAVE-005 技術設計，2026-12-29，架構已核准，尚未實作
**只有設計文件與實驗。沒有修改正式程式、遊戲資料、存檔格式與凍結樣本。** 專案擁有者核准九項設計決策與兩項補強，設計於最終審查通過（審查的提交 `4cad7a2`）。
### 完成範圍
* [SAVE-005-PLAN](docs/SAVE-005-PLAN.md)：九項正式決策、資料依賴分類、第 11 版欄位與範圍、第 10 版遷移、舊行程的判斷規則、與 P1.4 共用的介面、已發布 ID 的盤點、相容性矩陣、測試矩陣、PR 切分。
* 決策重點：第 11 版只新增 `frame` 的開局現金、最後一週、負債寬限；不加入 `game_id`；不寫入租金；拆成 005A、005B、005C；**P1.4 不等待 SAVE-005B**。
* 補強一：第 10 版升級時三個前提都使用凍結的 60000、4、1。初稿由內容推導開局現金，實測會接受第 10 版原本拒絕的竄改內容，已改正。
* 補強二：修改行程的規則是「新排入的行程本身必須完全合法」，不比較問題的數量。一次修正只影響不合法的格子。
* 同步更新 P1-DELIVERY-PLAN、P1.4-PLAN、SAVE_FORMAT、SAVE_SYSTEM、BACKLOG。
### 重現指令
```bash
tools/verify.sh
```
兩組實驗的做法寫在 SAVE-005-PLAN。實驗腳本在拋棄式副本執行，沒有提交。
### 測試結果
|項目|狀態|證據|
|---|---|---|
|相容性實驗|已實測|在拋棄式副本修改記憶體中的資料，逐一讀取 95 份第 10 版樣本並接著玩到結束，共 25 種改動。見 SAVE-005-PLAN 的「相容性矩陣」|
|開局現金推導的風險|已實測|九種重新計算校驗碼的竄改，第 10 版全部拒絕，初稿的推導接受其中六種。見「為什麼不由內容推導開局現金」|
|第 11 版、舊行程規則、共用介面|**沒有測試**|只有規格，尚未實作|
|`tools/verify.sh`|PASS|本機 Linux，同步 main `8bf4889` 之後。這次只修改文件|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* 實驗沒有涵蓋兩項以上同時改動的組合、手機上的行為，以及 52 週以上的進度。
* 第 11 版每一列的行為都是設計預期，不是測試結果。
* 在合法範圍內而且與帳本自洽的竄改無法分辨，與既有的限制相同。
* PR #22 維持原狀。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。每一項由專案擁有者核准後才開始：
1. SAVE-005A 原檔保留的修正與已發布 ID 的保護（已核准開始）
2. SAVE-005B 第 11 版，在 005A 之後
3. SAVE-005C 舊行程的相容與修正，可以平行
4. P1.4 每週排程與養成。前置修正已合併，不等待 SAVE-005B，與 005C 共用 SAVE-005-PLAN 定義的介面
5. FIX-001 測試與 CI 的可信度、FIX-002 待機不重繪，與其他項目沒有依賴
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
* **美術現況**：四位藝人的九種表情設計稿都已核准，正式覆蓋圖尚未交付（NOT VERIFIED）。唐心妍基礎立繪 V4 與周以辰 V1 已正式核准，見 [BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)。周以辰可以進入表情試作，但以品質 95 匯入時臉部壓縮不合格（39.28 dB，門檻 40），登記時要處理；唐心妍要等側臉的做法正式採用。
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
