# 對話系統
劇情在 `data/story.json`。地點與人物介紹在 `data/world.json`。

審稿請看由資料產生的四份文件：[完整劇本](STORY_SCRIPT.md)、[分支流程圖](STORY_FLOW.md)、[三種相處方式的實際對話](STORY_ROUTES.md)、[談判的實際對話](NEGOTIATION_ROUTES.md)。
## 模組
|檔案|責任|
|---|---|
|`src/services/story_validator.gd`|啟動時檢查劇情資料，任何錯誤都不載入|
|`src/domain/story.gd`|型別化的場景、節點、條件與效果|
|`src/domain/story_player.gd`|把玩家的一個動作走完：前進、選擇或快轉。對外的節點、場景與選項都是副本|
|`src/domain/game_session.gd`|持有正式劇情與目前的節點，決定下一個節點，判斷條件、執行效果。劇情只能透過這裡改變遊戲，而且只接受 ID|
|`src/ui/screens/dialogue_screen.gd`|顯示文字、立繪與選項，不判斷流程|
## 場景
```json
{"id":"mu_rumor","artist":"mu","action":"talk","daily":true,
 "when":[{"type":"passed","node":"mu_again_close","at_least":2}, ...],
 "nodes":[ ... ]}
```
|欄位|說明|
|---|---|
|`id`|穩定且唯一|
|`artist`|對話的新人|
|`action`|玩家的行動：`meet`、`observe`、`talk`、`audition`、`invite`、`refuse`（暫時拒絕簽約）、`signed`，以及談判用的 `terms`、`concern`、`direction`、`reply`、`pause`、`end_talks`，見 [CONTRACT_SYSTEM](CONTRACT_SYSTEM.md)。`chained` 只能由其他場景接續|
|`when`|進入條件，全部成立才符合。省略代表一律符合|
|`daily`|為真時是一段新的相處。同一位新人每天最多推進一段，當天讀過另一段（包含它接續的場景）就要等明天|
|`place`|背景地點：`studio`、`riverside`、`theatre`。省略時為新人平常所在的地方|
|`next_scene`|正常結束後接續的場景，可省略|

會留下記憶的場景看到一半離開時，之後同一種行動一定先接著看完，不再檢查 `when`，因為剛才的選擇可能已經改變了條件。`reply` 例外：只屬於當時的提案，`when` 不再成立就不接續。

除此之外，同一位新人的同一種行動可以有多個場景，**依檔案順序使用第一個符合條件的**。因此條件較嚴格的放前面，沒有條件的放最後。`observe` 與 `talk` 可以一直重複，一定要有一個沒有條件、也不限每天一次的場景，也就是平常的閒聊。相遇、試演、邀請、暫時拒絕與簽約成功也必須各有一個場景，只要按鈕出現就一定成立。`chained` 場景一定會播放，不可設定 `when`。有每日一段的新內容時，地點畫面才顯示「上前交談」，否則顯示「隨口聊聊」。
## 節點
```json
{"id":"mu_talk_ask","speaker":"mu","expression":"neutral","text":"你想……聊什麼呢？",
 "choices":[{"id":"own_song","label":"最後那首歌，是你寫的嗎？","next":"mu_talk_own"},
            {"id":"crowd","label":"你讓整個河堤都跟著唱了。","next":"mu_talk_crowd"}]}
```
|欄位|說明|
|---|---|
|`id`|全檔唯一。已讀與選擇以此記錄，發布後不要改名|
|`speaker`|`narrator`、`player`、`guest` 或場景的新人。旁白不顯示名牌，玩家顯示「你」|
|`name`|客串角色 `guest` 的名字，例如「知遠的媽媽」。其他說話者不可使用|
|`offstage`|為真時新人不在玩家身邊，不顯示立繪|
|`expression`|`neutral`、`smile`、`surprised`、`troubled`、`determined`。缺圖時顯示正式原圖|
|`text`|台詞。可用 `{age}`、六項能力的 `{sing}`、`{act}`、`{dance}`、`{charm}`、`{speech}`、`{create}`（沒揭露時顯示「？」）、`{rival}`、`{other}`。談判中可用 `{offer}`（公司目前的分成）、`{theirs}`（對方目前的分成），回應提案時另有 `{asked}`（玩家的要求），都換成「四成五」等口語。日期用語見下方|
|`when`|不符合時略過這個節點，直接前往它的下一個節點|
|`effects`|第一次讀到時執行|
|`once`|為真時只顯示一次|
|`choices`|2 到 4 個選項，各有 `id`、`label`，以及 `next` 或 `exit`，可帶 `effects`。`when` 不符的選項不會出現，至少要有兩個沒有條件的選項|
|`next`|同一場景中**後面**的節點，或 `end`。省略時接到下一個節點|
|`exit`|結束並前往 `profile`、`contract`（開始或接續談判）、`table`（直接回到談判桌）或 `office`。與 `next` 擇一。有選項的節點寫在選項上|

每個場景至少要有一個沒有 `when` 與 `once` 的節點，確保一定有台詞。

`next` 只能往後，因此任何路線都一定會結束。
## 白名單
清單外的類型一律拒絕載入，資料無法執行任何程式碼。
|條件|欄位|成立時機|
|---|---|---|
|`mark`|`artist`、`mark`|新人已有這個標記|
|`chose`|`node`、`option`|最近一次在該節點選了這個選項|
|`read`|`node`|讀過該節點|
|`signed`|`artist`|已簽約|
|`rival`|`artist`|已加入競爭公司|
|`did`|`artist`、`approach`|曾對他用過這種做法|
|`order`|`artist`、`first`、`then`|兩種做法都發生過，而且 `first` 比較早|
|`setback`|`artist`|讓他失望過，還沒有修復|
|`repaired`|`artist`|讓他失望過，已經道歉修復|
|`relation`|`artist`、`axis`、`at_least`|關係數值達到門檻|
|`fact`|`artist`、`fact`|玩家已知道這項情報|
|`visits`|`artist`、`at_least`|來過幾個不同的日子|
|`passed`|`node`、`at_least`|讀過該節點至少幾天了。加上 `"is": false` 並搭配 `read`，代表今天剛讀過|
|`away`|`artist`、`at_least`|距離上一次拜訪至少幾天|
|`refused`|`artist`|評價不到 20，暫時不願意簽約|
|`can_start_over`|`artist`|暫時不願意簽約，而且今天還沒重新拿出誠意|
|`offer`|`artist`、`at_least`|對方目前同意的公司分成達到這個百分比|
|`asked`|`artist`、`at_least`|玩家最近一次要求的公司分成達到這個百分比|
|`loyalty`|`artist`、`at_least`|已簽約，而且忠誠度達到門檻|
|`last_move`|`artist`、`move`|談判的最後一步是這一種，代號見 `ContractTalks.KIND_IDS`|
|`talks`|`artist`、`state`|談判的狀態：`started`、`open`、`closed_today`、`again`（第二次以後開價）、`last_counter`、`final`（次數用完）、`strained`、`broken_before`、`plan_explained`、`cannot_cover_rent`、`same_again`（這一輪在今天已經這樣回應過）、`today`（今天談過）|
|`hurt_by`|`artist`、`approach`|最近一次讓他失望是因為這種做法，道歉後仍成立|

每個條件都可加上 `"is": false` 反轉。
|效果|欄位|結果|
|---|---|---|
|`mark`|`artist`、`mark`|加上標記，並補齊先決標記|
|`reveal`|`artist`、`ability`|揭露一項能力|
|`act`|`artist`、`approach`|對他使用一種做法，結果由人格資料決定，見 [RELATIONSHIP_SYSTEM](RELATIONSHIP_SYSTEM.md)。每個節點最多一次|
|`learn`|`artist`、`fact`|得知一項情報|
|`start_over`|`artist`|暫時拒絕時重新拿出誠意，每天一次。只能放在一般場景的選項|

### 會留下記憶的場景
場景中只要有任何 `act` 或 `learn`，整個場景就只發生一次。離開再重來或之後重看時，完整重演當時的路線：讀過的節點照播，選過的選項不再詢問，當時略過的節點記在 `story.skipped`，即使條件後來改變也仍然略過。還沒走到的部分照常進行。選項已從劇情移除時才會重新詢問。

因此這類場景有以下限制，不符合時無法載入：
* 每條路線的 `exit` 與得到的 `mark` 必須相同，否則選錯一次就再也走不到另一條。
* `chose` 條件只能指向同樣會留下記憶的場景。
* 有選項的節點不可設定 `once`。

可以反悔的問題，例如要不要簽約，寫成一般場景，並由會留下記憶的場景以 `next_scene` 接續。需要隨情況改變的台詞也請寫成另一個場景。`read` 代表「曾經讀過」，可重選的問題兩邊都可能成立。

效果都可以安全地重複執行，也無法改變金錢、能力與週次。需要新效果時，在 `Story`、`StoryValidator`、`GameSession._apply` 與測試一起加入。
## 日期用語
簽約前每天都是「準備期 第 N 天」，存檔記錄每個節點是第幾天讀的。提到共同的過去時不可寫死「昨天」，改用代換文字：
|寫法|意思|
|---|---|
|`{ago:節點}`|讀到那個節點至今。場景或節點必須以 `read` 或 `passed` 確認讀過|

|相隔天數|用語|
|---|---|
|0|剛才|
|1|昨天|
|2|前天|
|3～6|前幾天|
|7 以上|上次|

角色談自己昨天遇到的事不受此限，但不可涉及玩家。
### 特殊日期、休假、天氣與邀約
目前沒有實作，已預留的位置：
* 新的條件類型加在 `Story.ConditionType`、`StoryValidator.CONDITIONS` 與 `GameSession.meets`，例如「第幾天」或「今天的天氣」。場景、節點與選項會一起支援。
* 特定日子才發生的事是一個 `daily` 場景加上條件。邀請到別處是一段 `daily` 場景以 `next_scene` 接續另一個 `place` 的場景，江沐禾到工作室錄音與許知遠的最後一場就是這樣寫的。
* 換日只有 `GameSession.end_day()` 一個入口，天氣與休假在這裡決定。
## 印象
`impressions` 是新人筆記的「目前印象」，依順序使用第一個符合條件的。只能描述玩家感受得到的事，不可用 `relation` 與 `offer` 條件，否則等於洩漏隱藏數值，由驗證器檢查。

`stances` 是談判桌上對方目前的態度，格式相同，每位新人都要有一個沒有條件的說法。
## 紀錄
* 顯示過的節點記入 `story.read`，選擇記入 `story.choices`，隨遊戲存檔。
* 中途離開會保留已讀的部分。下次依條件決定從哪裡開始，沒讀到的效果不會提前生效。
## 閱讀
|功能|行為|
|---|---|
|點一下|逐字顯示中先顯示整句，再點才前進。選項在整句出現後才開放，避免誤選|
|快轉|只在目前這句以前讀過時出現。停在第一句沒讀過的台詞或需要選擇的地方，途中的節點照常記錄。停下後與選項剛出現的 0.35 秒內忽略點擊，連點不會跳過沒讀過的台詞，也不會誤選|
|紀錄|回顧最近 120 句與自己的選擇。不存檔，也不改變任何遊戲狀態|
|文字速度|慢、標準、快、立即，在設定中調整|
|換地點|同一段劇情換到另一個 `place` 時，只有背景淡化。下一句沒有任何轉場|

讀過的台詞記在裝置的 `user://read_log.json`，跨越每一局遊戲。以節點與文字內容一起判斷，台詞改寫後重新視為沒讀過。這個檔案遺失只會讓快轉暫時不出現。
## 寫作注意
* 兩人的段落順序、提問方式與衝突原因都要不同。角色會主動提問，也可以拒絕回答。
* 會讓對方失望的選項，當場就要演出不舒服。隔天的冷淡與道歉才說得通。
* 新的失望原因要在 `*_repair` 補上對應的道歉台詞，由測試檢查。
* 每段劇情都可能被隔很久才看到，也可能緊接著看。只引用 `when` 已確認的事。
* 試演可以在第一次交談後的任何時候進行，台詞不可假設隱藏故事已經看過。
* 玩家可能從未見過另一位就簽約，成為對手後要能自我介紹。
* 稱呼江沐禾用「妳」，許知遠與玩家用「你」。
## 修改劇情
1. 編輯 `data/story.json`，每個節點一行。
2. 執行 `python3 tools/build_story_script.py` 更新劇本與流程圖，再以 `godot --headless --script res://tools/story_routes.gd -- docs/STORY_ROUTES.md` 更新對話比較。新增場景時在 `docs/story_titles.json` 補上標題。
3. 執行 `tools/verify.sh`。測試會走過所有選項組合，找出永遠不會出現的節點，並檢查每句台詞在大字模式下放得下。
