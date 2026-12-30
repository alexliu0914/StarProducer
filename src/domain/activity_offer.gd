class_name ActivityOffer
extends RefCounted
## 某一格可以選的一項非課程活動，例如打工與休息，以及選了之後會發生什麼。課程見 CourseOffer。

var id: String
var name: String
## 能不能排進這一格。OK 以外不能排，例如這週的打工已經排滿。
var outcome: GameSession.Outcome
## 排得進去，但執行時會不會改成免費休息。PLANNED 代表照排定的執行。
var reason: LedgerEntry.Reason
## 公司實得，已扣除藝人分帳。
var income: int
var cost: int
var fatigue_before: int
var fatigue_after: int
## 這週其他格已經排了幾格，以及每週最多幾格。上限為 0 代表不限次數。
var used: int
var weekly_limit: int


func can_plan() -> bool:
	return outcome == GameSession.Outcome.OK


## 排不進去，或排了也會改成休息的原因。都沒有時為空字串。
func explain() -> String:
	if outcome == GameSession.Outcome.WEEKLY_LIMIT:
		return "%s一週最多 %d 格" % [name, weekly_limit]
	return LedgerWords.interruption(reason, cost)
