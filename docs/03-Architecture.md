# 技術與資料契約
根目錄放 project.godot。src/domain 使用純 RefCounted 規則，src/services 管讀寫與內容驗證，scenes 與 src/ui 管畫面，data 放靜態資料，tests 放無畫面測試。單一 GameSession 持有當前狀態。以整數計價及計分。
## 呼叫順序
load_catalog → new_game(seed) → scout → open_talks(id) → propose(id, share, turn) → sign(id, share) → set_slot(index, action_id) → preview(plan) → commit_week(plan, enter) → resolve_choice(event_id, option_id) → report。

scout 在程式中為播放劇情，由 `read_step` 與 `choose` 記錄，見 [SCOUTING_SYSTEM](SCOUTING_SYSTEM.md)。談合約見 [CONTRACT_SYSTEM](CONTRACT_SYSTEM.md)。sign 在程式中為 `sign_artist`，因 `sign` 是引擎內建函式，且必須先完成試演並談妥分成。plan 帶有週次，用來辨識舊週指令。畫面以 `preview_week` 取得預覽，再以 `commit_preview` 執行玩家確認過的那一份，內容不同時不執行。commit_week 後進入 report 階段，`close_report` 才前進到下一週或結束。enter 於 P1.5 加入徵選時一併加入。

預覽在副本運作，完全禁止修改正式狀態或推進亂數。拒絕重複提交與舊週指令。每筆結果帶來源 ID、金額、能力前後值、原因。週報從紀錄彙總。

帳本在記憶體中依週分頁，`GameState.ledger` 以週次對應該週紀錄，寫入後該頁唯讀。週報只讀取指定的那一週。預覽另外複製一份週次索引，不複製也不掃描歷史紀錄。`WeekReport` 內全是副本，修改週報不會影響帳本、其他週報或後續結算。
## 存檔
user:// 下三個手動槽及獨立自動槽，寫暫存、重讀驗證、保留前版備份後替換。每週結算與事件暫停時保存。讀檔先在副本完成版本遷移及驗證，未知新版拒讀且保留原檔。長整數亂數狀態以十進位字串寫入。

流程與中斷恢復見 [SAVE_SYSTEM](SAVE_SYSTEM.md)，欄位見 [SAVE_FORMAT](SAVE_FORMAT.md)。畫面透過 `GameService` 存讀檔，不直接操作檔案。第 2 版加入 `rival_id`、`scouting` 與 `story`，第 3 版在 `scouting` 加入關係與事件記憶，第 4 版加入談判經過與合約，第 5 版加入條款與忠誠度，第 6 版加入六項能力與 `potential`，第 7 版加入 `traits`、成長零頭與帳本的倍率，第 8 版加入成長公式的版本與各項倍率，第 9 版加入跨過的能力階段，第 10 版加入每週堂數的停課原因。`enter`、`pending_event`、`career` 與藝人的 `fans` 在對應玩法完成時，隨存檔版本遷移加入。

phase 目前為 scouting、planning、report、finished，choice 於 P1.5 加入。待選事件保存週次、選項與唯一鍵，讀回不得再次發錢。
## 能力與潛力
`Catalog.abilities` 由 `data/abilities.json` 載入。`AbilityRules.generate` 在開新遊戲時為每位新人決定 `Potential`，以 `SeededRng.derive` 取得彼此獨立的亂數，結果寫入 `CandidateState` 與存檔，見 [ABILITY_SYSTEM](ABILITY_SYSTEM.md)。
## 課程
`Catalog.courses` 由 `data/courses.json` 載入，每門課程同時是一種行程動作。`GameSession.courses_at(plan, slot)` 與 `weekly_lessons(plan)` 提供行程畫面需要的內容，與正式結算使用同一個函式，見 [COURSE_SYSTEM](COURSE_SYSTEM.md)。
## 人格與關係
`Catalog.people` 由 `data/people.json` 載入。`RelationshipRules` 以純整數計算，關係由起點與依序的事件推導，只能經由劇情效果改變，見 [RELATIONSHIP_SYSTEM](RELATIONSHIP_SYSTEM.md)。
## 事件資料
事件格式含 id、trigger、conditions、once、choices、effects，僅允許白名單效果，禁止動態執行字串。目前白名單為 `lock_slots` 與 `audition_bonus`，trigger 只有 `week_end`，完整範例見 `data/opening.json` 的 `joint_offer`。載入檢查 ID 唯一、外鍵、型別、金額與能力範圍。
## 手機畫面
以 1280×720 為基準，測 16:9 及 20:9 安全區。頂列週次、現金、租金，左側藝人與疲勞，中間七欄三列，底列預估與執行。點格開底部選單，長按僅提供捷徑。至少 48dp 觸控區。結算頁先列勝負與差距，點開才看明細。返回鍵先關面板，背景切換保存草稿。使用可離線顯示繁中的授權字型。

實作方式見 [UI_DESIGN](UI_DESIGN.md)。`AppShell` 持有共用的 `UiContext`、目前畫面與返回紀錄。畫面只透過 `GameSession` 的指令、預覽與週報，以及 `GameService` 存讀檔，不自行計算規則。劇情由 `StoryPlayer` 播放，見 [DIALOGUE_SYSTEM](DIALOGUE_SYSTEM.md)。
