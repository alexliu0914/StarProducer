# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-30
|項目|狀態|
|---|---|
|main|`62c3505f10c57dea10604ac2e5fd09099a61667a`。P1.4A（PR #32）、P1.4B（PR #35）與 P1.4C（PR #37）已合併；SAVE-001 到 SAVE-004（PR #25、#26、#27、#29）、P1.4-PRE（PR #28）、ART-OPT-002 到 004（PR #20、#21、#23）、ART-OPT-004B（PR #31）、SAVE-005 設計（PR #30）、SAVE-005A（PR #33）、ART-OPT-005（PR #34）、SAVE-005B（PR #36）、ART-OPT-006（PR #38）與第一次真實素材驗收（PR #40）已合併，存檔第 11 版，最低支援第 10 版|
|可以玩的範圍|開場、探索、談判、簽約與安排每週行程。執行一週、週報、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|逐項預覽、結算、週報與它的彙總、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新，玩法工作線：P1.4D-1 規則查詢與週報彙總，2026-12-30，待審查
由 main `62c3505`（P1.4C 合併後）建立。**沒有新畫面，還不能執行一週，沒有改變存檔格式、遊戲規則與平衡數值。** 前一次的紀錄見 [P1.4C](docs/progress/P1.4C.md)。
### 完成範圍
* `GameSession.summary_of` 與 `WeekSummary`：標題的情境、標題要說的能力、沒有成長的原因、停課依原因分組。預覽與週報共用。
* `WeekOutlook.is_next_debt_fatal` 與 `standing()`：下週再負債是否破產，以及負債、破產與結束的處境。使用這一局自己的前提。
* 本週行程「沒有成長的原因」改用同一個判定，顯示的文字不變。
* 規格：判定表、三種週報版面、執行前確認與存檔失敗退路的設計見 [P1.4D-DESIGN](docs/P1.4D-DESIGN.md)。`SlotTrial` 的逐格修正列為 SAVE-005C 的責任。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py week_summary     # 其他受影響的檔案見 PR
tools/prototypes/p1_4d/capture.sh /tmp/p1_4d     # 週報版面原型，不在遊戲中使用
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|實作前|RED|只有型別與空的介面時，`test_week_summary` 18 項中 17 項失敗。通過的一項是「查詢不改變狀態」|
|實作後|GREEN|`test_week_summary` 18 項，包含第 10 版與第 11 版樣本、不同的負債寬限與隨機行程|
|`tools/verify.sh`|PASS|本機 Linux，804 項測試（main 786 項）與 18 項金鑰測試|
|變異檢查|PASS|四個受影響的檔案共 238 項，未抓到 0 項。第一輪有兩項沒抓到，補測試後重跑 `week_summary` 與 `week_outlook` 全部抓到。清單共 1033 項，每一項都剛好對應一處程式|
|實機|未執行|PENDING DEVICE VALIDATION|
### 限制
* 週報、結束提示與預覽都還沒有畫面。讀取停在週報或已結束的存檔仍會停在工作室，由 D-2 處理。
* 標題的正式文字未核准，不在 domain。
## 最近一次更新，存檔工作線：SAVE-005B 存檔第 11 版，2026-12-30，已合併（PR #36）
PR #36，已合入 main `9219ddf`（含 P1.4A、P1.4B）。**存檔由第 10 版升為第 11 版，內容版本不變。** 沒有修改遊戲數值、資料與既有的凍結樣本。先前的範圍與結果見 [2026-12](docs/progress/2026-12.md)。
### 完成範圍
* **第 11 版**：頂層新增 `frame`（開局現金、最後一週、負債寬限）。新遊戲取當時的資料，之後這一局只使用自己的前提。由第 10 版升級時加入凍結的 60000、4、1。
* **與 P1.4B 的整合**：破產與最後一週只有 `GameSession._is_bankrupt`、`_is_final` 一處判斷，預告、預覽、結算、週報與關閉週報都經過它，前提取自正在判斷的那份狀態的 `frame`。
* **升級不了的備份**（已核准）：`MIGRATION_FAILED` 加入 `SaveStore.SET_ASIDE`，仍在 `PROTECTED`。主檔可以使用時原樣封存再讓位；它是主檔、或主檔不能使用時留在原處。原因與做法在 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「升級前的原檔」。
* **草稿保存與升級**：第 10 版讀取後只瀏覽不寫入；修改行程後在下一個保存點升級並保留原檔；升級失敗時草稿仍待保存，下一個保存點重試。
### 重現指令
```bash
tools/verify.sh
tools/test_save_kill.sh
tools/characterize_saves.sh 修改後.txt   # 修改前的那一份要在 main 5bef671 產生
tools/compare_characterizations.py 修改前.txt 修改後.txt
tools/check_mutations.py domain/game_session   # 其他受影響的檔案見 PR
```
### 測試結果
結果都標明執行時的提交。`MERGE` 指合入 main 之後的內容，`d257f58` 是合入之前。

|項目|狀態|證據|
|---|---|---|
|與 P1.4B 的整合 RED|已取得|`MERGE`：把判斷改回 main 的 `catalog.final_week`、`catalog.debt_grace_weeks`，`test_frame_integration` 10 項中 3 項失敗|
|升級不了的備份 RED|已取得|`MERGE`、修改 `SET_ASIDE` 之前：`test_failed_upgrade_backup` 10 項中 7 項失敗。主檔正常讀取、畫面看不出問題，存檔每次回報受保護|
|GREEN|PASS|`MERGE`：上述兩個檔案各 10 項與存檔畫面新增的 1 項通過|
|`tools/verify.sh`|PASS|`MERGE`，本機 Linux，724 項測試（main 681 項）與 18 項金鑰測試|
|`tools/test_save_kill.sh`|PASS|`MERGE`，本機 Linux。每週三個保存點 48 次，4 次由備份或中斷的新檔恢復；正式的第 10 版升級途中 48 次，原檔 0 份遺失，4 次落在寫入副本的途中|
|修改前後的判定|相同|`MERGE` 對 main `5bef671`：108,913 項輸入的接受與拒絕、接受後的狀態、結束的結果與亂數全部相同，另有 20 份第 11 版樣本。紀錄與 `d257f58` 逐位元相同|
|95 份第 10 版樣本|PASS|`MERGE`，包含在 `tools/verify.sh`：全部升級，`frame` 為 60000、4、1，狀態、結束的結果與亂數等於升級前的紀錄|
|變異檢查|PASS|`MERGE`，同步後的工具，六個檔案共 298 項，未抓到 0 項：`game_session` 160、`save_store` 49、`game_service` 68、`game_frame` 8、`save_migrations` 10、`game_state` 3。先前逾時的 `if meets(option.when)` 這次明確被抓到|
|變異檢查，未重跑|PASS|`d257f58`：`ledger_audit` 48 項、`save_codec` 73 項（其中 1 項在 `3112c47` 補測試後只手動確認）。合入 main 沒有改到這兩個檔案|
|實機|未執行|PENDING DEVICE VALIDATION|
### 畫面位置
沒有新畫面。主檔正常、備份升級不了的欄位，存檔畫面顯示一般的欄位，存檔成功。
### 限制
* 在合法範圍內、而且 `frame` 與帳本一起修改的第 11 版內容無法分辨，與既有的限制相同（校驗碼只防意外損壞）。
* 槽內同時有升級不了的備份與另一份不能讓位的檔案（較新版本、資料版本不同或讀不到）時，前者可能已經封存移出，存檔仍然被拒絕。封存副本完整，沒有東西遺失。
* 強制終止只代表程序被終止，不包含斷電。沒有建立 APK，覆蓋安裝後的升級沒有在手機上驗證。
* 行程違反排程限制的存檔仍然拒絕，屬於 SAVE-005C。PR #22 維持原狀。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。每一項由專案擁有者核准後才開始：
1. P1.4D-1 的審查。之後是 D-2 週報與結束提示（要先選定版面並核准文字與存檔失敗的退路），最後是 D-3 預覽與開放執行
2. SAVE-005C 舊行程的相容與修正（PR #39），可以平行。新增 `SlotTrial` 逐格修正的責任
3. FIX-001 測試與 CI 的可信度、FIX-002 待機不重繪，與其他項目沒有依賴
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
|下一個畫面|[P1.4-PLAN](docs/P1.4-PLAN.md)、[P1.4A-DESIGN](docs/P1.4A-DESIGN.md)、[P1.4B-QUERIES](docs/P1.4B-QUERIES.md)、[P1.4D-DESIGN](docs/P1.4D-DESIGN.md)、[UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)|
|規則|[02-Rules](docs/02-Rules.md)、[COURSE_SYSTEM](docs/COURSE_SYSTEM.md)、[ABILITY_SYSTEM](docs/ABILITY_SYSTEM.md)、[TRAIT_SYSTEM](docs/TRAIT_SYSTEM.md)、[CONTRACT_SYSTEM](docs/CONTRACT_SYSTEM.md)、[RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)|
|存檔|[SAVE_SYSTEM](docs/SAVE_SYSTEM.md)、[SAVE_FORMAT](docs/SAVE_FORMAT.md)|
|架構與流程|[03-Architecture](docs/03-Architecture.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)|
|長期設計|[01-GDD](docs/01-GDD.md)、[MULTI_ARTIST_SYSTEM](docs/MULTI_ARTIST_SYSTEM.md)、[INDUSTRY_WORLD](docs/INDUSTRY_WORLD.md)、[P1.3G-PLAN](docs/P1.3G-PLAN.md)、[P1.3G-1-PLAN](docs/P1.3G-1-PLAN.md)|
|表情覆蓋圖|[EXPRESSION_OVERLAY](docs/EXPRESSION_OVERLAY.md)、[ART-OPT-003 紀錄](docs/progress/ART-OPT-003.md)、[EDGE_OVERLAY](docs/EDGE_OVERLAY.md)、[ART-OPT-005 紀錄](docs/progress/ART-OPT-005.md)、[ART-OPT-006 紀錄](docs/progress/ART-OPT-006.md)、[p14a 驗收紀錄](docs/progress/ART-REAL-P14A.md)、[ART-OPT-007A 紀錄](docs/progress/ART-OPT-007A.md)|
|美術|[ART_DIRECTION](docs/ART_DIRECTION.md)、[ART_SIZE_BASELINE](docs/ART_SIZE_BASELINE.md)、[ART_MEMORY_STRATEGY](docs/ART_MEMORY_STRATEGY.md)|
|美術交付|[CHARACTER_DELIVERY](docs/CHARACTER_DELIVERY.md)、[EXPRESSION_ALIGNMENT](docs/EXPRESSION_ALIGNMENT.md)、[ART-OPT-PLAN](docs/ART-OPT-PLAN.md)、[ART-OPT-004 紀錄](docs/progress/ART-OPT-004.md)、[DELIVERY_ACCEPTANCE](docs/DELIVERY_ACCEPTANCE.md)、[BASE_ASSESSMENT](docs/BASE_ASSESSMENT.md)、[ART-OPT-004B 紀錄](docs/progress/ART-OPT-004B.md)|
|過去的進度|[docs/progress/2026-12.md](docs/progress/2026-12.md)|

由工具產生、不需要每次閱讀的大型文件：`STORY_SCRIPT.md`、`STORY_ROUTES.md`、`STORY_FLOW.md`、`NEGOTIATION_ROUTES.md`、`COURSE_BALANCE_DATA.csv`、`ASSET_MANIFEST.md`、`TRAIT_CATALOG.md`、`COURSE_CATALOG.md`。需要查特定台詞或數值時再搜尋。
