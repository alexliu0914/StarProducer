# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`5bef67195c2a4aecbcd2fa4634bf64a40b2b7979`，SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）、ART-OPT-002 到 004（PR #20、#21、#23）與 ART-OPT-004B（PR #31）已合併，存檔第 10 版，最低支援第 10 版（SAVE-005B 待審查，將升為第 11 版）|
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
## 最近一次更新，存檔工作線：SAVE-005B 存檔第 11 版，2026-12-30，待審查
由 main `5bef671` 建立。**存檔由第 10 版升為第 11 版，內容版本不變。** 沒有修改遊戲數值、資料與既有的凍結樣本。
### 完成範圍
* **第 11 版**：頂層新增 `frame`（開局現金、最後一週、負債寬限）。新遊戲取當時的資料，之後這一局的結束、破產與帳本稽核都使用它，不再讀取目前的資料。`GameFrame` 建立後無法修改。
* **由第 10 版升級**：正式的步驟只加入凍結的 60000、4、1，不讀取目前的資料，也不由存檔的金額推算。讀取與瀏覽不改寫檔案，第一次存檔前保留原檔。
* **讀取另一份進度之前的提醒**：前提不同視為不同的一局。測試重現了沒有這一項時探索槽不提醒的情況。沒有新增 `game_id`。
* 第 11 版凍結樣本 20 份；`expected_from_schema_10.json` 記錄升級之前的程式對 95 份樣本的結果。
* 規格在 [SAVE_FORMAT](docs/SAVE_FORMAT.md) 的「這一局的前提」與「由第 10 版升級」，流程在 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「升級前的原檔」。
### 重現指令
```bash
tools/verify.sh
tools/test_save_kill.sh
tools/characterize_saves.sh 修改後.txt   # 修改前的那一份要在 main 5bef671 產生
tools/compare_characterizations.py 修改前.txt 修改後.txt
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|RED|已取得|`test_rule_changes.gd` 在 main `5bef671` 上 5 項中 4 項失敗，共 247 個失敗點：開局現金改變後 95 份全部讀不出來等|
|GREEN|PASS|同一組 5 項通過；`test_save_frame.gd` 14 項、樣本測試新增 3 項|
|修改前後的判定|相同|108,913 項輸入：接受與拒絕、接受後的狀態、接著玩到結束的結果與之後的亂數全部相同。差異只有內容不合法的第 10 版由 `REJECTED` 改稱 `MIGRATION_FAILED`（95,720 項，都仍然拒絕）。以最終的程式與完整的樣本目錄記錄：修改後多出的 20 項是第 11 版樣本，全部可以讀取而且編碼出相同的位元組。SHA-256：修改前 `0c2275a6…08b40c86`，修改後 `17b8df88…753ca427`|
|95 份第 10 版樣本|PASS|全部升級；`frame` 為 60000、4、1；其餘內容與編碼的位元組不變；狀態、結束的結果與亂數等於升級前的紀錄|
|`tools/verify.sh`|PASS|本機 Linux，650 項測試（比 main 多 22 項）與 18 項金鑰測試|
|`tools/test_save_kill.sh`|PASS|本機 Linux，正式的第 10 版升級流程。一般存檔 48 次；升級途中 48 次，原檔 0 份遺失，2 次落在寫入副本的途中|
|變異檢查|PASS，1 項無法判定|七個受影響的模組共 311 項：`game_frame` 8、`save_migrations` 10、`ledger_audit` 48、`save_codec` 73、`game_state` 3、`game_service` 44、`game_session` 125。`save_migrations` 2 項與 `save_codec` 1 項原本沒被抓到，已補測試或移除多餘程式後確認會被抓到。`game_session` 有 1 項與本次無關的劇情選項改動讓測試逾時，工具列為無法判定|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* 在合法範圍內、而且 `frame` 與帳本一起修改的第 11 版內容無法分辨，與既有的限制相同（校驗碼只防意外損壞）。
* 內容不合法的第 10 版備份是 `MIGRATION_FAILED`，主檔可用時不會自動封存讓位，存檔會被拒絕。這是既有的行為，是否調整待決定。
* 強制終止只代表程序被終止，不包含斷電。沒有建立 APK，覆蓋安裝後的升級沒有在手機上驗證。
* 行程違反排程限制的存檔仍然拒絕，屬於 SAVE-005C。PR #22 維持原狀。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。每一項由專案擁有者核准後才開始：
1. SAVE-005B 的審查
2. P1.4 與第 11 版都合併後的整合回歸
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
獨立的工作線，不受開發順序變更影響。ART-OPT-002、003、004（PR #20、#21、#23）已合併，ART-OPT-004B 待審查，各自的紀錄在 [docs/progress](docs/progress/) 的同名檔案。
* **壓縮**：人物與背景 Lossy 0.95，原始檔無損並禁止二次有損，字型精簡暫緩。WebP 無損強度目前為 100，加入第一批正式覆蓋圖時另開變更改為 99。
* **容量目標**：背景 900 KiB、立繪 600 KiB、覆蓋圖 80 KiB、頭像匯入 512×512。`city_map` 超過目標是已知的警告。
* **表情**：方案 B，基礎立繪加局部覆蓋圖。九種表情互不替代，每套服裝九張，包含 `neutral`。沒有覆蓋圖時顯示原始立繪。還沒有接進遊戲，整合需要另外核准。
* **美術現況**：四位藝人的九種表情設計稿都已核准，正式覆蓋圖尚未交付（NOT VERIFIED）。唐心妍基礎立繪 V4（外觀已核准的 V3 平移 1 像素）與周以辰 V1（外觀已核准）的量測都符合，等待正式技術驗收的確認。周以辰可以製作表情；**唐心妍是側臉，現行的覆蓋圖蓋不滿遠側的五官，做法待決定**，見 [BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)。
* **整批驗收工具**：ART-OPT-004B，用法見 [DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)，待審查。
## 索引
|需要|文件|
|---|---|
|順序、決策、PR 切分|[P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)、[04-Roadmap](docs/04-Roadmap.md)、[BACKLOG](BACKLOG.md)|
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|表情覆蓋圖|[EXPRESSION_OVERLAY](docs/EXPRESSION_OVERLAY.md)、[ART-OPT-003 紀錄](docs/progress/ART-OPT-003.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|美術交付|[CHARACTER_DELIVERY](docs/CHARACTER_DELIVERY.md)、[EXPRESSION_ALIGNMENT](docs/EXPRESSION_ALIGNMENT.md)、[ART-OPT-PLAN](docs/ART-OPT-PLAN.md)、[ART-OPT-004 紀錄](docs/progress/ART-OPT-004.md)、[DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)、[BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)、[ART-OPT-004B 紀錄](docs/progress/ART-OPT-004B.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
