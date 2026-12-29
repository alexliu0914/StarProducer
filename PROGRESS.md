# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`19f1f3c0860370273be0a5235d48c0ae2d50f705`，SAVE-001（PR #25）已合併，存檔第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4-PRE 前置修正，2026-12-29，待審查
由 main `1a7a39b` 建立。存檔與玩法兩條工作線同時進行，各保留最近一次更新。**沒有改變存檔格式與版本、遊戲規則、數值、劇情與素材，沒有開始 P1.4 的畫面。**
### 完成範圍
* 五條路徑都改為深層副本：`GameSession.terms_of()`、`decided_option()`、`StoryPlayer.options()`、`step`、`scene`。後兩者不能由外部指定。
* `GameSession.choose()` 只接受節點 ID 與選項 ID，由正式劇情重新查找並確認條件。`read_step()` 與 `skip_step()` 也只接受 ID。做法見 [P1.4-PLAN](docs/P1.4-PLAN.md) 的「實作結果」。
* 選項顯示之後條件改變時，對話畫面停在同一句，重新列出可以選的選項。
* 主亂數不在初始狀態的存讀檔測試。只在測試中抽取，正式流程沒有增加亂數消耗。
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
|`tools/verify.sh`|PASS|本機 Linux，618 項測試與 18 項金鑰測試。`STORY_ROUTES.md` 與 `NEGOTIATION_ROUTES.md` 逐位元相同|
|變異檢查|見 PR|本次新增與受影響的 7 個程式檔的項目|
|效能|可接受|`test_story_coverage` 單獨執行由 35.0 秒增為 41.5 秒，`test_full_story` 由 20.0 秒增為 22.0 秒，上限 300 秒沒有改變。取得一個節點約 0.02 毫秒，整個場景約 0.5 毫秒，畫面不再複製場景|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* `Catalog`、`Story` 的公開內容與 `Story.scene_for()` 仍是正式物件，依規格不在這次的範圍。
* `start_scene` 可以由任何場景的起點開始，不檢查場景的進入條件。能不能進入由 `Story.scene_for()` 決定，與先前相同。
* GDScript 沒有真正的私有成員，以底線開頭的內部欄位仍可被刻意存取。
## 最近一次更新，存檔工作線：SAVE-002 跨進度覆寫警告，2026-12-29，待審查
由 main `19f1f3c` 建立。**沒有改變存檔格式與版本、遊戲規則、數值與素材，沒有移除第 1 到 9 版，SAVE-001 的保護沒有放寬。**
### 根本原因
讀取存檔前只檢查探索槽（`would_replace_exploration`），沒有檢查自動槽。讀取另一局之後，下一次結算的自動存檔就取代自動槽，再下一次連備份也被擠掉，玩家事先不知道。
### 完成範圍
* `GameService.autosave_risk(next)`：自動槽是空的、已被這一份進度包含、會被取代，或受保護。規則與判斷表見 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「讀取另一份進度之前」。
* 同一局由種子加上經過判斷：探索經過、簽下的人、合約與每一週的帳本都要逐筆相同。不以藝人、週次、金額或能力判斷。
* 存讀檔畫面把目前的進度、探索槽與自動槽的提醒合併在一次確認，並指出會失去哪一份進度。讀取較舊的備份經過相同的判斷。
* 確認後由 `GameService.load_confirmed` 一次完成重新讀取、比對與套用，套用的就是比對過的那一份。不同就不讀取，讀不到就說明原因。
* 確認視窗的同一次確認只執行一次。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py game_service
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|修正前|RED|服務層 7 項、畫面 6 項失敗：讀取另一局、同一局較早的進度與受保護的自動槽都沒有任何提醒；存檔在確認前改變仍然被讀取|
|修正後|GREEN|`test_game_service.gd` 40 項、`test_saves_screen.gd` 45 項全部通過|
|審查 ISSUE-001|RED 後 GREEN|修正前 4 項失敗：確認後目標存檔被讀取兩次、兩次之間換上的內容被套用、第二次讀取失敗時停在原畫面而沒有任何提示。修正後全部通過|
|`tools/verify.sh`|PASS|本機 Linux，601 項測試與 18 項金鑰測試|
|變異檢查|見 PR|`game_service`、`saves_screen`、`modal_host`|
|SAVE-001 的保護與封存|沒有退化|`test_save_protection.gd` 27 項，包含在 `tools/verify.sh`|
|既有測試的調整|3 項|`test_scouting_flow.gd` 有三項測試在自動欄位留有另一份進度時讀檔，原本沒有確認視窗。改為先確認視窗有說明自動欄位，再讀取，其餘檢查不變|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
存讀檔畫面的確認視窗，沒有新增畫面與截圖。
### 限制
* 存檔沒有獨立的遊戲識別碼。兩局在同一毫秒開始、而且經過完全相同時會被當成同一局，此時內容也相同。加入識別碼需要改變存檔格式，列為 SAVE-005 的評估項目，尚未核准。
* 只在讀取時提醒。從標題開新遊戲的提醒是既有的另一段程式，沒有改動，兩者的文字沒有統一。
* 排到一半的行程不列入比較：讀取同一局同一週的另一份草稿不會提醒。P1.4 正式保存草稿後重新評估。
* 判斷時會完整讀取自動槽一次。長期存檔的讀取時間見 [BACKLOG](BACKLOG.md) 的技術限制。
* SAVE-001 最後修正的兩個變異項目只個別驗證，沒有重跑完整清單（2026-12-29 專案擁有者同意）。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。SAVE-002 審查並合併後：
1. SAVE-003 第 1 到 9 版退役，接在 SAVE-002 之後
2. FIX-001 測試與 CI 的可信度
3. FIX-002 待機不重繪
4. P1.4-PRE 前置修正，已實作，待審查

第 2 到 4 項彼此沒有依賴，可以同時進行。
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。

|問題|位置|處理|
|---|---|---|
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
