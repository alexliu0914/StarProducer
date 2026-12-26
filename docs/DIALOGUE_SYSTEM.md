# 對話系統
劇情在 `data/story.json`。地點與人物介紹在 `data/world.json`。
## 模組
|檔案|責任|
|---|---|
|`src/services/story_validator.gd`|啟動時檢查劇情資料，任何錯誤都不載入|
|`src/domain/story.gd`|型別化的場景、節點、條件與效果|
|`src/domain/story_player.gd`|決定下一個節點，記錄已讀與選擇|
|`src/domain/game_session.gd`|判斷條件、執行效果。劇情只能透過這裡改變遊戲|
|`src/ui/screens/dialogue_screen.gd`|顯示文字、立繪與選項，不判斷流程|
## 場景
```json
{"id":"mu_dream","artist":"mu","action":"talk",
 "when":[{"type":"mark","artist":"mu","mark":"talked","is":false}],
 "next_scene":"","nodes":[ ... ]}
```
|欄位|說明|
|---|---|
|`id`|穩定且唯一|
|`artist`|對話的新人|
|`action`|玩家的行動：`meet`、`observe`、`talk`、`audition`、`invite`、`signed`。`chained` 只能由其他場景接續|
|`when`|進入條件，全部成立才符合。省略代表一律符合|
|`next_scene`|正常結束後接續的場景，可省略|

同一位新人的同一種行動可以有多個場景，**依檔案順序使用第一個符合條件的**。因此條件較嚴格的放前面，沒有條件的放最後。`observe` 與 `talk` 可以一直重複，一定要有一個沒有條件的場景。
## 節點
```json
{"id":"mu_talk_ask","speaker":"mu","expression":"neutral","text":"你想……聊什麼呢？",
 "choices":[{"id":"own_song","label":"最後那首歌，是你寫的嗎？","next":"mu_talk_own"},
            {"id":"crowd","label":"你讓整個河堤都跟著唱了。","next":"mu_talk_crowd"}]}
```
|欄位|說明|
|---|---|
|`id`|全檔唯一。已讀與選擇以此記錄，發布後不要改名|
|`speaker`|`narrator`、`player` 或場景的新人。旁白不顯示名牌，玩家顯示「你」|
|`expression`|`neutral`、`smile`、`surprised`、`troubled`、`determined`。缺圖時顯示正式原圖|
|`text`|台詞。可用 `{age}`、`{sing}`、`{act}`、`{rival}`、`{other}`|
|`when`|不符合時略過這個節點，直接前往它的下一個節點|
|`effects`|第一次讀到時執行|
|`once`|為真時只顯示一次|
|`choices`|2 到 4 個選項，各有 `id`、`label`，以及 `next` 或 `exit`，可帶 `effects`|
|`next`|同一場景中**後面**的節點，或 `end`。省略時接到下一個節點|
|`exit`|結束並前往 `profile`、`contract` 或 `office`。與 `next` 擇一。有選項的節點寫在選項上|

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
|`revisits`|`artist`、`at_least`|認識之後，再次由地圖前往他所在地點的次數|

每個條件都可加上 `"is": false` 反轉。
|效果|欄位|結果|
|---|---|---|
|`mark`|`artist`、`mark`|加上標記，並補齊先決標記|
|`reveal`|`artist`、`ability`|揭露一項能力|
|`act`|`artist`、`approach`|對他使用一種做法，結果由人格資料決定，見 [RELATIONSHIP_SYSTEM](RELATIONSHIP_SYSTEM.md)。每個節點最多一次|
|`learn`|`artist`、`fact`|得知一項情報|

### 會留下記憶的場景
場景中只要有任何 `act` 或 `learn`，整個場景就只發生一次。離開再重來或之後重看時，完整重演當時的路線：讀過的節點照播，選過的選項不再詢問，當時略過的節點記在 `story.skipped`，即使條件後來改變也仍然略過。還沒走到的部分照常進行。選項已從劇情移除時才會重新詢問。

因此這類場景有以下限制，不符合時無法載入：
* 每條路線的 `exit` 與得到的 `mark` 必須相同，否則選錯一次就再也走不到另一條。
* `chose` 條件只能指向同樣會留下記憶的場景。
* 有選項的節點不可設定 `once`。

可以反悔的問題，例如要不要簽約，寫成一般場景，並由會留下記憶的場景以 `next_scene` 接續。需要隨情況改變的台詞也請寫成另一個場景。`read` 代表「曾經讀過」，可重選的問題兩邊都可能成立。

效果都可以安全地重複執行，也無法改變金錢、能力與週次。需要新效果時，在 `Story`、`StoryValidator`、`GameSession._apply` 與測試一起加入。
## 紀錄
* 顯示過的節點記入 `story.read`，選擇記入 `story.choices`，隨遊戲存檔。
* 中途離開會保留已讀的部分。下次依條件決定從哪裡開始，沒讀到的效果不會提前生效。
* 「略過」快轉到下一個選項或結尾，途中每個節點照常記錄，不會遺失狀態，也不會替玩家選擇。
## 目前的內容
兩位新人各 13 個場景，涵蓋初次相遇、觀察、初次交談、認識夢想、試演、試演後評價、再次拜訪、簽約邀請、暫時婉拒、正式簽約，以及簽約後、成為對手、初次見面就是對手的對話。
|選擇|影響|
|---|---|
|初次交談的提問|再次拜訪的台詞|
|對夢想的看法|簽約成功與簽約後的台詞|
|試演的題目|試演的演出與評價|
|考慮後再決定|再次拜訪的台詞。再次邀請的開場依是否談過簽約而不同|
## 寫作注意
* 觀察與交談沒有先後，台詞不可提到玩家可能還沒看過的事。相遇場景一定最先發生，可以放心引用。
* 探索都在同一個晚上，週次不會前進，不使用「那天」「前幾天」。
* 玩家可能從未見過另一位就簽約，成為對手後要能自我介紹。
## 草稿
`docs/drafts/` 的劇情還在審稿，不會載入遊戲，但由測試以正式規則檢查。`tools/build_story_script.py` 把 JSON 轉成方便閱讀的劇本。
## 修改劇情
1. 編輯 `data/story.json`，每個節點一行。
2. 執行 `tools/verify.sh`。測試會走過所有選項組合，找出永遠不會出現的節點，並檢查每句台詞在大字模式下放得下。
