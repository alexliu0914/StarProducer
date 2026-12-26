class_name WeekPlan
extends RefCounted
## 某一週的排程。格子 0～20 依日、早午晚排列，未列出的格子為休息。

const DAYS: int = 7
const PERIODS: int = 3
const SLOT_COUNT: int = DAYS * PERIODS

## 帶著週次，舊週的計畫才能被辨識並拒絕。
var week: int
var slots: Dictionary[int, String] = {}


func _init(plan_week: int) -> void:
	week = plan_week


static func has_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT


func action_at(slot: int) -> String:
	return slots.get(slot, Catalog.REST)


func copy() -> WeekPlan:
	var other: WeekPlan = WeekPlan.new(week)
	other.slots = slots.duplicate()
	return other
