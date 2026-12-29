# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`34c4966`，SAVE-001 到 SAVE-003（PR #25、#26、#27）已合併，存檔第 10 版，最低支援第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4-PRE 前置修正，2026-12-29，待審查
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
## 最近一次更新，存檔工作線：SAVE-003 第 1 到 9 版存檔退役，2026-12-29，已合併（PR #27）
由 main `1a7a39b` 建立。**存檔格式仍是第 10 版，沒有升級。第 10 版的讀寫與合法性檢查沒有改變：`save_codec.gd`、`save_envelope.gd` 沒有修改。沒有修改遊戲規則、數值與素材。**
### 完成範圍
* `save_migrations.gd` 由 356 行減為 42 行：九個升級步驟與它們的固定資料移除，保留逐步升級的流程與加入下一步的位置。
* 第 1 到 9 版的存檔辨識為 `RETIRED_SCHEMA`（不再支援的舊版）：不升級、不解讀內容、不當成損壞，並受到 SAVE-001 的保護。主檔可以使用時，舊版的備份先封存再讓出位置。
* 第 10 版的凍結樣本 95 份，以指紋清單保護：32 份取自 PR #22，63 份由第 1 到 9 版的正式樣本以退役前的程式升級而成，保住舊公式帳本、舊條款合約、補上的潛力與超額行程這些仍然合法的內容。
* 第 1 到 9 版各保留一份真實存檔，用來確認每個版本都被辨識並受到保護。
* `test_save_migration.gd` 的 43 項測試逐項分類後移除，去向見 [SAVE-003-TESTS](docs/progress/SAVE-003-TESTS.md)。升級的流程改用測試專用的舊格式繼續驗證。
* 升級規則的說明由 SAVE_FORMAT 移到 [SAVE-UPGRADES-1-9](docs/progress/SAVE-UPGRADES-1-9.md)。
### 重現指令
```bash
tools/verify.sh
tools/test_save_kill.sh
tools/check_mutations.py save_store
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|修改前的基準|—|601 項測試；第 10 版樣本的測試在移除升級步驟之前先通過|
|修正前|RED|退役的測試 12 項中 8 項失敗：第 1 到 9 版仍然被升級並載入，或被判為升級失敗；存檔後原檔被改名為 `.vN`|
|修正後|GREEN|`test_save_retirement.gd` 12 項、`test_save_samples.gd` 14 項全部通過|
|`tools/verify.sh`|PASS|本機 Linux，588 項測試（修改前 601 項）與 18 項金鑰測試。`tools/test_save_kill.sh` 強制終止 48 次通過|
|SAVE-001、SAVE-002 的回歸|沒有退化|`test_save_protection.gd` 27 項、`test_game_service.gd` 40 項、`test_saves_screen.gd` 46 項|
|變異檢查|見 PR|`save_store`、`save_migrations`|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
存讀檔畫面的票根：「不再支援的舊版存檔　版本太舊，這個版本已經無法讀取。原檔沒有更動。」沒有新增畫面與截圖。
### 限制
* 由舊版升級而成的 63 份樣本是在 2026-12-29 以退役前的程式產生的，不是當時的遊戲直接寫出的第 10 版檔案。產生之後才移除升級步驟，產生方式記錄在 `tests/fixtures/saves/README.md`。
* 舊版的存檔只能封存或刪除，遊戲內沒有還原封存副本的畫面，見 [BACKLOG](BACKLOG.md)。
* `SaveStore._keep_original` 保留給下一次升級使用，目前不會執行，仍有 BACKLOG 記錄的差異。
* PR #22 維持原狀，其餘 23 份樣本與預期結果沒有移入。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。接下來：
1. SAVE-004 帳本稽核獨立，純重構，以 95 份凍結樣本逐位元比對
2. FIX-001 測試與 CI 的可信度
3. FIX-002 待機不重繪
4. P1.4-PRE 前置修正，已實作，待審查。主亂數離開初始狀態的樣本與測試由 SAVE-003 移入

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
