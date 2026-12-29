# 進度
只記錄目前狀態、下一步、限制與索引。過去的完整紀錄在 [docs/progress](docs/progress/)，目前生效的計畫在 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md)。
## 目前狀態，2026-12-28
|項目|狀態|
|---|---|
|main|`0adb326dd26e081305a3ae5cb427434f22396c62`，P1.3F-4、ART-OPT-001 與規劃修訂（PR #24）已合併，存檔第 10 版|
|可以玩的範圍|開場、探索、談判與簽約。每週排程、徵選與事件還沒有畫面|
|規則已完成、沒有畫面|排程、預覽、週報、六類課程、每週堂數、疲勞、租金、負債與破產|
|沒有實作|徵選結算、事件與 `choice` 階段、對手成長、粉絲、作品、結局畫面|
|開發方向|2026-12-28 重新排定：先完成單人的養成循環，多藝人與演藝圈在 P1.6 之後重新評估|
|Android 與 Windows 實機|15 項維持 **DEFERRED**，見 [TESTING](docs/TESTING.md)。專案擁有者目前沒有時間實機測試，其餘未實機確認的項目為 PENDING DEVICE VALIDATION|
## 最近一次更新：SAVE-001 存檔保護，2026-12-28，待審查
由 main `0adb326` 建立。**沒有改變存檔格式與版本、遊戲規則、數值與素材，沒有移除第 1 到 9 版。**
### 根本原因
`SaveStore._parse` 只把舊格式的解碼失敗改為受保護的 `MIGRATION_FAILED`。目前格式的存檔在校驗碼正確、但內容不符合目前規則時，維持 `DAMAGED`，與位元損壞無法區分。於是讀檔自動改用較舊的備份，下一次存檔把原檔移到畫面讀不到的 `.damaged`，再下一次連備份也被擠掉。調整一個數值就會觸發。
### 完成範圍
* 新增讀檔狀態 `REJECTED`：校驗碼正確但解碼失敗。它受到保護，不可載入，也不會被移動、改名或覆寫。校驗碼正確但不是 JSON 的檔案也歸入這一類。
* 主檔與備份的四種組合各有明確的結果，見 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 的「受保護的存檔」。主檔受保護時不自動改用備份，玩家可以明確選擇。
* 封存後清除：槽內每個檔案原樣另存並重讀比對，全部確認後才清除原槽。結果分成沒有封存、已封存但還沒清出、已封存並清出三種，畫面分別說明。
* 既有的封存檔一律不移除、不覆寫：內容相同就沿用，讀不到就回報失敗，內容不同就改用下一個名稱。
* 遊戲自動清除探索槽時，受保護的檔案先封存。先前會直接刪除。
* 存讀檔畫面：受保護的槽顯示原因，點選後提供讀取較舊的備份或封存，不再提供一定會失敗的覆寫。
* 由 PR #22 取用 13 份第 10 版原始樣本，預期結果在測試中重新指定。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py save_store
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|修正前|RED|新測試 13 項中 8 項失敗：改動資料後狀態為 `DAMAGED`、存檔回傳 `SAVED`、原檔被移到 `.damaged`、主檔受保護時改用備份|
|修正後|GREEN|`test_save_protection.gd` 27 項、`test_saves_screen.gd` 26 項、`test_save_store.gd` 19 項全部通過|
|審查 ISSUE-001、ISSUE-002|RED 後 GREEN|修正前 8 項失敗：既有的副本讀不到或內容不同時被移除並重寫、重讀回報錯誤仍清除原槽、清除失敗時畫面顯示「沒有封存，沒有任何改變」。修正後全部通過|
|`tools/verify.sh`|PASS|本機 Linux，結果見 PR|
|變異檢查|見 PR|`save_store`、`save_envelope`、`saves_screen`、`game_service` 四個檔案|
|既有的存讀檔與備份復原|沒有退化|`test_save_store.gd` 與 `tools/test_save_kill.sh` 的結果見 PR|
|實機|未執行|PENDING DEVICE VALIDATION|

驗收表逐項的結果見 PR 說明。既有測試有兩處配合新行為修改，沒有減少檢查：`test_save_store.gd` 的全局面測試改為每次使用空的槽（原本在同一個槽混用不同的開局現金），`test_saves_screen.gd` 的新版存檔測試改為確認不提供覆寫。
### 畫面位置
存讀檔畫面的票根與提示視窗，沒有新增畫面與截圖。
### 限制
* 封存副本存在 `user://saves/`，遊戲內沒有瀏覽或還原封存副本的畫面，沒寫完的副本也不會自動清理。已列入 [BACKLOG](BACKLOG.md)。
* 讀取較舊的備份後，該槽仍受保護，自動槽受保護時每次自動存檔都會提醒，直到玩家封存或刪除。
* 開局現金、`final_week` 等數值改動後，舊存檔是受保護而不是可以讀取。讓它們可以讀取屬於 SAVE-005。
* 手機上的檔案行為沒有驗證：PENDING DEVICE VALIDATION。
* PR #22 維持原狀。SAVE-005 需要的「讀檔時依賴目前資料的項目」盤點尚未進行。
## 下一步
依 [P1-DELIVERY-PLAN](docs/P1-DELIVERY-PLAN.md) 的「後續的 PR」。SAVE-001 審查並合併後：
1. SAVE-002 跨進度覆寫警告，與 SAVE-001 修改相同的檔案，必須接在其後
2. FIX-001 測試與 CI 的可信度
3. FIX-002 待機不重繪
4. P1.4-PRE 前置修正

第 2 到 4 項彼此沒有依賴，可以同時進行。SAVE-003 接在 SAVE-002 之後。
## 已知的問題
2026-12-28 全專案審查發現，尚未修正。編號對應 P1-DELIVERY-PLAN 的 PR。

|問題|位置|處理|
|---|---|---|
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
