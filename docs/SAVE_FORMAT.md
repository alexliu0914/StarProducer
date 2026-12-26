# 存檔格式
目前版本為 1。實作在 `src/services/saves/save_envelope.gd` 與 `save_codec.gd`，正式樣本在 `tests/fixtures/saves/schema_1.json`。
## 外層
每個存檔是一份 UTF-8 JSON 物件，開頭固定為：
```json
{"schema":1,"checksum":"<64 個十六進位字元>","cash":60000, ...}
```
* `{"schema":數字,` 永久不變。其他任何部分改版後，舊版遊戲仍能認出這是新版存檔。若換成支援的版本號後校驗碼完全吻合，代表損壞的是版本號本身，視為一般損壞。
* `checksum` 是移除 `"checksum":"…",` 之後整個檔案的 SHA-256。用來發現意外損壞，不是防竄改機制。
* 直接對位元組計算，不受引擎的數字格式影響。
## 欄位
|欄位|型別|說明|
|---|---|---|
|`catalog`|整數|內容版本，等於 `data/opening.json` 的 `version`|
|`game_version`|文字|存檔時的遊戲版本，只供顯示|
|`saved_at`|整數|UTC Unix 秒數，只供顯示。來自裝置時鐘，不用來判斷新舊|
|`seed`、`rng_state`|文字|64 位元整數的十進位寫法|
|`week`|整數|1 到最後一週|
|`phase`|文字|`scouting`、`planning`、`report`、`finished`|
|`cash`|整數|公司現金，可為負|
|`debt_weeks`|整數|連續負債週數|
|`roster`|陣列|已簽約藝人，每筆含 `id`、`sing`、`act`、`fatigue`。第 1 版最多一位，未簽約為空|
|`plan`|物件|`"0"`～`"20"` 對應動作 ID，未列出為休息。週報與結束階段保留已執行的行程|
|`ledger`|陣列|全部結算紀錄，依週次與格子排列|

帳本每週 22 筆，格子 0～20 後接一筆租金（`slot` 為 -1）。每筆必有以下欄位：
```json
{"week":1,"slot":1,"reason":"planned","planned_id":"vocal","action_id":"vocal",
 "income":0,"artist_income":0,"expense":1500,"cash_after":60500,
 "stat":"sing","ability_before":320,"ability_after":332,"fatigue_before":12,"fatigue_after":27}
```
`reason` 為 `planned`、`exhausted`、`no_cash`、`rent`。週報不另外儲存，讀檔後由帳本重建。
## 數字
Godot 的 JSON 解析器把所有數字讀成浮點數，超過 9007199254740991 會失去精度。整數欄位只接受此範圍內沒有小數的值，64 位元數值一律存成文字。
## 讀檔檢查
* 欄位必須完全相符，缺少或多出都拒絕。允許未知欄位會讓下次存檔默默丟掉它們。
* 藝人、動作、階段與原因的 ID 必須存在，數值必須在範圍內。
* 帳本依固定順序逐筆核對，因此缺漏、重複與順序錯誤都會被發現。
* 從開局現金與初始能力逐筆推算，結果必須等於存檔記錄的現金、能力、疲勞與負債週數。途中若已破產，就不可再有之後的週次。
* 尚未執行的排程必須符合目前規則。週報與結束階段的行程只需與帳本相同，不重新套用每週上限。

不檢查單筆收入是否等於目前的打工金額，因此日後調整平衡時不必改變這些檢查。
## 擴充方式
任何欄位的新增、移除或改義都要：
1. 把 `SaveMigrations.CURRENT_SCHEMA` 加 1，並在 `SaveMigrations.released_steps()` 加入「前一版 → 新版」的步驟。
2. 更新 `SaveCodec`、本文件，並新增該版的正式樣本。舊樣本永久保留在測試中。

預定的擴充位置如下，目前都不寫入檔案：
|系統|位置|
|---|---|
|多藝人|`roster` 增加筆數，帳本紀錄加入 `artist_id`|
|徵選|帳本新增 `reason` 與來源 ID，現金推算方式不變|
|劇情與待選事件|新增 `phase` 值 `choice` 與頂層 `pending_event`、`flags`|
|NPC 公司、關係、作品、生涯紀錄、設施|各自一個頂層欄位，遷移時補上空值|

調整 `data/opening.json` 時，若只改平衡數值且舊存檔仍合理，`version` 不變。移除 ID，或改變開局現金、初始能力、能力上限、動作訓練的能力、`final_week`、`debt_grace_weeks`，都會讓部分舊存檔無法核對。這些改動須提高 `version`，並先決定舊存檔的處理方式。例如把遊戲延長到 4 週以後，已在第 4 週結束的存檔會不符合新的結束條件。
