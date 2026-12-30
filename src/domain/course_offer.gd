class_name CourseOffer
extends RefCounted
## 某一格行程可以選的一門課程，以及選了之後會發生什麼。供行程畫面顯示。
## 只包含玩家可以知道的結果，不包含天賦的名稱與倍率，也不包含潛力上限。

## 課程資料的副本，修改它不影響正式課程。
var course: Courses.Course
## PLANNED 代表可以上課，其餘為會改成免費休息的原因。
var reason: LedgerEntry.Reason
## 上課前的能力。
var value: int
## 能力增加的整數點數。
var gain: int
## 有成長但還不足 1 點，會累積到之後。
var is_partial: bool
## 這堂課有一部分的學習效率低於 100%，因為能力已經高到，或在途中達到較慢的階段。
var is_slowed: bool
## 上課前的疲勞已經讓成長減少。
var is_tired: bool
## 這項能力這週在這一格之前已經上了幾堂，以及每週最多幾堂。
var taken: int
var weekly_limit: int


func can_join() -> bool:
	return reason == LedgerEntry.Reason.PLANNED


## 已經沒有成長空間。
func is_capped() -> bool:
	return reason == LedgerEntry.Reason.CAPPED


## 不能上課的原因。可以上課時為空字串。
func explain() -> String:
	return LedgerWords.interruption(reason, course.cost, course, value, weekly_limit)


## 能力還沒達到門檻。已經沒有成長空間時不算，否則會告訴玩家一個永遠達不到的門檻。
func is_locked() -> bool:
	return missing() > 0 and not is_capped()


## 能力離這門課的門檻還差多少。已經達到時為 0。與 reason 無關，因此這週已經上滿時也看得出來。
func missing() -> int:
	return maxi(course.requires - value, 0)
