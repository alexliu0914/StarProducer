# 素人探索與簽約
畫面流程見 [SCREEN_FLOW](SCREEN_FLOW.md)，對話格式見 [DIALOGUE_SYSTEM](DIALOGUE_SYSTEM.md)，存檔欄位見 [SAVE_FORMAT](SAVE_FORMAT.md)。
## 流程
```mermaid
flowchart LR
    Unmet[尚未遇見] -->|造訪地點| Met[已遇見]
    Met -->|觀察| Observed[已觀察]
    Met -->|交談| Talked[已交談]
    Observed -.順序不限.- Talked
    Talked -->|安排試演| Auditioned[試演完成，可簽約]
    Auditioned -->|簽約| Signed[已簽約]
    Auditioned -->|簽下另一位| Rival[加入競爭公司]
    Unmet -->|簽下另一位| Rival
```
簽約前都是免費教學：不扣錢、不過週，可以自由往返、重複拜訪、婉拒後再回來。
## 狀態
每位新人的紀錄是 `GameState.candidates` 裡的 `CandidateState`，只保存四個標記與已揭露的能力。其餘狀態由規則推導，因此不會互相矛盾。
|狀態|判斷方式|
|---|---|
|尚未遇見|沒有 `met` 標記|
|已遇見、已觀察、已交談、已完成試演|`met`、`observed`、`talked`、`auditioned` 標記|
|可簽約|`GameSession.can_sign(id)`：探索階段，且已完成試演|
|已簽約|`GameSession.is_signed(id)`：`state.artist` 是這位新人|
|已加入競爭公司|`GameSession.is_rival(id)`：`state.rival_id` 是這位新人|

觀察與交談需要先遇見，試演需要先交談。觀察可以跳過，但會少一條線索。
## 資訊揭露
|時機|可看到|
|---|---|
|遇見|立繪、姓名、外表特徵|
|觀察|能力線索，不含數值|
|交談|年齡、職業、個性、夢想|
|試演|主能力數值、潛力線索。江沐禾為歌藝，許知遠為演技|
|簽約|全部已實作的能力|

* 能力值只能由 `GameSession.known_ability(id, ability)` 取得。沒揭露時回傳 `UNKNOWN`，畫面顯示「？」。
* 數值一律來自 `Catalog`，文字中以 `{sing}`、`{act}` 代換，不寫死。
* 潛力只給文字線索。上限數值不出現在任何畫面或劇情資料，由測試檢查。
## 試演
試演是一段劇情，結束時加上 `auditioned` 標記並揭露主能力。可以重看，但效果只在第一次讀到時執行，因此不會重複得到任何東西。劇情效果也沒有能力改變金錢、能力或週次。
## 簽約
`GameSession.sign_artist(id)` 是唯一入口，依序檢查：
1. 必須在探索階段，否則回傳 `WRONG_PHASE`。這也擋下重複簽約與連續點擊。
2. 新人必須存在，否則回傳 `UNKNOWN_ARTIST`。
3. 必須完成試演，否則回傳 `NOT_AUDITIONED`。

成功後加入玩家旗下，另一位寫入 `rival_id`，並發出一次 `progressed`，由 `GameService` 自動存檔。接著播放專屬劇情並回到工作室。

合約上的分帳與租金讀取 `Catalog`。
### 自動存檔失敗
簽約仍然有效。`AppShell` 收到失敗結果後，在下一個穩定的畫面說明原因，玩家可以重試或先繼續，之後仍能手動存檔。
## 簽約之後
|人物|原本的地點|對話|
|---|---|---|
|已簽約|不再出現，改為說明他在工作室|工作室的人物資料可以聊一聊|
|競爭公司|仍會出現，不能再觀察、試演或簽約|符合新身分的台詞，依是否看過試演而不同|
## 新增一位新人
目前規則固定為兩位，簽下一位後另一位加入對手。增加人數前，需先決定其他人的去向，並調整 `GameSession.other_artist` 與存檔的 `rival_id`。
