class_name WeekOutlook
extends RefCounted
## 一週結算之後公司的處境。排程時為試算，週報與結束時為實際結果，兩者格式相同。

## 公司這一週結束之後的處境，每一種都要另外告訴玩家，不可被成長的標題蓋過。
enum Standing {
	SAFE, ## 沒有負債
	IN_DEBT, ## 負債，下一週仍然負債也還撐得住
	LAST_CHANCE, ## 負債，下一週再負債就會破產
	BANKRUPT, ## 破產。優先於其他結束的情況
	ENDED, ## 最後一週，正常結束
	ENDED_IN_DEBT, ## 最後一週以負債結束，沒有破產
}

var report: WeekReport
## 連續以負現金結束的週數，包含這一週。
var debt_weeks: int
var is_bankrupt: bool
## 這是最後一週，或已經破產。關閉週報後遊戲就結束。
var is_final: bool
## 下一週若以負現金結束就會破產，不論這一週有沒有負債。沒有下一週時為 false。
var is_next_debt_fatal: bool


## 這週以負現金結束。
func is_in_debt() -> bool:
	return debt_weeks > 0


func standing() -> Standing:
	if is_bankrupt:
		return Standing.BANKRUPT
	if is_final:
		return Standing.ENDED_IN_DEBT if is_in_debt() else Standing.ENDED
	if is_in_debt():
		return Standing.LAST_CHANCE if is_next_debt_fatal else Standing.IN_DEBT
	return Standing.SAFE
