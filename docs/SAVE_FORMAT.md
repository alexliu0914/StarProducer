# 存檔格式
目前版本為 10。實作在 `src/services/saves/save_envelope.gd` 與 `save_codec.gd`，各版的正式樣本在 `tests/fixtures/saves/`。
## 外層
每個存檔是一份 UTF-8 JSON 物件，開頭固定為：
```json
{"schema":10,"checksum":"<64 個十六進位字元>","cash":60000, ...}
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
|`roster`|陣列|已簽約藝人，每筆含 `id`、六項能力（`sing`、`act`、`dance`、`charm`、`speech`、`create`）、`fatigue`，第 4 版加入 `contract`，第 5 版加入 `loyalty`，第 6 版加入後四項能力，第 7 版加入 `rests`。目前最多一位，未簽約為空|
|`plan`|物件|`"0"`～`"20"` 對應動作 ID，未列出為休息。週報與結束階段保留已執行的行程|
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
### 第 1 版升級到第 2 版
讀檔時在記憶體中補上三個欄位，其他內容原封不動。下次存檔才寫成新版，舊檔成為備份。
|舊存檔|補上的內容|
|---|---|
|未簽約|空白的探索紀錄，從頭探索|
|已簽約（排程中、週報、結束）|簽約的藝人視為完成全部探索並揭露主能力，另一位見過面並加入對手|

### 第 2 版升級到第 3 版
標記、揭露的能力、已讀與選擇都不變，因此完成過試演的玩家不必重做，已簽約的玩家也不必重新簽約。
|欄位|補上的內容|
|---|---|
|`prep_day`|1，過去的探索都視為第 1 天|
|`visits`|見過面的為第 1 天|
|`story.read`|原本的節點都標為第 1 天。另外依標記補上新劇情中相當的段落結尾，因此隔天接著下一段，不會從頭認識|
|`facts`|交談過的補上當時已說過的一項：江沐禾有公司想改她的歌名，許知遠的媽媽想在片尾看到他的名字|
|`story.skipped`|空白|
|`relationship`|兩人各自的起點，熟悉度依進度增加：見面 5、觀察 5、交談 10、試演 10。沒有事件|

### 第 3 版升級到第 4 版
|欄位|補上的內容|
|---|---|
|`contract`|公司 40%，簽約日為 `prep_day`，沒有約定。已簽約的玩家不必重新簽約，之後的收入也維持 40%|
|`talks`|空白。已試演的玩家不必重做任何事，可以直接開始談|

帳本、現金、關係與劇情都不改變。
### 第 4 版升級到第 5 版
|欄位|補上的內容|
|---|---|
|`contract.terms`|`trial`，也就是修訂前的條款。分成維持 25% 到 60% 之中原本的數字，不會提高到 50%|
|`loyalty`|50，不追溯讓利|
|`talks.terms`|談過的為 `trial`，條件、剩餘次數與耐心都和更新前相同。沒談過的為空字串，之後直接使用新的條款|

帳本、現金、關係、劇情與談判經過都不改變。舊條款何時改用新的，見 [CONTRACT_SYSTEM](CONTRACT_SYSTEM.md)。

### 第 5 版升級到第 6 版
|欄位|補上的內容|
|---|---|
|`potential` 的 `sing`、`act`|初始值與上限維持更新前的固定數字：江沐禾 320、180，上限 900、500，許知遠相反。目前能力若高於上限則以目前能力為準|
|`potential` 的其餘四項|以存檔的 `seed` 與第 1 版產生規則決定|
|`potential.aptitude`|同上|
|`potential.generation`|0|
|`roster` 的四項能力|等於補上的初始值|

歌藝、演技、已取得的成長、合約、忠誠度、現金、帳本、關係、談判、日期與行程都不改變。只取決於存檔的種子，因此每次讀取都相同。所需的範圍與資質寫死在 `SaveMigrations`，不受 `abilities.json` 影響。`SeededRng.derive` 與 `AbilityRules.generate` 的第 1 版演算法也因此不可改變，由 `test_added_potential_is_frozen` 檢查。

### 第 6 版升級到第 7 版
|欄位|補上的內容|
|---|---|
|`traits` 的核心天賦|人物固定的兩項|
|`traits` 的正面與負面|以存檔的 `seed` 與第 1 版產生規則決定|
|`traits.generation`|0|
|`traits.known`|已簽約的為兩項核心，只試演過的為試演得知的一項，其他為空|
|`traits.progress`|空白，不追溯過去的課程|
|`rests`|全部為 0|
|帳本的 `effect`|課程為 100，其他為 0|
|帳本的 `rest`|0|

六維能力、潛力、資質、合約、忠誠度、現金、關係、日期與行程都不改變。過去的訓練不會補上天賦的加成，更新後的訓練才開始受影響。可抽取的名單與互斥寫死在 `SaveMigrations`，`TraitRules.generate` 的第 1 版演算法也因此不可改變，由 `test_added_traits_are_stable_and_frozen` 檢查。

### 第 7 版升級到第 8 版
|欄位|補上的內容|
|---|---|
|`rests` 與帳本的 `rest`|乘以 10000，數值完全相同|
|帳本的 `formula`|課程為 `legacy`，其他為空字串|
|帳本的 `gain`、`stage`、`condition`|0，因為當時沒有記錄|

能力、上限、天賦、揭露進度、行程、現金與歷史週報都不改變。課程 ID 沒有改變，因此排好的行程直接沿用，執行時使用新的公式。已經到達上限的能力，排好的課改為免費休息。

不屬於第 7 版的內容會被拒絕：帳本若出現 `formula`、`gain`、`stage` 或 `condition`，即使只有一個、即使是 0，都視為損壞。零頭必須是 0 到 99 的整數，由讀檔的檢查把關，JSON 讀成浮點數的整數不受影響。
### 第 8 版升級到第 9 版
|欄位|補上的內容|
|---|---|
|帳本的 `crossed`|空白，因為第 8 版的課程整堂只使用一個能力階段|

`formula`、能力與零頭都不改變。`staged` 的紀錄仍以第 8 版的公式核對，更新後的課程才使用 `segmented`。第 8 版只隨 PR #17 的測試 APK 發布，仍然完整支援。
### 第 9 版升級到第 10 版
內容完全不變，只確認沒有第 9 版不存在的停課原因。

**為什麼需要提高版本**：帳本多了一種 `reason`。沿用第 9 版時，修訂 1 的測試 APK 讀到新存檔會判斷為損壞，並可能改用較舊的備份。提高版本後，它會顯示「存檔較新」並保留原檔。

已經結算的週次不重算，即使同一項能力上了超過 3 堂。尚未執行的行程原樣保留，執行時才依每週上限處理。

步驟寫在 `SaveMigrations`，使用當時的固定資料，不讀取目前的遊戲內容，發布後不再修改。
## 擴充方式
任何欄位的新增、移除或改義都要：
1. 把 `SaveMigrations.CURRENT_SCHEMA` 加 1，並在 `SaveMigrations.released_steps()` 加入「前一版 → 新版」的步驟。
2. 更新 `SaveCodec`、本文件，並新增該版的正式樣本。舊樣本永久保留在測試中。

2026-12-28 核准、尚未實作的變更，見 [P1-DELIVERY-PLAN](P1-DELIVERY-PLAN.md) 的「存檔」：
* 第 1 到 9 版退役，第 10 版為最低支援的版本。退役後上方「舊樣本永久保留在測試中」只適用於第 10 版以後。
* 下一版評估寫入開局條件 `starting_cash`、`final_week`、`rent`，讓調整這些數值不影響舊存檔。
* 維持 `schema` 與 `catalog` 兩個版本號，不新增規則版本。

預定的擴充位置如下，目前都不寫入檔案：
|系統|位置|
|---|---|
|人物名冊|所有人物的能力、零頭、疲勞與先天條件，未實作，見 [P1.3G-1-PLAN](P1.3G-1-PLAN.md) 的「縮減後的範圍」。版本號以實作時為準。公司、`company_id` 與帳本的 `artist_id` 在 P1.3G-2 以後加入|
|徵選|帳本新增 `reason` 與來源 ID，現金推算方式不變|
|待選事件|新增 `phase` 值 `choice` 與頂層 `pending_event`|
|NPC 公司、設施|未來規劃。加入 `companies` 的公司，由當時的升級步驟建立，不以 0 或空值佔位|
|生涯紀錄|未來規劃。加入 `artists` 的人物|
|作品|未來規劃，位置待設計|

調整 `data/abilities.json` 的範圍只影響新遊戲，見 [ABILITY_SYSTEM](ABILITY_SYSTEM.md)，但不可移除已發布的資質。`data/traits.json` 也相同，已發布的天賦 ID 不可移除或改變種類。`data/courses.json` 的課程 ID 不可移除，也不可改成訓練別的能力，已發布的課程不可改為不開放。調整課程的數值不影響既有的帳本。調整 `data/opening.json` 時，若只改平衡數值且舊存檔仍合理，`version` 不變。移除 ID，或改變開局現金、`final_week`、`debt_grace_weeks`，都會讓部分舊存檔無法核對。這些改動須提高 `version`，並先決定舊存檔的處理方式。例如把遊戲延長到 4 週以後，已在第 4 週結束的存檔會不符合新的結束條件。

新增固定人物會改變存檔必須包含的名冊，因此必須提高存檔版本並提供升級步驟。只改美術、名稱或台詞不影響存檔結構，不需要升版（2026-12-28 決定）。
