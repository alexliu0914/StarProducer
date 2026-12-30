# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-30
|項目|狀態|
|---|---|
|main|PR #37 合併前為 `f0dd4deebe82fac769f8eb059fecaacce74010d4`。P1.4A（PR #32）、P1.4B（PR #35）與 P1.4C（PR #37）已合併；SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）、ART-OPT-002 到 004（PR #20、#21、#23）、ART-OPT-004B（PR #31）、SAVE-005 設計（PR #30）、SAVE-005A（PR #33）、ART-OPT-005（PR #34）、SAVE-005B（PR #36）、ART-OPT-006（PR #38）與第一次真實素材驗收（PR #40）已合併，存檔第 11 版，最低支援第 10 版|
|可以玩的範圍|開場、探索、談判、簽約與安排每週行程。執行一週、週報、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|逐項預覽、結算與週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4C 每週排程、選活動與連續填入，2026-12-30，審查通過
PR #37，由 main `9219ddf` 建立，已合入 `f0dd4de`（含 SAVE-005B、ART-OPT-006、PR #40）。專案擁有者核准 `a7ba97f` 的程式與測試，ISSUE-001、002 結案，之後只合入美術文件與工具。Android 實機與人工視覺驗收仍待驗證。**沒有改變存檔格式、遊戲規則與平衡數值，還不能執行一週。** 前一次的紀錄見 [P1.4B](docs/progress/P1.4B.md)。
### 完成範圍
* 簽約後的工作室以「本週行程」為主要操作，顯示活動分布。簽約那天的劇情沒看完時可以重看。
* 本週行程：21 格、六項能力的堂數、疲勞走勢、結算後資金、預計成長，以及第一個問題的原因。
* 選活動：18 門課全部看得到，說明費用、疲勞、成長、堂數、門檻與差距。排入之前先說會影響後面哪一格。
* 連續填入：填一格立即更新，不能排入時行程不變並說明。返回鍵先結束填入。
* 讀檔後有排到一半的行程時，直接回到行程。做法見 [P1.4-PLAN](docs/P1.4-PLAN.md) 的「P1.4C 的實作」。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py schedule   # 其他受影響的檔案見 PR
xvfb-run -s "-screen 0 1280x720x24" .toolchain/godot-*/godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/capture_screens.gd -- /tmp/p1_4c 15,16,13-office
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|實作前|RED|畫面 22 項中 21 項失敗，`SlotTrial` 6 項中 4 項失敗|
|實作後|GREEN|`test_schedule_screens` 35 項、`test_slot_trial` 7 項。獨立審查找到的問題也先以測試重現|
|成長與資金說明 RED|已取得|第一輪審查的 ISSUE-001、002：以修正前的程式執行 `test_schedule_outlook`，當時 10 項中 8 項失敗。修正後 13 項通過|
|與 SAVE-005B 的整合|PASS|`test_schedule_saves` 7 項：第 10 版升級、第 11 版草稿、這一局自己的前提、升級失敗後補存、受保護的自動槽、不合法的舊行程仍安全拒絕|
|版面檢查|PASS|19 個新畫面 × 全部解析度、大字模式、大字加兩側瀏海|
|`tools/verify.sh`|PASS|本機 Linux，786 項測試（main 724 項）與 18 項金鑰測試|
|變異檢查|PASS|與 `main` 同步後重跑受影響的 10 個檔案共 111 項，未抓到 0 項。清單共 1002 項，每一項都剛好對應一處程式。分批執行，抓到的項目遇到第一個失敗就停止|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
截圖不加入版本庫，以上面的指令重新產生。
### 限制
* 「開始這週」停用並標示尚未開放。逐項預覽、結算與週報由 P1.4D 完成。
* 連續填入時，選活動的數字以第一個休息的格子為例，每一格實際的結果在填入後更新。
* 不合法的舊行程可以逐格修改（SAVE-005C），一次修正的按鈕等 P1.4F。
## 最近一次更新，存檔工作線：SAVE-005C 舊行程的相容與修正，2026-12-30，待審查
由 main `641a530`（PR #36 合併後）建立，已合入 main `1fd110a`（含 P1.4C、ART-OPT-007A）。**存檔仍是第 11 版，內容版本不變。** 沒有修改遊戲數值、資料與凍結樣本，沒有新的畫面，P1.4C 的選活動畫面多一句說明。SAVE-005B 的紀錄見 [2026-12](docs/progress/2026-12.md)。
### 完成範圍
* **讀檔**：排程階段還沒執行的行程不符合目前的限制（打工上限調低、課程關閉、行程移除、事件專用）時，存檔照常讀取，行程原樣保留。帳本、格式錯誤的行程、金額與前提的檢查不變。第 10 版升級後走同一條路。
* **逐格修正**：`set_slot` 只看新排入的行程，其他格子有沒有問題不影響。不能用新的問題換掉舊的。
* **一次修正**：`repair_plan()` 把有問題的格子改為休息，回傳格數。修正前 `commit_week` 不結算。
* **查詢**：行程有問題時 `activities_at`、`courses_at` 仍然回答，只在查詢用的副本上把問題格當成休息。**2026-12-30 專案擁有者核准，正式取代原本「回傳空清單」的規格**，十項條件與對應的測試在 [P1.4B-QUERIES](docs/P1.4B-QUERIES.md)。
* **與 P1.4C 的整合**：合入後發現 `SlotTrial` 以正式的 `outlook` 判斷，行程有一格有問題就拒絕所有修改（包含改成休息），畫面無法逐格修正。新增 `check_slot` 與 `estimate` 兩個不改變狀態的查詢，`SlotTrial` 改用它們並以 `is_estimate` 標示；選活動畫面顯示「未修正的行程暫以休息估算」。`preview`、`outlook`、`commit_week` 沒有修改。
* 規則與實作結果在 [SAVE-005-PLAN](docs/SAVE-005-PLAN.md) 的「舊行程與目前規則不相容」。
### 重現指令
```bash
tools/verify.sh
tools/characterize_saves.sh 修改後.txt   # 修改前的那一份要在 main 641a530 產生
tools/compare_characterizations.py 修改前.txt 修改後.txt   # 預期列出 46 項由拒絕變成接受
tools/check_mutations.py domain/game_session
tools/check_mutations.py save_codec
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|RED|已取得|`test_plan_repair.gd` 在 main `641a530` 的程式上 23 項中 17 項失敗|
|GREEN|PASS|同一組 23 項通過|
|核准規格變更後補的測試|PASS|新增 4 項（單一與多個問題格、不存在的 ID、超過上限、多種並存、逐格修正的三種先後、選項與正式試算逐一比對）。手動改壞 `_executable` 與試算的範圍各有測試失敗|
|與 P1.4C 的整合 RED|已取得|合入 main `1fd110a`、修正之前：`SlotTrial` 連只有一格有問題時把另一格改成休息都拒絕（「現在不能安排這個活動」）。修正後 `test_plan_repair` 29 項、`test_slot_trial` 7 項、`test_schedule_screens` 36 項、`test_schedule_saves` 7 項通過|
|`tools/verify.sh`|PASS|本機 Linux，合入 main `1fd110a` 並完成整合之後：817 項測試（main 786 項）與 18 項金鑰測試|
|讀檔判定的前後比較|只有預期的差異|108,933 項中 46 項由拒絕變成接受，全部是排程階段的行程被改成不存在的 ID。沒有任何一項由接受變成拒絕，其餘接受的狀態、結束的結果與亂數相同|
|變異檢查|PASS|本機 Linux：`game_session` 178 項、`save_codec` 77 項、`catalog` 2 項，共 257 項，未抓到 0 項。943 項的原始片段都剛好出現一次。`game_session` 在 4 核心的機器上超過背景執行的 2 小時上限，以同一個 `check()` 逐項記錄、分三次接續跑完；其中一項一度逾時，原因是新測試的迴圈在 `set_slot` 被改壞時不會結束，測試改為有上限後重判為抓到，沒有把逾時當成抓到|
|變異檢查，合入 P1.4C 之後|PASS|`slot_trial` 全部與這次新增或原文改變的項目共 27 項。1 項沒抓到：`SlotTrial` 開頭「不在排程階段」的判斷改用 `check_slot` 後結果相同，已移除這段多餘的程式與該項，其餘 26 項未抓到 0 項。清單共 1035 項，每一項都剛好對應一處程式。**`game_session` 的 178 項是合入之前跑的，合入後只重跑有改動的項目**|
|`tools/test_save_kill.sh`|未重跑|這次沒有修改存檔的寫入流程。上一次在 `fdba4a1` 通過|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
沒有新畫面。標示有問題的格子與「將不符合規則的行程改為休息」的按鈕由 P1.4F 製作。
### 限制
* 既有測試有三項斷言舊行為（行程違規就拒讀、行程有問題時沒有選項），改為斷言新行為，沒有刪除。
* 行程的 ID 只檢查是 1 到 64 個字元的文字。
* 「未修正的行程暫以休息估算」只在選活動的說明列顯示，同一列有更重要的訊息時不顯示，連續填入的訊息列沒有。只在測試中確認，沒有人工看過畫面。
* P1.4C 的 `test_schedule_saves` 有一項斷言不合法的行程要拒絕，改為斷言照常讀取並原樣保留。
* 一次修正的按鈕還沒有畫面（P1.4F），舊行程的整段流程只在測試中驗證，沒有實際操作過。
* PR #22 維持原狀。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。每一項由專案擁有者核准後才開始：
1. SAVE-005C 的審查
2. P1.4D 預覽、執行、週報與結束提示，由專案擁有者核准才開始
3. P1.4F 舊行程修正的畫面，依賴 SAVE-005C 與 P1.4D
4. FIX-001 測試與 CI 的可信度、FIX-002 待機不重繪，與其他項目沒有依賴
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。設定與已讀紀錄的安全寫入等六項改為獨立處理，見 [BACKLOG](BACKLOG.md) 的「獨立處理的技術債」。

|問題|位置|處理|
|---|---|---|
|直接執行 `tests/run_tests.gd` 時，測試中途出錯仍顯示通過。`verify.sh` 與 CI 不受影響|`tests/run_tests.gd`|FIX-001|
|CI 的文件篩選漏掉 `TRAIT_CATALOG` 與 `COURSE_*`；main 上被取消的執行可能讓合併未經驗證；缺少簽章金鑰時建置仍成功|`.github/workflows/`、`tools/debug_keystore.sh`|FIX-001|
|第一次匯入素材失敗時，輸出被丟棄而且錯誤被忽略，之後才以找不到字型檔中斷，看不到真正的原因。2026-12-29 官方建置與 2026-12-30 PR #37 的 CI 各發生一次，重跑後通過。後者的紀錄顯示起點是 Godot 編輯器在匯入時當掉（`Segmentation fault`）|`tools/common.sh` 的 `import_project`|FIX-001|
## 進行中的美術工作
獨立的工作線，不受開發順序變更影響。ART-OPT-002 到 006（PR #20、#21、#23、#31、#34、#38）與 p14a 驗收紀錄（PR #40）已合併，ART-OPT-007A 待審查，各自的紀錄在 [docs/progress](docs/progress/) 的同名檔案。
* **壓縮**：人物與背景 Lossy 0.95，原始檔無損並禁止二次有損，字型精簡暫緩。WebP 無損強度目前為 100，加入第一批正式覆蓋圖時另開變更改為 99。
* **容量目標**：背景 900 KiB、立繪 600 KiB、覆蓋圖 80 KiB、頭像匯入 512×512。`city_map` 超過目標是已知的警告。
* **表情**：方案 B，基礎立繪加局部覆蓋圖。九種表情互不替代，每套服裝九張，包含 `neutral`。沒有覆蓋圖時顯示原始立繪。還沒有接進遊戲，整合需要另外核准。
* **美術現況**：四位藝人的九種表情設計稿都已核准，還沒有合格的正式覆蓋圖（NOT VERIFIED），第一批三張全部退件。唐心妍基礎立繪 V4 與周以辰 V1 已正式核准，見 [BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)。周以辰可以進入表情試作，正式匯入時使用品質 0.98（0.95 時臉部 39.28 dB，未達 40）。唐心妍先只製作 `troubled`，通過驗收後才展開其餘七種。
* **第一次真實素材驗收**：2026-12-30，江沐禾 `surprised`、唐心妍 `troubled`、周以辰 `smile` **三張都是 REJECT**，原因是整張重畫，門檻沒有調整。規格加入八項固定規則，每張都要由人確認五官完整。見 [p14a 紀錄](docs/progress/ART-REAL-P14A.md)。
* **覆蓋方案與驗收工具**：ART-OPT-006 把核准的方案導入正式工具（顏色延伸到人物輪廓、對齊後零殘影、試作登記、個別立繪品質、逐位置的異常基準），見 [ART-OPT-006 紀錄](docs/progress/ART-OPT-006.md)。用法見 [DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)。沒有接進遊戲。
* **人工審核**：ART-OPT-007A 加入左眉、右眉、左眼、右眼、嘴五個必填欄位，自動 PASS 也要全部確認才能核准，待審查。見 [ART-OPT-007A 紀錄](docs/progress/ART-OPT-007A.md)。
* **下一步**：周以辰的 `smile` 由美術端以只換臉部的方式先行試作，交付後重新驗收。合成工具 ART-OPT-007B 暫不實作，見 [計畫](docs/ART-OPT-007-PLAN.md)。暫不批量製作表情。
## 索引
|需要|文件|
|---|---|
|順序、決策、PR 切分|[P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)、[04-Roadmap](docs/04-Roadmap.md)、[BACKLOG](BACKLOG.md)|
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[P1.4A-DESIGN](docs/P1.4A-DESIGN.md)、[P1.4B-QUERIES](docs/P1.4B-QUERIES.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|表情覆蓋圖|[EXPRESSION_OVERLAY](docs/EXPRESSION_OVERLAY.md)、[ART-OPT-003 紀錄](docs/progress/ART-OPT-003.md)、[EDGE_OVERLAY](docs/EDGE_OVERLAY.md)、[ART-OPT-005 紀錄](docs/progress/ART-OPT-005.md)、[ART-OPT-006 紀錄](docs/progress/ART-OPT-006.md)、[p14a 驗收紀錄](docs/progress/ART-REAL-P14A.md)、[ART-OPT-007A 紀錄](docs/progress/ART-OPT-007A.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|美術交付|[CHARACTER_DELIVERY](docs/CHARACTER_DELIVERY.md)、[EXPRESSION_ALIGNMENT](docs/EXPRESSION_ALIGNMENT.md)、[ART-OPT-PLAN](docs/ART-OPT-PLAN.md)、[ART-OPT-004 紀錄](docs/progress/ART-OPT-004.md)、[DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)、[BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)、[ART-OPT-004B 紀錄](docs/progress/ART-OPT-004B.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
