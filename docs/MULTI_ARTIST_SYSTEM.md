# 多藝人經營架構
2026-12-27 由專案擁有者確定的長期方向。**目前沒有實作**，正式遊戲仍然只能簽約一位。分階段的實作計畫見 [P1.3G-PLAN](P1.3G-PLAN.md)，演藝圈見 [INDUSTRY_WORLD](INDUSTRY_WORLD.md)。
## 目標
從個人工作室開始，同時培養多位藝人、聘用經紀人，最後成為大型娛樂集團。首月體驗版維持一位。

|等級|公司|藝人上限（初步）|
|---|---|---|
|1|個人工作室|1|
|2|小型經紀公司|3|
|3|新興娛樂公司|5|
|4|中型娛樂公司|8|
|5|知名經紀公司|12|
|6|大型娛樂公司|20|
|7|頂尖娛樂集團|30|
|8|國際娛樂集團|50|
|9|娛樂帝國|100 以上|

人數上限一律由資料與規則計算，程式中不出現固定人數：
* **直接限制人數**，取最小值：公司等級、辦公室容量、經紀人管理能力，以及依實測效能訂出的技術上限。
* **決定能不能升級或擴建**，間接限制人數：公司聲望、公司資金、培訓設施。

最後一級能不能在手機上流暢運作，要等 P1.3G-4 實測後才能決定，不在此承諾。
## 目前的單人假設
以下由程式碼盤點，都是重構時必須處理的位置。

|位置|目前的假設|改為|
|---|---|---|
|`GameState.artist`|最多一位已簽約藝人|由名冊取得玩家公司的藝人|
|`GameState.candidates`|同時放「先天條件」與「玩家對他的了解」|先天條件移到人物本身，了解留在玩家的紀錄|
|`GameState.rival_id`、`GameSession.other_artist()`|簽下一位，另一位加入唯一的對手|人物的 `company_id`。「未簽約者加入對手」成為首月劇情的資料設定|
|`GameState.plan`|全公司只有一份行程|每位藝人各一份|
|`GameState.cash`、`debt_weeks`|直接放在遊戲狀態|移到玩家公司|
|`GameState.ledger`|每週固定 22 筆，全部屬於同一人|公司帳本，每筆記錄 `artist_id`，筆數不固定|
|`GameSession.sign_artist()`|簽約後直接進入排程階段|簽約只改變歸屬與合約，階段由遊戲流程決定|
|`GameSession.set_slot()`、`check_plan()`、`preview()`|沒有指定藝人|加上 `artist_id`，共用資源以整間公司檢查|
|`WeekRules.settle()`|只跑一位藝人的 21 格|依下方的固定順序執行全部藝人|
|`WeekReport.from_ledger()`|一週就是一個人的週報|公司總表，以及依 `artist_id` 篩選的個人週報|
|`SaveCodec`|`roster` 最多一筆，帳本依固定格數核對|見下方的存檔|
|`Story` 的 `signed`、`rival` 條件|依人物判斷|語意不變，改讀 `company_id`|
|劇本 `mu_signed_rival`、`yuan_signed_rival`、`yuan_rival_first_hello1`，以及 `ContractScreen` 的確認文字|一定有「另一位加入了對手」|加上對手條件。`{other}` 目前來自 `other_artist()`，要改為明確指定的人物|
|`Phase.SCOUTING` 與 `prep_day`|第一次簽約後探索永久結束，之後不能再探索或談判|探索與談判改為每週都能進行的行動，準備期只是首週之前的特例|
|`SaveCodec` 的 `signed_day`|必須等於 `prep_day`，因此不能有兩位不同天簽約的藝人|改為不晚於目前日期，並記錄簽約的週次|
|`ContractRules.cannot_cover_rent()`、`best_weekly_income()`|以一份合約的收入對照整間公司的租金，用於合約、談判畫面與劇情條件|改以全公司的收入計算|
|`GameSession.new_game()` 與 `_read_scouting()`|人物剛好等於 `opening.json` 的名單|固定人物與產生的人物都在名冊中，存檔檢查固定人物不可缺少|
|`OfficeScreen`、`ProfileScreen`、`SaveTicket`、`ContractScreen`、`DialogueScreen`、`CandidatesScreen`、`CityMapScreen`、`LocationScreen`|讀取唯一的藝人、另一位新人，或一個地點只有一人|名單與指定人物。介面在 P1.4 之後調整|
## 資料架構
```mermaid
flowchart TB
    State[GameState<br/>week、phase、公司名冊、人物名冊] --> Companies[companies<br/>CompanyState]
    State --> Artists[artists<br/>ArtistState，全部人物]
    State --> Player[player_company_id]
    State --> Known[knowledge<br/>玩家對每個人的了解]
    State --> Book[ledger<br/>玩家公司的帳本]
    Artists -- company_id --> Companies
    Known -- 同一個 ID --> Artists
    Book -- artist_id --> Artists
```
|類別|內容|
|---|---|
|`GameState`|`week`、`phase`、`prep_day`、`player_company_id`、`companies`、`artists`、`knowledge`、`story`、`ledger`、`world`|
|`CompanyState`|`id`、`name`、`cash`、`debt_weeks`、`reputation`、`level`、`facilities`、`manager_ids`、`strategy`（NPC 才有）|
|`ArtistState`|`id`、`template`、`company_id`、`potential`、`abilities`、`rests`、`traits`、`fatigue`、`loyalty`、`popularity`、`fame`、`contract`、`plan`、`management`、`career`、`joined_order`|
|`Knowledge`（原本的 `CandidateState`）|`marks`、`revealed`、`known_traits`、`trait_progress`、`visits`、`facts`、`relationship`、`talks`|

### 一份權威資料
* 每位人物不論是素人、玩家的藝人或其他公司的藝人，都只有一筆 `ArtistState`，由唯一且永不重複使用的 `id` 識別。
* 其他地方一律以 ID 引用：合約、帳本、排行榜、事件與劇情。
* **歸屬只記在 `ArtistState.company_id`，這是唯一的權威資料（2026-12-27 專案擁有者決定）。** 公司的名單由名冊推導，查詢為 `artists_of(company_id)`，不寫入存檔。需要加速時可以在記憶體建立索引，索引必須能隨時由名冊重建，不可同時保存兩份權威資料。
* 簽約前後是同一筆資料，因此能力、潛力、忠誠度與互動記憶不需要搬移或複製，也不會遺失。
* 玩家不知道的事只存在於 `ArtistState`，畫面仍只能經由 `known_ability` 等查詢取得。
### ID
固定劇情人物沿用 `mu`、`yuan`。程序生成的人物使用 `npc_` 加上流水號，流水號由世界狀態保存，退休後也不重複使用。
## 多人週結算
公司時間每週只推進一次。所有藝人的行程一起提交、一起結算。
### 執行順序
1. 提交前檢查全部行程：個人的規則、每週上限，以及共用設施與師資的容量。任何一項不合法就整週不執行，並指出衝突的藝人與格子。
2. 依格子 0 到 20 執行。同一格分成三步：
   1. **決定動作**：每位藝人依自己的疲勞決定執行或被迫休息。
   2. **支付費用**：依 `joined_order` 由小到大逐一扣款。公司餘額不足以支付某位的費用時，只有那一位改為休息，後面較便宜的項目仍可執行。
   3. **入帳與成長**：收入、能力與疲勞一起更新。
3. 21 格都結束後，依現有規則先處理徵選與共同作品的結果，再扣一次租金與固定支出，接著判斷負債與破產，最後才是週末事件。

同一格先付費、後入帳，因此結果只受付費順序影響，不受誰先領到收入影響。只有一位藝人時，結果與目前的規則完全相同。

`joined_order` 是加入公司時取得的流水號，保存在存檔。排序不使用 Dictionary 的順序、名稱或畫面上的排列。之後若要讓玩家調整優先順序，新增明確的欄位，不借用畫面排序。
### 對照需求的十項定義
|需求|定義|
|---|---|
|行程執行順序|先依格子，再依 `joined_order`|
|同時段資源衝突|提交前以容量檢查拒絕，不在結算時才搶奪|
|資金不足|只有付不出費用的那一位改為休息，原因記為 `NO_CASH`|
|收入歸屬|每筆依該藝人自己的合約分帳，記錄 `artist_id`|
|租金只扣一次|公司層級的紀錄，`artist_id` 為空字串|
|資金不重複計算|只有 `CompanyState.cash` 一個餘額，帳本每筆記錄變動後的餘額，讀檔時逐筆核對|
|共同演出不重複入帳|一場演出只有一筆總收入，見下方|
|公司與個人統計|都由同一份帳本推導，個人週報為篩選結果|
|預覽等於結算|沿用現行做法，兩者呼叫同一個函式|
|不受順序影響|測試時打亂名冊、公司與行程的加入順序，結果必須逐位元相同|
### 共同活動
* 共同演出是公司層級的一筆活動，包含參與者與格子。每位參與者的行程以活動 ID 占用該格，不各自產生收入。
* 結算時只計算一次總收入。先依活動規定的比重分給每位參與者的份額，除不盡的餘數依 `joined_order` 由前面的人各得 1 元，再依各自的合約分帳。所有份額相加等於總收入。
* 任何一位因疲勞無法參加時，活動如何處理由活動資料決定：取消，或由其他人演出並降低品質。
### 設施
每位藝人的同一項能力每週最多 3 堂，由各自的紀錄推算，加上 `artist_id` 之後仍然依藝人分開計算。

錄音室、排練室與師資都是有容量的資源，例如同一格最多 2 人。課程指定需要的資源，提交時逐格加總。
## 三種管理方式
|方式|行程由誰產生|限制|
|---|---|---|
|親自培養|玩家|無|
|半自動|系統依發展方向、培訓重點、工作量、疲勞上限與預算產生建議，玩家可修改|必須通過與玩家相同的 `check_plan`|
|委託經紀人|NPC 經紀人依自己的能力與風格產生|同上，並以週報與重大事件回報|

* 三種方式都只產生一般的 `WeekPlan`，結算不知道是誰排的，因此不可能繞過疲勞、費用、資源與合約。
* 切換管理方式不影響已經結算的週次。玩家隨時可以接回，下一次提交前都能修改。
* 重大合約、續約與解約一律由玩家決定。
## 規模與效能的初步估算
以下在開發用的 Linux 容器以目前的單人規則量得，**不是手機數據**，只用來找出瓶頸。

|項目|量測|100 位藝人的推估|
|---|---|---|
|一人一週結算|約 0.2 毫秒|約 20 毫秒|
|產生一位人物|約 0.06 毫秒|可忽略|
|一人一週的帳本|約 5 KB|每年約 26 MB|
|存檔時間|每 1 MB 約 210 毫秒|每年的帳本約 5 秒|

結論是**結算不是瓶頸，保存完整帳本才是**。因此多人之前必須先限制帳本的成長：最近幾週保留每一格的明細，更早的壓縮成摘要。
### 帳本的保留期限
2026-12-27 專案擁有者決定，P1.3G 才實作。
|段落|內容|保留|
|---|---|---|
|明細|每一格的行程、收入、費用、能力、倍率與零頭|最近 8 週|
|每週摘要|每人每週一筆：各類收入、費用、能力變化、被迫休息次數。公司每週一筆：租金、固定支出、週末餘額|最近 52 週|
|每年摘要|每人與公司每年一筆，由每週摘要加總|永久|
|核對點|明細開始前的週次、公司餘額、負債週數，以及每位藝人的能力、零頭與疲勞|只有最新一筆|
### 永久保存的生涯紀錄
與帳本分開，不受壓縮影響，每位藝人各自一份：
* 歷史合約，以及簽約當時的六維能力
* 累積收入
* 作品與得獎紀錄
* 出道日期
* 生涯重大事件
* 歷史最高排名
* 重要的劇情選擇及承諾

這些資料供未來的生涯履歷與歷史能力雷達圖使用，見 [BACKLOG](../BACKLOG.md)。
### 如何發現缺漏與不一致
目前的帳本每週固定 22 筆，而且從開局逐筆推算，因此任何缺漏都會被發現。壓縮後必須補上同等的保護，只核對明細是不夠的：
1. **每一週都記錄參與結算的藝人 ID**，依 `joined_order` 排列。每週必須剛好有「人數 × 21」筆明細，加上一筆公司租金與固定支出，順序固定。沒有這份名單，刪掉一整個人全休息的 21 筆也看不出來。
2. **由開局串到目前**：開局資金與每位藝人加入時的狀態，加上全部摘要，必須等於核對點。核對點加上明細，必須等於目前狀態。
3. 摘要的週次必須連續，每週的名單與摘要筆數必須相符。
4. 壓縮只能由明細計算產生，壓縮前後的公司餘額與能力必須相同。

測試必須包含：刪除一人的全部明細、刪除或修改一筆摘要、修改核對點，都要被拒絕。校驗碼只用來發現意外損壞，不能取代這些檢查。
### 保留 8 週的代價
以上面的量測推估，明細每人約 40 KB：

|人數|明細大小|存檔時間（開發容器）|
|---|---|---|
|1|約 40 KB|約 8 毫秒|
|20|約 0.8 MB|約 160 毫秒|
|100|約 3.9 MB|約 800 毫秒|

手機通常更慢，因此 20 人以上不能只靠減少週數。P1.3G-4 要比較的做法是：縮短明細格式、減少保留週數、把明細分檔只寫入改變的部分，以及在背景寫入。摘要每筆約 135 位元組，100 人 52 週約 0.7 MB，之後每年只增加約 14 KB。
## 存檔與升級
P1.3F-4 已為課程升級為第 10 版，因此 P1.3G-1 最早是第 11 版，以下稱「多人版」。P1.3G-2 加入摘要、核對點與每週名單，再升級一版。每次改變欄位都必須提高版本，不能共用同一版。
### 新格式
```json
{"week":2,"phase":"planning","prep_day":4,"player_company":"player",
 "companies":{"player":{"cash":61000,"debt_weeks":0,"level":1,"reputation":0,"facilities":[],"managers":[]},
              "shoreline":{"cash":0,"debt_weeks":0,"level":0,"reputation":0,"facilities":[],"managers":[]}},
 "artists":{"mu":{"company_id":"player","joined_order":1,"potential":{},"abilities":{},"fatigue":0,"loyalty":65,"contract":{},"plan":{},"management":"self"},
            "yuan":{"company_id":"shoreline","joined_order":1,"potential":{},"abilities":{},"fatigue":0}},
 "knowledge":{"mu":{"marks":[],"revealed":[],"visits":[],"facts":[],"relationship":{},"talks":{}},"yuan":{}},
 "ledger":[{"artist_id":"mu","week":1,"slot":0}]}
```
P1.3G-2 另外加入：
```json
{"settled":[{"week":1,"artist_ids":["mu"]}],
 "summaries":[{"week":1,"artist_id":"mu","income":0,"expense":0,"gains":{},"forced_rest":0},{"week":1,"artist_id":"","rent":8000,"cash_after":61000}],
 "checkpoint":{"week":0,"cash":60000,"debt_weeks":0,"artists":{"mu":{"abilities":{},"fatigue":0}}}}
```
### 由單人版升級
|原本|升級後|
|---|---|
|`cash`、`debt_weeks`|`companies.player`|
|`roster[0]` 的能力、疲勞、忠誠度、合約|同一位的 `artists`，`company_id` 為玩家公司，`joined_order` 為 1|
|`plan`|已簽約藝人的 `plan`。未簽約時本來就是空的|
|`scouting[id].potential`|`artists[id].potential`，未簽約者的 `abilities` 等於初始值|
|`scouting[id].traits`、`roster[0].rests`|天賦本身與零頭移到 `artists[id]`，`known` 與 `progress` 移到 `knowledge[id]`|
|`scouting[id]` 的其餘內容|`knowledge[id]`，逐欄搬移，不改內容|
|`rival_id`|該人物的 `company_id` 為岸線娛樂。未簽約時兩人的 `company_id` 都是空字串|
|`ledger` 的每一筆|加上 `artist_id`，租金為空字串。順序與金額不變|
|`story`、`week`、`phase`、`prep_day`、種子|不變|

### 保證不遺失
需求列出的六維能力、潛力、資質、天賦、忠誠度、疲勞、合約、歷史帳本、探索記憶與行程，各有一項獨立的測試，以第 1 到 10 版的全部正式樣本比對升級前後的值。另外：
* 升級後接著玩到第 4 週結束，結果必須與舊版接著玩完全相同。已經結束的樣本只比對讀取後的狀態。
* P1.3G-1 不壓縮帳本，因此能以原本的方式完整核對。P1.3G-2 才加入壓縮，並以同一份帳本比對壓縮前後的結果。
* 升級前的原檔依現有機制永久保留。
* 缺少或無法解讀的內容一律拒絕，不補成看似正常的資料。
