# 測試
## 執行
```bash
tools/verify.sh
```
本機與 CI 使用同一支腳本。任何一步失敗都回傳非零。
|步驟|確認內容|
|---|---|
|匯入|全新 checkout 可匯入資源，腳本無編譯錯誤|
|啟動|headless 開啟標題畫面 30 影格並印出「啟動完成」|
|資料驗證|`data/opening.json`、`data/abilities.json`、`data/courses.json`、`data/people.json`、`data/traits.json` 與 `data/story.json` 通過，重複 ID 的樣本必須被拒|
|美術需求文件|`docs/ASSET_MANIFEST.md` 與 `data/art_manifest.json` 一致|
|測試|`tests/test_*.gd` 全數通過，刻意失敗的樣本必須回傳非零|
|美術容量工具|`tools/art/tests/` 的工具測試，並檢查遊戲素材的容量與底稿隔離。容量超標只警告，底稿混入、圖片損壞、匯入設定不符或二次有損才算失敗|
|測試金鑰|`tools/test_debug_keystore.sh`，18 種情境。需要 JDK，CI 缺少時視為失敗，本機缺少時標示未驗證|

每個測試檔案各自一個程序，使用獨立的 `user://`，同時執行的數量不超過處理器核心數。每個檔案的上限是 300 秒，超過就算失敗並列出名稱。超過 2 秒的測試會標出時間。

CI 另有 `windows` 工作，在 Windows Server 2025 以 `tools/test_windows.sh` 執行同一組 `tests/`。

Godot 遇到腳本錯誤時仍可能以 0 結束。`tools/common.sh` 的 `run_godot` 因此也檢查輸出，出現 `ERROR` 即視為失敗。
## 單獨執行
```bash
GODOT=.toolchain/godot-4.7.2-stable/godot
$GODOT --headless --path . --script res://tools/validate_data.gd -- res://data/opening.json
$GODOT --headless --path . --script res://tests/run_tests.gd
$GODOT --headless --path . --script res://tests/run_tests.gd -- --files=test_save_store,test_save_codec
```
## 檢查測試是否有效
```bash
tools/check_mutations.py
```
在暫存副本逐項改壞規則、存檔與金鑰檢查，任何一項沒被測試抓到就回傳非零。需要 Python 3 與 JDK，約數分鐘，不在 CI 內。修改清單列出的程式時，要同步更新清單。
## 美術容量
```bash
python3 -m unittest discover -s tools/art/tests   # 沒有 Pillow 時略過畫質與圖層的測試。Linux CI 不允許略過，Windows CI 會略過
tools/art/size_report.sh pck origin/main          # 與 main 比較遊戲內容的大小，不需要 Android SDK
```
|檔案|確認內容|
|---|---|
|`test_asset_formats.py`|PNG、WebP、SVG 與 ctex 的規格，截斷與損壞，貼圖大小與 Godot 相同|
|`test_packages.py`|APK 與 PCK 的拆解、四種 ZIP 壓縮方式、來源追溯、目錄交叉核對、巢狀與加密的套件|
|`test_check_art_budget.py`|不合法的設定、底稿混入的各種藏法、容量只警告、結束碼。個別立繪的品質只能調高，而且必須是臉部達標的最低值|
|`test_audit_assets.py`|空目錄、中文與空白路徑、重複、損壞、引用判斷、不修改專案|
|`test_generate_art_report.py`|容量增減、基準不存在、建置條件不同、輸出一致、惡意檔名|
|`test_compare_image_quality.py`|PSNR 與 SSIM 的定義、Alpha 差異、空白不影響分數|
|`test_overlays.py`|九種表情的設定、差異範圍、輪廓、臉部以外的改變、羽化帶色差、五官穿透、服裝共用、產生工具不覆寫原圖|
|`test_audit_assets.py` 的品質項目|每張立繪的匯入品質與核准的相同，周以辰 0.98，其他 0.95|
|`test_side_face.py`|統一的覆蓋方案：與核准的原型像素相同、透明邊緣與 Godot 相同、側臉一定標示人工確認、色暈與膚色偏移、畫面驗收的每一項判定與反例、逐位置的異常基準不可放寬也不會自動更新|
|`test_expression_prototype.py`|在獨立的 Godot 專案執行回退與服裝規則。沒有 Godot 時略過，Linux CI 不允許略過|
|`test_layering.py`、`test_memory_model.py`|表情圖層的重組、對齊、穿透與接縫，估算模型|
|`test_accept_delivery.py`|整批交付：檔名與校驗碼、設計稿誤交、重複、格式、基礎立繪定位、九種表情互不替代、重組、審核綁定校驗碼、模擬素材不可核准、結束碼。核准試作的登記與遊戲分開、五官五項必填（自動 PASS 與基礎立繪也一樣）、工具不代填、核准不從歷史恢復、舊審核表可讀取但要重新確認、側臉逐項確認、對齊後零殘影、透明處的顏色不可滲進縮小的畫面|
|`test_assess_base.py`|正式基礎立繪的評估：建議座標綁定檔案、五官緊貼輪廓時必須人工確認、舊遮罩的反例、破洞、遮罩尺寸，以及新藝人沒有登記到遊戲|
|`test_align_expression.py`|對齊、色偏修正與局部合成，必須退件的反例，立繪與交付圖不被覆寫，結果可重現|
## 存檔的額外檢查
```bash
tools/test_save_kill.sh                                         # 反覆強制終止存檔中的程序，再強制終止第 10 版升級後的第一次存檔，僅 Linux
$GODOT --headless --path . --script res://tools/bench_saves.gd  # 4、52、520、1560 週的大小與時間
```
`tests/support/faulty_files.gd` 可在指定的檔案操作注入錯誤，`tests/support/picky_files.gd` 讓指定的檔案讀不到、寫不進或移除不了，並記錄哪些檔案被碰過。

`tools/test_save_kill.sh` 分兩個階段，各四組同時執行。第一階段終止一般的存檔，確認已回報成功的進度都還在。第二階段以第 10 版的存檔與正式的升級步驟，反覆放入舊檔並存檔，確認每一份放進存檔槽的舊檔都還有逐位元組相同的副本，或原樣留在槽中而且再存一次就能補上；最後一行報告有幾次終止落在寫入副本的途中。

修改存檔流程時，`test_save_store.gd` 會讓每一步各失敗一次。

`tests/fixtures/saves/schema_1*.json` 與 `schema_2.json` 由當時發布的程式寫出，是正式格式的樣本，不可重新產生來讓測試通過。`schema_3*.json` 由合併到 main 的第 3 版程式寫出，適用同一條規則。`schema_4_*.json` 由交付試玩的第 4 版程式寫出，涵蓋八種已簽約的分成與談判的每個階段，適用同一條規則。`schema_5_*.json`、`schema_6_*.json` 、`schema_7_*.json` 、`schema_8_*.json` 與 `schema_9_*.json` 在各版交付後也適用。`schema_0_test_only.json` 只用來測試升級流程，從未發布。
## 探索與劇情
|檔案|確認內容|
|---|---|
|`test_abilities.gd`|六項能力與等級邊界、每人 10,000 次的範圍與資質比例、相同種子、不受順序與新增人物影響、整局不重新抽取、跨平台固定指紋、錯誤資料|
|`test_courses.gd`|18 門課程、門檻、八個能力階段、跨階段分段成長與順序、公式與精度、整數範圍、途中解鎖、每週堂數、修改行程後重新判斷、查詢結果與正式資料隔離、五種停課原因、58 種天賦的實際效果、只有真的上課才發現天賦、行程查詢與不洩漏、跨平台固定指紋|
|`test_trial_rules.gd`|平衡模擬的候選規則：採用的方案 B 與正式結算逐週相同、次數的計算方式、遞減的精度、模擬後正式資料還原|
|`test_traits.gd`|天賦資料、核心天賦、抽取與稀有度、互斥、重現性、生效條件、倍率上下限、零頭、預覽等於結算、逐步揭露、效果文字與不合法的資料|
|`test_trait_screens.gd`|天賦頁籤的五張卡片、說明、未揭露的內容不洩漏、連點與長文字|
|`test_radar_chart.gd`|雷達圖的方向、兩種刻度、共用刻度、未知能力、名稱不重疊，人物頁面的刻度切換、頁籤、成長來源與不洩漏|
|`test_scouting.gd`|探索順序、揭露、試演的一次性、簽約資格與對手歸屬，不經畫面|
|`test_relationships.gd`|人格資料檢查、不同人物與順序的反應、遞減、失望與修復、評價公式與門檻、通用攻略不可取代了解對方、準備期日期與日期用語|
|`test_story.gd`|劇情資料檢查，走過所有選項組合，每個節點都能出現，略過與逐句閱讀結果相同。使用固定的測試劇本，不受正式劇情改寫影響|
|`test_negotiation.gd`|分帳加總、八種分成的預覽與結算、開價與不洩漏上限、每一種回應、次數用完、破裂與重談、重新開價、收回條件、隨機操作後的保證、連點與非法分成，以及兩人八種分成的真實成交路線|
|`test_contract_terms.gd`|舊存檔的談判維持舊條款、談完才改用新條款而且只有一次、剩餘次數不回復、新舊範圍互不影響|
|`test_loyalty.gd`|讓利的每一級、只結算一次、讀檔與重試不重複、不影響評價、反應不說出數字|
|`test_talks_screens.gd`|八種分成在談判桌、口語、合約、確認視窗與寫入結果一致，以及談判桌與正式合約的按鈕、試算、連點、返回鍵、途中強制關閉、存檔失敗、不洩漏上限|
|`test_reading_aids.gd`|已讀紀錄跨次保存、損壞時視為沒讀過、回顧的數量上限|
|`test_transitions.gd`|轉場時間、逐格檢查背景與文字、關閉動畫時的保護、連點與返回鍵、結束今天只過一天、反覆切換不累積、設定保存|
|`test_full_story.gd`|正式劇本：份量、高中低路線、隱藏故事、衝突與修復、每天一段、等待與重複沒有好處、相隔天數不同說法就不同、中途離開一定能接著看完、道歉說得出原因、筆記不提前揭露、評價太低不能簽約、任何低點都回得來、八種分成都走得到|
|`test_story_isolation.gd`|條款、已決定的選項、可選的選項、目前節點與場景都是深層副本，欄位完整而且沒有共用內容。選擇、已讀與略過只接受 ID：偽造、其他節點、過期、重複、條件改變與讀檔後的舊畫面都拒絕，狀態與存檔不變|
|`test_week_queries.gd`|每週行程、預覽與週報的查詢：不改變遊戲、結果不通往正式資料、預覽與實際結算相同、停課說明、課程解鎖與天賦發現|
|`test_draft_saving.gd`|簽約後的保存：排程草稿、劇情、寫入失敗後補存、結算途中在每一步中斷、同一週不同草稿的提醒|
|`test_progress_screens.gd`|以畫面操作確認換頁、返回、背景與關閉時的保存，以及失敗提醒|
|`test_rng_continuation.gd`|主亂數離開初始狀態後，經由正式的存讀檔接續同一個序列。只在測試中抽取|
|`test_story_coverage.gd`|正式劇本的每一句台詞都走得到|
|`test_month_journey.gd`|整合驗收：兩人八種分成由真實劇情談成，再經營完首月，每一步存讀檔，預覽等於週報，金額與手算相同|
|`test_original_keeping.gd`|升級前原檔的保留，以第 10 版與正式的升級步驟驗證：既有副本內容相同、讀不到、讀取有錯誤、內容不同、沒寫完的殘檔、名稱用盡；新副本寫入失敗、重讀有錯誤或內容不符；重複存檔與同一份原檔重複升級；舊格式的備份；自動清除；每一步注入錯誤與中斷後重試|
|`test_published_ids.gd`|已發布的持久化 ID：清單與資料互相對照、95 份凍結樣本用到的 ID 都在清單中、每一類的移除與改名都會被發現、屬性改變會被發現、新增不受影響。見 SAVE_SYSTEM 的「已發布的持久化 ID」|
|`test_save_frame.gd`|第 11 版的 `frame`：新遊戲取當時的資料、之後不隨資料改變、無法由外部修改；缺少、多出、型別錯誤與超出範圍都拒絕；與週次、帳本、結束條件的一致；升級步驟不修改輸入、可重複、不讀取目前的資料；被改過金額的第 10 版內容升級後仍然拒絕；讀取與瀏覽不改寫第 10 版的檔案；主檔與備份不同版本；前提不同視為不同的一局|
|`test_rule_changes.gd`|95 份第 10 版樣本在開局現金、最後一週、負債寬限改變後，讀取的內容、接著玩到結束的結果與亂數都不變；租金、打工收入、課程費用改變後可以讀取並套用到之後的週次；新遊戲使用最新的資料|
|`test_frame_integration.gd`|前提與每週查詢、結算、週報及草稿保存一起運作：最後一週、負債寬限與開局現金都取自這一局而不是目前的資料；預告、預覽、結算、週報與關閉週報的判斷一致；第 10 版讀取後只瀏覽不寫入，修改行程後在下一個保存點升級並保留原檔，升級失敗時草稿仍待保存|
|`test_failed_upgrade_backup.gd`|升級不了的舊版備份：主檔可以使用時原樣封存再讓位，主檔不能使用或它本身是主檔時留在原處；較新版本、資料版本不同與讀不到的檔案不讓位；封存的每一步注入錯誤與中斷|
|`test_save_protection.gd`|凍結的第 10 版樣本以現行資料可以讀取並原樣寫回。打工上限、開局現金、最後週次改變與新增固定人物後：仍合法的正常讀取，不合法的受保護。主檔與備份處於不同狀態、後續存檔不移動受保護的檔案、封存後清除的每一步注入錯誤與中斷|
|`test_save_retirement.gd`|第 1 到 9 版的真實存檔與任意內容都辨識為不再支援的舊版，不升級、不載入、不當成損壞；與損壞、較新、不合法、讀不到分開；主檔與備份的組合；自動與手動存檔、自動清除探索槽都不動它；封存、封存失敗與重試|
|`test_save_samples.gd`|第 10 版的 95 份凍結樣本：指紋不變、升級讀取後除了新增的 `frame` 以外原樣寫回並編碼出相同的位元組、存讀檔後相同、接著玩的結果每次相同、亂數接著存檔的狀態；**讀取後的狀態、接著玩到結束的結果與之後的亂數，等於升級之前的程式留下的紀錄**。第 11 版的 20 份：讀取後編碼出相同的位元組，由第 10 版樣本升級寫出的位元組固定不變。由舊進度而來的內容：舊合約的分成、舊公式帳本的核對、補上的潛力與天賦、超額的行程、接著訓練|
|`test_scouting_flow.gd`|以按鈕操作走完兩條路線、比較、婉拒、返回、重複簽約、自動存檔失敗與重試、各階段存讀檔|

`tests/support/baseline.gd` 是固定能力的基準角色，供手算樣例使用，正式新遊戲不使用。`tests/support/scout.gd` 以正式劇情推進探索，供其他測試準備局面。
### 主亂數的驗收依據
正式流程還沒有抽取主亂數，因此由三處測試分別涵蓋，不重複建立樣本。

|要求|依據|
|---|---|
|不在初始狀態的第 10 版存檔檔案，讀回後接續，而且不是由種子重建|`test_save_samples.gd` 的四份凍結樣本|
|不同種子，包含負數與 64 位元上限|`test_save_codec.gd`|
|遊戲物件主動抽取後，經 `GameService` 寫入檔案再讀回：各階段、三類存檔槽、連續多次與確認後讀取|`test_rng_continuation.gd`|
## 已核准、尚未進行的測試變更
2026-12-28 決定，見 [P1-DELIVERY-PLAN](P1-DELIVERY-PLAN.md)。上表描述現行的測試。
* 第 1 到 9 版已於 SAVE-003 退役。移除的測試、原本驗證的內容與去向，見 [progress/SAVE-003-TESTS](progress/SAVE-003-TESTS.md)。
* 直接執行 `tests/run_tests.gd` 時，測試中途出錯目前仍會顯示通過，只有 `tools/verify.sh` 與 CI 會另外檢查錯誤訊息。修正之前，請以 `tools/verify.sh` 或 `tools/common.sh` 的 `run_godot` 執行。
* 純重構以逐位元相同驗證，跨版本升級以狀態、帳本與後續行為相同驗證。
## 確認重構沒有改變讀檔的行為
`tools/characterize_saves.sh <輸出檔>` 記錄讀檔對 104 份凍結樣本，以及由其中 15 份逐欄改壞的內容的每一項判定：狀態、錯誤訊息與位置、解碼後的狀態、再次編碼的位元組、亂數，以及接著玩到結束的結果。約 11 萬項，四核心約 3.5 分鐘，不在 `tools/verify.sh` 內。

修改存檔的讀取程式而不打算改變行為時：在修改之前與之後各執行一次，兩份輸出必須完全相同（`cmp`）。**預期的那一份一定要由修改前的程式產生。** 打算改變行為時，以 `diff` 檢視每一項改變是否都在預期之內。

**改變存檔格式時**（提高 `schema`）：判定的名稱與錯誤訊息會有預期的差異，改用 `tools/compare_characterizations.py <修改前> <修改後>`。它只看每一項輸入被接受還是被拒絕、接受後的狀態、接著玩到結束的結果與之後的亂數，任何一項不同就失敗並列出類別。新增的欄位由 `characterize_saves.gd` 的 `_comparable` 排除，欄位本身的值由測試確認。SAVE-005B 的結果：108,913 項全部相同，唯一的差異是內容不合法的第 10 版存檔由 `REJECTED` 改稱 `MIGRATION_FAILED`。`--time` 只量測讀取並驗證全部第 10 版樣本的時間。
## 美術的手機實測重點
**狀態一律為 PENDING DEVICE VALIDATION。** 這些差異在桌面上量得到，但還不知道手機上看不看得到。表情接進 `CharacterView` 之後才能實測。

|優先|畫面|量到的數值|確認什麼|
|---:|---|---|---|
|**1**|周以辰，720p 全身，品質 0.98|逐色版的偏移 **5.25**（藍色版，門檻 1.8）。品質 0.95 為 2.75|臉部矩形範圍的左緣有沒有偏色|
|2|周以辰，S23 Ultra 半身|新方案增加的異常 80 個位置，變化最多 2.7 階|臉旁的皮膚有沒有色塊或接縫|
|3|江沐禾，720p 半身|新方案增加的異常 35 個位置|同上|
|4|江沐禾，S23 Ultra 全身|逐色版的跳動 13.7（藍色版），立繪壓縮原有的雜訊|臉部矩形範圍的右緣有沒有色邊|

完整數值在 `tools/art/noise_baseline.json`。實測只決定要不要改善，不可因為看不到就放寬基準。
## 延後的實機驗收
2026-12-28 專案擁有者決定：P1.3F-4 的 Android 與 Windows 實機驗收延後到 P1.4 行程畫面完成後統一進行，不阻擋開發與合併。**狀態一律為 DEFERRED，不是 PASS。** 每一項在實際執行之後才可更新。

|編號|平台|項目|來源|狀態|
|---|---|---|---|---|
|D-01|Android|覆蓋安裝後，先前版本的存檔可以讀取，能力、天賦、合約、現金與週次不變|P1.3F-4|DEFERRED|
|D-02|Android|天賦頁籤不再出現「課程還沒有開放」，效果說明正確|P1.3F-4|DEFERRED|
|D-03|Android|探索、試演、談判與簽約維持原樣|P1.3F-4|DEFERRED|
|D-04|Android|18 種課程的名稱、門檻、費用與疲勞正確，門檻不足時說明還差多少|P1.4|DEFERRED|
|D-05|Android|同一週途中解鎖高階課程，預覽與執行結果相同|P1.4|DEFERRED|
|D-06|Android|第 4 堂被阻擋並說明，換成別的等級也不能繞過，其他能力仍可安排|P1.4|DEFERRED|
|D-07|Android|修改前面的行程後，後面的課正確變成超額或恢復，安排沒有消失|P1.4|DEFERRED|
|D-08|Android|含有超額行程的舊存檔原樣顯示，執行後週報說明原因|P1.4|DEFERRED|
|D-09|Android|五種停課原因在預覽與週報都能分辨|P1.4|DEFERRED|
|D-10|Android|練習中發現天賦，未發現的不洩漏，預覽不顯示倍率與上限|P1.3F-3、P1.4|DEFERRED|
|D-11|Android|週報、存檔、強制關閉後讀檔，結果一致|P1.4|DEFERRED|
|D-12|Android|觸控、返回鍵、大字、瀏海、柔和與關閉轉場|P1.4|DEFERRED|
|D-13|Android|自動存檔的停頓、記憶體與長時間執行|P1.4|DEFERRED|
|D-14|Windows|視窗、全螢幕、字體、滑鼠、鍵盤與手把|P1.3F-3、P1.4|DEFERRED|
|D-15|Windows|D-01 到 D-11 的相同流程|P1.4|DEFERRED|
## 新增測試
在 `tests/` 建立 `test_名稱.gd`，繼承 `TestCase`，方法以 `test_` 開頭，可使用 `await`。需要清理檔案時覆寫 `tear_down`，存檔測試改繼承 `SaveTestCase`。沒有執行任何斷言的測試視為失敗。
## 固定種子
`test_seeded_rng.gd` 記錄種子 42 的前八個結果。升級引擎後若此測試失敗，代表舊存檔的後續亂數會改變，須先決定存檔相容做法，不可直接改掉數字。
## 畫面檢查
`test_screen_layout.gd` 在五種解析度、大字模式與兩側瀏海下，檢查每個畫面的按鈕大小、重疊、文字截斷、安全區、臉部遮擋與背景比例。新增畫面時，加到 `tests/support/screen_gallery.gd` 就會納入檢查與截圖。

重新產生 `docs/images/p1-3f-3/` 的截圖與總覽，需要 Xvfb、Python 3 與 Pillow：
```bash
tools/capture_all.sh
```
只看單一畫面：
```bash
xvfb-run -a -s "-screen 0 1600x720x24" $GODOT --path . --audio-driver Dummy --rendering-driver opengl3 \
  --resolution 1600x720 --script res://tools/capture_screens.gd -- /tmp/shots 07-dialogue-mu --large --notch
```
截圖由遊戲實際渲染，但使用軟體繪圖，顏色與手機可能略有差異。
