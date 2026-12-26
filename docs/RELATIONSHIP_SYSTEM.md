# 人格與關係系統
資料在 `data/people.json`，啟動時由 `PeopleValidator` 檢查，任何錯誤都不載入。
## 模組
|檔案|責任|
|---|---|
|`src/domain/people.gd`|型別化的人格、做法、權重與分成門檻|
|`src/domain/relationship_state.gd`|一位新人的關係起點，以及依序發生的事件|
|`src/domain/relationship_rules.gd`|套用做法、計算評價與公司分成上限。純函式，只用整數|
|`src/services/people_validator.gd`|檢查資料|
|`src/domain/game_session.gd`|唯一入口：`choose`、`read_step`、`visit`、`contract_score`、`share_ceiling`|

`contract_score` 與 `share_ceiling` 不可顯示給玩家，也不可作為提示。
## 六項數值
|代號|意義|江沐禾起點|許知遠起點|
|---|---|---|---|
|`trust`|信任|25|30|
|`preference`|喜好契合|30|30|
|`respect`|尊重|35|30|
|`familiarity`|熟悉|0|0|
|`affinity`|好感|30|35|
|`wariness`|戒心，越低越好|60|45|

範圍都是 0 到 100。目前數值由起點加上每件事的變化推導，不另外保存。
## 做法與反應
劇情選項不直接寫加減分，只標示玩家用了哪種**做法**，例如 `listen` 或 `promise_fame`。每位新人對每種做法各有反應，因此同一句話對不同人有不同結果，新增角色也不必修改程式。
```json
"ask_income": [
  {"after": ["honest_small", "listen"], "change": {"trust": 3, "wariness": -2}},
  {"change": {"trust": -6, "wariness": 10}}]
```
使用第一個符合的反應，最後一項必須沒有條件。
|條件|成立時機|
|---|---|
|`after`|列出的做法全部發生過|
|`unless`|列出的做法都沒有發生過|
|`setback`|還有沒修復的失望|

單次變化不超過 30。
### 防止刷分
* 每個劇情節點只計算一次，重讀、重訪或讀檔都不會再得到效果。
* 影響關係的選擇以第一次為準，重看劇情不能改寫說過的話。
* 同一種做法的正面效果依次為 100%、60%、30%、0%，負面效果不打折。
* 拜訪次數本身不影響任何數值。
### 失望與修復
信任下降就是一次失望。之後使用帶有 `repair` 分類的做法（道歉）才算修復，下一句好話不會自動抵銷。沒有失望時道歉幾乎沒有效果。先傷害再道歉，總和一定比好好相處差。
## 合約評價
```
總分 = 信任×30 + 契合×25 + 尊重×15 + 熟悉×10 + 好感×10 + (100 − 戒心)×10
評價 = 總分 ÷ 100，無條件捨去
```
|評價|公司分成上限|
|---|---|
|95～100|60%|
|85～94|55%|
|75～84|50%|
|65～74|45%|
|50～64|40%|
|40～49|35%|
|30～39|30%|
|20～29|25%|
|0～19|暫時拒絕|

這是新人願意接受的**上限**，實際分成由談判決定（P1.3E-3）。目前簽約仍使用 40%。
## 開發工具
```bash
# 依序使用幾種做法，查看數值、評價與上限
godot --headless --script res://tools/simulate_relationship.gd -- mu quiet_watch ask_work
# 走訪草稿劇情的所有選擇
godot --headless --script res://tools/walk_story.gd -- res://docs/drafts/p1-3e-meetings.json
# 八種分成的經濟模擬
godot --headless --script res://tools/simulate_contracts.gd
```
診斷只能從這些工具取得，遊戲內沒有任何開關。
## 記錄的假設
|假設|原因|
|---|---|
|規格沒有指定起點與變化量，由本專案訂定|兩人的起點都在 25% 到 30%，方向依規格與先前提供的喜好表|
|每人使用相同的權重|規格第八節只有一組公式|
|第 2 版存檔的熟悉度依進度補上 5 到 30|保留探索成果，又不替玩家決定說過什麼|
