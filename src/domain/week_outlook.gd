class_name WeekOutlook
extends RefCounted
## 一週結算之後公司的處境。排程時為試算，週報與結束時為實際結果，兩者格式相同。

var report: WeekReport
## 連續以負現金結束的週數，包含這一週。
var debt_weeks: int
var is_bankrupt: bool
## 這是最後一週，或已經破產。關閉週報後遊戲就結束。
var is_final: bool


## 這週以負現金結束。
func is_in_debt() -> bool:
	return debt_weeks > 0
