# 存檔格式
目前版本為 11。實作在 `src/services/saves/save_envelope.gd` 與 `save_codec.gd`，各版的正式樣本在 `tests/fixtures/saves/`。
## 外層
每個存檔是一份 UTF-8 JSON 物件，開頭固定為：
```json
{"schema":11,"checksum":"<64 個十六進位字元>","cash":60000, ...}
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
|`frame`|物件|這一局的前提，見下方「這一局的前提」。第 11 版新增|
|`week`|整數|1 到 `frame.final_week`|
|`phase`|文字|`scouting`、`planning`、`report`、`finished`|
|`cash`|整數|公司現金，可為負|
|`debt_weeks`|整數|連續負債週數|
|`roster`|陣列|已簽約藝人，每筆含 `id`、六項能力（`sing`、`act`、`dance`、`charm`、`speech`、`create`）、`fatigue`，第 4 版加入 `contract`，第 5 版加入 `loyalty`，第 6 版加入後四項能力，第 7 版加入 `rests`。目前最多一位，未簽約為空|
|`plan`|物件|`"0"`～`"20"` 對應動作 ID，未列出為休息。週報與結束階段保留已執行的行程，必須與帳本相同。排程階段的行程還沒有執行：ID 必須是 1 到 64 個字元的文字，但不必存在於目前的資料，也不必符合每週上限，見「擴充方式」第 4 點|
|`ledger`|陣列|全部結算紀錄，依週次與格子排列|
|`rival_id`|文字|加入競爭公司的新人。簽約前為空字串。第 2 版新增|
|`scouting`|物件|每位新人一筆，含 `marks` 與 `revealed`。第 2 版新增。第 3 版加入 `visits`、`facts`、`relationship`，第 4 版加入 `talks`，第 6 版加入 `potential`，第 7 版加入 `traits`|
|`prep_day`|整數|準備期第幾天，從 1 開始。簽約後不再改變。第 3 版新增|
|`story`|物件|`read` 為讀過的節點與讀到的準備期日期，第 2 版只有節點清單。`choices` 為各節點最近一次的選擇，會留下記憶的場景則為第一次。`skipped` 為這類場景當時略過的節點，第 3 版新增。第 2 版新增|

```json
"rival_id":"yuan",
"scouting":{"mu":{"potential":{"generation":1,"aptitude":"rising",
                               "start":{"sing":326,"act":190,"dance":156,"charm":270,"speech":126,"create":310},
                               "caps":{"sing":993,"act":739,"dance":821,"charm":975,"speech":808,"create":962}},
                  "traits":{"generation":1,"cores":["born_voice","writing_spark"],"positives":["rhythm","absolute_pitch"],
                            "negative":"stage_fright","known":["born_voice","writing_spark"],"progress":{"rhythm":1,"absolute_pitch":1}},
                  "marks":["met","observed","talked","auditioned"],"revealed":["sing"],"visits":[1,2],"facts":["cafe_job"],
                  "relationship":{"start":{"trust":25,"preference":30,"respect":35,"familiarity":0,"affinity":30,"wariness":60},
                                  "events":[{"source":"mu_first_ask","approach":"quiet_watch","change":{"trust":6,"wariness":-6},"setback":false}]},
                  "talks":{"terms":"rookie","basis":75,"moves":[{"day":2,"kind":"opened","asked":0,"offer":65},{"day":2,"kind":"accepted","asked":70,"offer":70}]}},
            "yuan":{ ... }},
"prep_day":2,
"story":{"read":{"mu_first_open1":1},"choices":{"mu_first_ask":"song"},"skipped":[]}
```
`marks` 為 `met`、`observed`、`talked`、`auditioned`。可簽約、已簽約與已入敵方由其他欄位推導，不另外記錄。

`potential` 是開新遊戲時決定的先天條件，之後不變：`start` 為初始能力，`caps` 為潛力上限，`aptitude` 為隱藏資質，`generation` 為產生規則的版本，0 代表由舊存檔補上。保存的是結果而不只是種子，因此日後調整規則不會改變既有的人物。規則見 [ABILITY_SYSTEM](ABILITY_SYSTEM.md)。

`traits` 是開新遊戲時決定的五項天賦，`generation` 的意義與 `potential` 相同。`known` 為玩家已知的項目，依得知的先後排列。`progress` 為其餘項目已經發揮作用的課程數，還沒有發揮作用的不列出。規則見 [TRAIT_SYSTEM](TRAIT_SYSTEM.md)。

`rests` 為六項能力各自的成長零頭，單位是百萬分之一點，0 到 999999。

`visits` 為由地圖前往他所在地點的日期，由早到晚且不重複。

`relationship` 保存認識之前的數值，以及依序發生的每一件事。`change` 是當時實際套用的變化，`setback` 記錄這件事是否讓對方失望，因為信任見底時無法再下降，不能由 `change` 推斷。目前數值由起點與變化相加，因此日後調整人格資料不會改變已發生的事。

`talks` 保存談判的每一步：日期、步驟、玩家要求的公司分成（沒有提案時為 0）、之後對方同意的公司分成。初始報價、目前提案、剩餘反提案次數、耐心與是否破裂都由 `moves` 推導，因此不會互相矛盾，也不會因為讀檔而回復。剩餘次數依目前的 `data/people.json` 計算，日後調整次數會影響進行中的談判。`basis` 是談過的最高接受上限，用來判斷關係加深後是否重新開價。暫時拒絕由 `relationship` 推導。規則見 [CONTRACT_SYSTEM](CONTRACT_SYSTEM.md)。

`terms` 是這一輪談判使用的條款，還沒談過時為空字串。較早的幾輪可能屬於舊條款，因此只有最後一次開價之後的步驟依 `terms` 檢查。

`contract` 為 `{"terms":"rookie","company_share":70,"signed_day":2,"promises":["offer_credit"]}`。`loyalty` 為簽約時結算的忠誠度，讀檔不會重新計算。

帳本每週 22 筆，格子 0～20 後接一筆租金（`slot` 為 -1）。每筆必有以下欄位：
```json
{"week":1,"slot":1,"reason":"planned","planned_id":"vocal","action_id":"vocal",
 "income":0,"artist_income":0,"expense":1500,"cash_after":60500,
 "stat":"sing","ability_before":320,"ability_after":334,"formula":"segmented","gain":12,"stage":100,"effect":120,"condition":100,"crossed":[],"rest":400000,"fatigue_before":12,"fatigue_after":27}
```
`formula` 為成長公式的版本：`segmented` 為目前的公式，`staged` 為第 8 版，`legacy` 為第 7 版以前，不是課程時為空字串。`crossed` 為途中跨進的能力階段，每一筆是起點與效率，例如 `[[400,75]]`。只有 `segmented` 會有內容。`gain` 為課程的基礎成長，`stage`、`effect`、`condition` 為能力階段、天賦與疲勞的百分比，`rest` 為結算後這項能力的零頭。`legacy` 只有 `effect` 與 `rest`。不是課程時都是 0。規則見 [COURSE_SYSTEM](COURSE_SYSTEM.md)。

`reason` 為 `planned`、`exhausted`、`capped`、`weekly_limit`、`locked`、`no_cash`、`rent`。週報不另外儲存，讀檔後由帳本重建。
## 這一局的前提
`frame` 記錄一局遊戲開始時決定、之後不再改變的三件事。開新遊戲時取當時 `data/opening.json` 的值；之後資料怎麼調整，這一局都照自己的 `frame`。
```json
"frame":{"starting_cash":60000,"final_week":4,"debt_grace_weeks":1}
```
|欄位|型別|合法範圍|用途|
|---|---|---|---|
|`starting_cash`|整數|0 到 1,000,000,000,000|開局現金。探索階段的 `cash` 必須等於它，帳本由它開始推算|
|`final_week`|整數|1 到 5200，而且不小於 `week`|最後一週。這一週的週報看完後遊戲結束；已結束的存檔必須在這一週或已破產|
|`debt_grace_weeks`|整數|0 到 5200|連續以負現金結束超過這個週數就破產|

* 必須剛好是這三個欄位。缺少、多出、型別不對或超出範圍都是不合法的內容。
* 範圍是 `GameFrame` 的固定常數，**不引用遊戲資料**：資料的上限日後可以調整，已經存檔的遊戲不應該因此讀不出來。範圍只用來擋住明顯不合理的值，上限遠低於整數可以精確表示的範圍，金額的加減不會溢位。
* 把 `final_week` 寫得很大不會讓讀檔多做任何事：帳本的筆數必須等於已經結算的週數乘以 22，讀檔依實際的筆數處理。
* 程式中是 `GameState.frame`（`src/domain/game_frame.gd`），建立後無法修改。
* 租金、收入、費用與其他數值不在這裡：它們隨時使用最新的資料。理由與完整的設計見 [SAVE-005-PLAN](SAVE-005-PLAN.md)。
## 數字
Godot 的 JSON 解析器把所有數字讀成浮點數，超過 9007199254740991 會失去精度。整數欄位只接受此範圍內沒有小數的值，64 位元數值一律存成文字。
## 讀檔檢查
* 欄位必須完全相符，缺少或多出都拒絕。允許未知欄位會讓下次存檔默默丟掉它們。
* 藝人、動作、階段與原因的 ID 必須存在，數值必須在範圍內。
* 帳本依固定順序逐筆核對，因此缺漏、重複與順序錯誤都會被發現。
* `potential` 必須剛好有六項，初始值不高於上限，上限不超過 1000，資質必須存在。不與目前模板的範圍比較。
* 從開局現金與 `potential.start` 逐筆推算，結果必須等於存檔記錄的現金、能力、零頭、疲勞與負債週數。到達上限的能力不可有零頭。途中若已破產，就不可再有之後的週次。
* `segmented` 與 `staged` 的紀錄以自己的數字和當時的公式重算，能力、零頭與跨過的階段必須完全相同。`legacy` 的紀錄只檢查是否連續，零頭必須是 10000 的倍數。較舊的公式不可出現在較新的公式之後。都不讀取目前的課程數值。
* `crossed` 最多 20 筆，起點必須高於上課前的能力、由低到高而且不超過 1000，效率為 1 到 1000。
* `capped` 的能力必須真的等於上限，`locked` 與 `weekly_limit` 的能力必須還沒到上限，三者都只能用於課程。
* 出現 `weekly_limit` 的那一週，同一項能力之後不可再有成功的課，而且各項能力的上限必須一致。不與目前的 `weekly_limit` 比較，沒有這種停課的週次也不檢查堂數，因此舊紀錄與日後調整上限都不受影響。
* `traits` 必須剛好有兩項核心、兩項不同的正面與一項負面，種類正確而且存在。`known` 與 `progress` 只能是自己的天賦，不可同時出現在兩邊。不與人物目前的核心天賦比較，也不重新檢查互斥，因此日後調整資料不會讓舊存檔失效。
* 尚未執行的排程必須符合目前規則。週報與結束階段的行程只需與帳本相同，不重新套用每週上限。

* `scouting` 必須剛好包含所有新人，標記不可缺少先決步驟，已簽約的藝人必須完成試演。
* 關係事件的 `source` 不可重複，逐一累加的每一步都必須在 0 到 100。不檢查做法與情報是否仍存在。
* 談判的步驟必須由開價開始，破裂或結束之後只能重新接觸或重新開價，日期由早到晚，分成必須是該條款可以選擇的數字。
* 同意提高或接受讓利後的條件必須等於玩家的要求。讓利與收回後必須變低，同意、折衷與先問理由必須變高，而且不超過要求。聽條件、拒絕、破裂、結束與重新接觸都不可改變條件。
* 合約的分成必須等於談判最後的條件。由第 3 版升級的合約沒有談判紀錄，必須是 40%。合約是否合法依簽約時的條款判斷，和新合約可以選擇的範圍分開，因此 25% 的舊合約一直有效。`loyalty` 為 0 到 100。`signed_day` 等於 `prep_day`。
* `visits` 與 `read` 的日期都不可晚於 `prep_day`。
* `rival_id` 必須是另一位新人，未簽約時必須為空。
* `story` 只檢查形狀，不檢查節點是否存在，因此改寫劇情不會讓舊存檔失效。

不檢查單筆收入是否等於目前的打工金額，因此日後調整平衡時不必改變這些檢查。
## 版本
|版本|發布於|改變|
|---|---|---|
|1|P1.2|首個格式|
|2|P1.3C|新增 `rival_id`、`scouting`、`story`|
|3|P1.3E|`scouting` 的每位新人新增 `visits`、`facts`、`relationship`，`story` 新增 `skipped` 並記錄讀到的日期，頂層新增 `prep_day`|
|4|P1.3E-3|`roster` 的藝人新增 `contract`，`scouting` 的每位新人新增 `talks`|
|5|P1.3E-3 修訂 1|`contract` 與 `talks` 新增 `terms`，`roster` 的藝人新增 `loyalty`|
|6|P1.3F-1|`scouting` 的每位新人新增 `potential`，`roster` 的藝人新增四項能力|
|7|P1.3F-3|`scouting` 的每位新人新增 `traits`，`roster` 的藝人新增 `rests`，帳本新增 `effect` 與 `rest`|
|8|P1.3F-4|零頭改為百萬分之一點，帳本新增 `formula`、`gain`、`stage`、`condition`，`reason` 新增 `locked` 與 `capped`|
|9|P1.3F-4 修訂 1|帳本新增 `crossed`，`formula` 新增 `segmented`|
|10|P1.3F-4 修訂 2|`reason` 新增 `weekly_limit`，沒有新增欄位|
|11|SAVE-005B|頂層新增 `frame`|
### 支援的版本
**第 10 版是最低支援的版本。** 第 1 到 9 版的升級步驟已於 2026-12-29 退役（SAVE-003），當時的規則保存在 [progress/SAVE-UPGRADES-1-9](progress/SAVE-UPGRADES-1-9.md)。

* 第 1 到 9 版的存檔不再升級，也不解讀內容。讀取時辨識為 `RETIRED_SCHEMA`，受到保護，見 [SAVE_SYSTEM](SAVE_SYSTEM.md) 的「受保護的存檔」。
* 升級後已經存成第 10 版的進度仍然是合法的第 10 版存檔。它們帶有新遊戲不會產生的內容，本文件的欄位說明與「讀檔時的核對」都仍然適用：`formula` 為 `legacy` 或 `staged` 的帳本、舊條款的合約與談判、沒有談判紀錄的 40% 合約，以及 `generation` 為 0 的潛力與天賦。
* 下一次改變格式必須提供由第 11 版升級的步驟。
### 由第 10 版升級
第 10 版的存檔讀取時在記憶體中升級為第 11 版（`SaveMigrations._add_frame`），唯一的改動是加入：
```json
"frame":{"starting_cash":60000,"final_week":4,"debt_grace_weeks":1}
```
* 這三個值是第 10 版當時的事實，寫死在步驟中。**不讀取目前的遊戲資料，也不由存檔的現金或帳本推算。** 由內容推算會讓被改過金額的存檔得到與自己相符的開局現金，通過原本通不過的檢查。
* 升級後的內容交給第 11 版完整的讀檔檢查。通不過時結果是 `MIGRATION_FAILED`，原檔受保護。第 10 版原本拒絕的內容，升級後仍然拒絕。
* 第 10 版的內容已經有 `frame` 欄位時不升級，結果同樣是 `MIGRATION_FAILED`。
* 步驟不使用時間與亂數，不修改傳入的內容。同一份存檔升級多少次都得到相同的結果，`seed` 與 `rng_state` 不變。
* 讀取、瀏覽與預覽都不改動檔案。第一次存檔時才寫成第 11 版，之前先把第 10 版的原檔另存一份，見 [SAVE_SYSTEM](SAVE_SYSTEM.md) 的「升級前的原檔」。
* 由第 1 到 9 版升級而來的第 10 版內容（舊公式的帳本、舊條款的合約、產生版本 0 的潛力、沒有上限時排的行程）原樣保留，第 11 版繼續接受。
## 讀檔時依賴目前資料的項目
2026-12-29 由 SAVE-004 盤點，對照 `save_codec.gd` 與 `ledger_audit.gd` 的每一處。SAVE-005B 之後，開局現金、最後一週與負債寬限改為使用存檔自己的 `frame`，下表已經更新。

「目前的資料」指 `data/` 載入的 `Catalog`。調整左欄的資料，就可能讓原本合法的存檔變成受保護（`REJECTED`）。
### 歷史帳本（`LedgerAudit`）
|檢查|依賴的目前資料|調整資料的後果|帳本自己是否保存|
|---|---|---|---|
|探索階段的現金必須是開局現金；推算由開局現金開始|**不依賴資料。** 使用存檔的 `frame.starting_cash`|調整開局現金只影響新的遊戲|是，第 11 版起|
|還沒到最後一週就連續負債超過寬限，不應有之後的帳本|**不依賴資料。** 使用存檔的 `frame.debt_grace_weeks`|調整寬限只影響新的遊戲|是，第 11 版起|
|`planned_id`、`action_id` 必須是存在的行程|`actions` 與 `courses.json` 的 ID|移除或改名一個行程，用過它的存檔都對不上|保存了 ID，沒有保存它是不是課程|
|`stat` 必須等於 `action_id` 訓練的能力；因門檻、上限或每週堂數停課的 `planned_id` 必須是課程|課程對應的能力（`Catalog.ability_of`）|改變一門課訓練的能力，上過它的存檔都對不上|`stat` 保存了結果，可以改為只核對前後一致|
|每週 21 格加一筆租金|程式常數 `WeekPlan.SLOT_COUNT`，不是資料|—|—|
|六項能力的名稱、能力上限 1000、零頭的單位|程式常數 `Abilities.IDS`、`Abilities.MAXIMUM`、`AbilityRules.POINT`|—|—|
|成長以帳本記錄的 `gain`、`stage`、`effect`、`condition`、`crossed` 重算|**不依賴資料。** 使用 `AbilityRules.train` 的演算法|調整課程的成長、階段效率、天賦倍率或疲勞倍率都不影響既有的紀錄。改變 `train` 的演算法則會影響，需要新的 `formula`|是|
|個人上限|存檔的 `potential.caps`|不受 `abilities.json` 的範圍影響|是|

帳本**沒有核對**、因此不依賴資料的項目：每一筆的 `income`、`expense` 是否等於該行程目前的收入與費用，租金的金額，`artist_income` 與分成是否相符，被迫休息的原因是疲勞、沒錢還是門檻，以及被迫休息那一格原本排的是什麼。只核對現金逐筆連續。因此調整打工收入、課程費用、租金與門檻都不影響既有的存檔；代價是手動修改而且自洽的存檔無法分辨，這一點 [SAVE_SYSTEM](SAVE_SYSTEM.md) 的「已知限制」已經說明。
### 其餘內容（`SaveCodec`）
|檢查|依賴的目前資料|調整資料的後果|
|---|---|---|
|內容版本必須相同|`opening.json` 的 `version`|提高就讓所有存檔成為 `INCOMPATIBLE_CATALOG`，沒有升級路徑|
|`week` 不超過最後一週；已結束的存檔必須在最後一週或已破產|**不依賴資料。** 使用存檔的 `frame.final_week`|調整期限只影響新的遊戲|
|已破產的存檔不可停在排程階段|**不依賴資料。** 使用存檔的 `frame.debt_grace_weeks`|同帳本|
|~~尚未結算的行程必須通過 `GameSession.check_plan`~~ SAVE-005C 起不再檢查|行程的每週次數上限（`weekly_limit`）、`event_only`、課程是否開放、行程是否存在|調低上限、關閉課程或移除行程，排了它的存檔照常讀取，那些格子由玩家修正後才能結算|
|行程的每一格必須是存在的行程|`actions` 與 `courses.json` 的 ID|同帳本|
|`scouting` 必須剛好包含所有人物；`roster` 的人必須存在|`opening.json` 的 `artists`|新增或移除固定人物，所有存檔都對不上。依決策必須提高 `schema`|
|合約與談判的條款必須發布過；分成必須是該條款可以選的|`people.json` 的 `contract_terms`|移除條款或縮小分成範圍，用過它的存檔對不上|
|潛力與天賦的產生版本不高於目前的版本|`abilities.json`、`traits.json` 的 `generation`|只會提高，不受影響|
|資質與每一項天賦必須存在，天賦的種類必須相符|`abilities.json` 的 `aptitudes`，`traits.json`|移除資質或天賦、改變天賦的種類，擁有它的存檔對不上|
|關係的六項數值名稱與範圍|程式常數 `People.AXES`、`People.AXIS_MAX`|—|

刻意不依賴資料的：潛力的數值不與 `abilities.json` 的範圍比較；天賦不與人物的核心天賦比較，也不檢查互斥；關係事件的做法、情報與約定不檢查是否仍存在；劇情的節點不檢查是否仍存在。
### SAVE-005 的決定
2026-12-29 核准，完整內容見 [SAVE-005-PLAN](SAVE-005-PLAN.md)。
1. **已實作（SAVE-005B）**：第 11 版新增 `frame`，上表中原本依賴開局現金、最後一週與負債寬限的檢查改為使用存檔自己的值。由第 10 版升級時使用凍結的 60000、4、1。
2. `rent` 不寫入。歷史帳本使用當時保存的實際收支，不以現行數值重算；現有的檢查全部保留，不降低強度，也不新增金額的核對。
3. **已實作（SAVE-005A）**：已發布的持久化 ID 以自動化測試保護，不寫入存檔。
4. **已實作（SAVE-005C）**：尚未執行的行程違反排程限制時不再拒絕整份存檔，行程原樣保留，由 `GameSession.plan_problems` 標示。帳本中的 ID 仍然必須存在。
5. 保留內容版本與「不同就拒絕」的行為。只有專案擁有者明確決定停止支援既有的內容版本時才提高。
6. 不新增 `game_id`。
## 擴充方式
任何欄位的新增、移除或改義都要：
1. 把 `SaveMigrations.CURRENT_SCHEMA` 加 1，並在 `SaveMigrations.released_steps()` 加入「前一版 → 新版」的步驟。
2. 更新 `SaveCodec`、本文件，並新增該版的正式樣本。第 10 版以後的樣本永久保留在測試中，規則見 `tests/fixtures/saves/README.md`。
3. 升級的流程（逐步執行、失敗時保護原檔、升級前的原檔另存一份）由 `test_save_store.gd`、`test_original_keeping.gd` 與 `tools/test_save_kill.sh` 以前一版的格式與正式的步驟驗證。新增版本時，把 `SaveTestCase.older_bytes` 改為寫出新的前一版。
4. 改變格式之前與之後各執行一次 `tools/characterize_saves.sh`，以 `tools/compare_characterizations.py` 比較：接受與拒絕、接受後的狀態、接著玩到結束的結果與之後的亂數都不可以改變。

新增固定人物同樣要提高存檔版本，只加資料會讓所有既有存檔受到保護。首發加入唐心妍與周以辰時的要求見 [LAUNCH_SCOPE](LAUNCH_SCOPE.md) 的「SAVE 系列」，尚未實作。首發的 52 週本身不需要升版，每一局使用自己的 `final_week`，見 [YEAR_ONE_PLAN](YEAR_ONE_PLAN.md) 的「存檔與相容性」。
