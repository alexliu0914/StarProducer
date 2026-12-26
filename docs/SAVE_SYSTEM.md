# 存檔系統
格式見 [SAVE_FORMAT](SAVE_FORMAT.md)。全部離線，存在 `user://saves/`。
## 模組
|檔案|責任|
|---|---|
|`src/services/game_service.gd`|畫面唯一需要的入口。持有目前遊戲，負責開局、存讀檔與自動存檔|
|`saves/save_store.gd`|四個槽的讀寫、備份、替換與恢復|
|`saves/save_codec.gd`|遊戲狀態與存檔內容互轉，並檢查內容是否合法|
|`saves/save_envelope.gd`|檔頭、校驗碼與 JSON|
|`saves/save_migrations.gd`|舊格式逐版升級|
|`saves/save_files.gd`|檔案操作，測試可替換以注入錯誤|

規則層不知道存檔的存在。`GameSession` 只在簽約、結算與關閉週報成功後發出 `progressed` 訊號。
## 畫面如何使用
```gdscript
var service: GameService = GameService.new(ContentLoader.load_catalog().catalog)
service.autosaved.connect(_on_autosaved)          # 失敗時提醒玩家
service.start_new_game(seed)
service.session.sign_artist("mu")                 # 會自動存檔
service.save_game(SaveStore.Slot.MANUAL_1)
var result: LoadResult = service.load_game(SaveStore.Slot.AUTO)
```
* `inspect(slot)` 讀出內容但不影響目前遊戲，供存檔列表顯示週次、現金與時間。
* 讀檔成功才替換 `service.session`，因此畫面每次都要從 `service` 重新取得，不可長期保留舊的參照。
* `autosave()` 可直接呼叫，預留給事件暫停與 Android 進入背景。
### 讀檔結果
|狀態|意義|建議畫面|
|---|---|---|
|`LOADED`|正常|進入遊戲|
|`RECOVERED`|正式檔不可用，改用中斷的新檔或備份，見 `source` 與 `errors`|進入遊戲並說明進度可能較舊|
|`EMPTY`|沒有存檔|顯示空槽|
|`DAMAGED`|所有檔案都損壞|說明無法讀取|
|`UNREADABLE`|檔案存在但暫時讀不到，例如被其他程式鎖住|請玩家稍後再試，不要直接開新遊戲|
|`NEWER_SCHEMA`|由較新的遊戲建立|請玩家更新遊戲|
|`INCOMPATIBLE_CATALOG`|內容版本不同|說明版本不同|
|`MIGRATION_FAILED`|舊格式無法升級|保留原檔並回報問題|

後四種都不會改用較舊的備份。暫時讀不到的檔案可能是最新進度，若退回備份繼續玩，之後兩次存檔就會把它擠掉。
### 存檔結果
只有 `SAVED` 保證新進度已寫入，其他結果都保留原有進度。若連暫存檔都無法清除，之後仍可能讀到那份較新的內容。`PROTECTED` 表示槽內有新版、內容不同、無法升級或暫時讀不到的檔案，為避免毀掉它而拒絕覆寫。前三種須由玩家明確刪除該槽後才能使用。
## 檔案
以自動槽為例：
|檔案|用途|
|---|---|
|`auto.json`|正式存檔|
|`auto.json.bak`|上一份有效存檔|
|`auto.json.tmp`|寫入中的新檔，平時不存在|
|`auto.json.old`|替換期間暫放的更早備份，平時不存在|
|`auto.json.damaged`|最近一次被換下的損壞檔，只供診斷|
## 存檔流程
1. 檢查槽內現有檔案。有受保護的檔案就停止。
2. 若上次替換中斷，先把它做完。
3. 由目前狀態產生獨立的文字內容，寫入 `.tmp` 並關閉。
4. 重新讀取 `.tmp`，逐位元組比對並執行完整的讀檔檢查。
5. `.bak` 改名為 `.old`，正式檔改名為 `.bak`，`.tmp` 改名為正式檔。正式檔損壞時改移到 `.damaged`，備份不動。
6. 刪除 `.old`。

第 3 到第 5 步任何一步失敗時倒序還原，正式檔與備份都回到原樣，損壞的正式檔也會放回原處。第 6 步失敗仍視為存檔成功，留下的 `.old` 由下次存檔清理。還原本身也失敗時立即停手，由讀檔順序恢復。
### 為什麼不直接覆蓋
改名到已存在的檔案，在不同平台可能是一次完成，也可能是先刪除再搬移。這個流程的改名目標都是不存在的檔名，因此不依賴該行為，也不需要宣稱替換是原子的。代價是第 5 步中途會有短暫時間沒有正式檔。
### 中斷後的恢復
讀檔依序嘗試正式檔、`.tmp`、`.bak`、`.old`，只略過不存在或損壞的檔案，使用第一份有效的內容，不修改任何檔案。
|中斷位置|留下的檔案|讀到|
|---|---|---|
|寫入 `.tmp` 途中|正式檔、`.bak`、不完整的 `.tmp`|原進度|
|`.bak` 改名後|正式檔、`.old`、`.tmp`|原進度|
|正式檔改名後|`.bak`、`.old`、`.tmp`|新進度，`source` 為 `INTERRUPTED`|
|`.tmp` 改名後|新正式檔、`.bak`、`.old`|新進度|
## 自動存檔
簽約、每週結算、關閉週報（進入下一週或結束）成功後各存一次。排程、預覽、看週報與讀檔都不會觸發。

自動槽只有一個。開始新遊戲並簽約後，前一局的自動存檔會變成備份，再推進一次就會消失。日後的新遊戲畫面應提醒玩家。
## 驗證
|項目|方式|
|---|---|
|每一步失敗或中斷|`tests/test_save_store.gd`，13 種檔案配置乘 5 種錯誤，逐步注入|
|程序被強制終止|`tools/test_save_kill.sh`，僅 Linux|
|Windows 檔案行為|CI 的 `windows` 工作執行同一組測試|
|長期存檔|`tools/bench_saves.gd`|
## 已知限制
* **斷電不保證**：Godot 沒有提供強制寫入儲存裝置的函式。突然斷電時，最近一次存檔可能遺失或損壞，此時會改用備份。
* **存檔會佔用主執行緒**：時間隨帳本長度增加，數據見 [PROGRESS](../PROGRESS.md)。一年內約數十毫秒，多年存檔在手機上可能明顯停頓。
* **正式檔永久讀不到時**，遊戲不會自動改用備份，須先排除檔案權限等問題。
* **不支援同時開啟兩個遊戲**寫入同一個槽。
* 校驗碼只能發現意外損壞，玩家仍可自行修改存檔。
