# 技術與資料契約
根目錄放 project.godot。src/domain 使用純 RefCounted 規則，src/services 管讀寫與內容驗證，scenes 與 src/ui 管畫面，data 放靜態資料，tests 放無畫面測試。單一 GameSession 持有當前狀態。以整數計價及計分。
## 呼叫順序
load_catalog → new_game(seed) → scout → sign(id) → set_slot(index, action_id) → preview(plan) → commit_week(plan, enter) → resolve_choice(event_id, option_id) → report。

sign 在程式中為 `sign_artist`，因 `sign` 是引擎內建函式。plan 帶有週次，用來辨識舊週指令。commit_week 後進入 report 階段，`close_report` 才前進到下一週或結束。enter 於 P1.5 加入徵選時一併加入。

預覽在副本運作，完全禁止修改正式狀態或推進亂數。拒絕重複提交與舊週指令。每筆結果帶來源 ID、金額、能力前後值、原因。週報從紀錄彙總。

帳本在記憶體中依週分頁，`GameState.ledger` 以週次對應該週紀錄，寫入後該頁唯讀。週報只讀取指定的那一週。預覽另外複製一份週次索引，不複製也不掃描歷史紀錄。`WeekReport` 內全是副本，修改週報不會影響帳本、其他週報或後續結算。
## 存檔
user:// 下三個手動槽及獨立自動槽，寫暫存、重讀驗證、保留前版備份後替換。每週結算與事件暫停時保存。讀檔先在副本完成版本遷移及驗證，未知新版拒讀且保留原檔。長整數亂數狀態以十進位字串寫入。以下為簽約後範例。
```json
{"schema":1,"catalog":1,"seed":"42","rng_state":"42","week":1,"phase":"planning","cash":60000,"debt_weeks":0,"roster":[{"id":"mu","sing":320,"act":180,"fatigue":0,"fans":0}],"rival_id":"yuan","plan":{},"enter":false,"pending_event":null,"flags":{},"ledger":[],"career":[]}
```
plan 以字串 0～20 對應動作 ID，未列為休息。phase 可為 planning、choice、report、finished。待選事件保存週次、選項與唯一鍵，讀回不得再次發錢。後續事件格式含 id、trigger、conditions、once、choices、effects，僅允許白名單效果，禁止動態執行字串。目前白名單為 `lock_slots` 與 `audition_bonus`，trigger 只有 `week_end`，完整範例見 `data/opening.json` 的 `joint_offer`。ledger 存為依週次排列的單一陣列，讀檔時再依週分頁。載入檢查 ID 唯一、外鍵、型別、金額與能力範圍。
## 手機畫面
以 1280×720 為基準，測 16:9 及 20:9 安全區。頂列週次、現金、租金，左側藝人與疲勞，中間七欄三列，底列預估與執行。點格開底部選單，長按僅提供捷徑。至少 48dp 觸控區。結算頁先列勝負與差距，點開才看明細。返回鍵先關面板，背景切換保存草稿。使用可離線顯示繁中的授權字型。
