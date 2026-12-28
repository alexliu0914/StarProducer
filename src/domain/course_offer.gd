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
	match reason:
		LedgerEntry.Reason.LOCKED:
			return "%s需要 %d，目前 %d" % [Abilities.NAMES[course.ability], course.requires, value]
		LedgerEntry.Reason.CAPPED:
			return "%s已經沒有成長空間" % Abilities.NAMES[course.ability]
		LedgerEntry.Reason.WEEKLY_LIMIT:
			return "%s這週已經上滿 %d 堂" % [Abilities.NAMES[course.ability], weekly_limit]
		LedgerEntry.Reason.NO_CASH:
			return "公司資金不足 %d 元" % course.cost
		LedgerEntry.Reason.EXHAUSTED:
			return "太累了，需要先休息"
	return ""
