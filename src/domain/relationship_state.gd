class_name RelationshipState
extends RefCounted
## 一位新人對玩家的關係，以及造成變化的每一件事。
##
## 目前數值由起點加上各事件的變化推導，不另外保存，因此不會與紀錄矛盾。


## 一件已發生的事。寫入後不再修改。
class Event extends RefCounted:
	## 發生的劇情節點。同一個節點只會記錄一次。
	var source: String
	var approach: String
	## 實際套用的變化，已限制在數值範圍內。調整人格資料不會改變已發生的事。
	var change: Dictionary[String, int] = {}
	## 是否讓對方失望。信任已經見底時無法再下降，因此不能只看實際變化。
	var is_setback: bool = false


## 認識之前的數值。
var start: Dictionary[String, int] = {}
## 依發生順序。
var events: Array[Event] = []


func value(axis: String) -> int:
	var result: int = start[axis]
	for event: Event in events:
		result += event.change.get(axis, 0)
	return result


func has_event(source: String) -> bool:
	return events.any(func(event: Event) -> bool: return event.source == source)


## 第一次使用這種做法是第幾件事，從 0 起算。沒有發生過時為 -1。
func first_index(approach: String) -> int:
	return events.find_custom(func(event: Event) -> bool: return event.approach == approach)


func did(approach: String) -> bool:
	return first_index(approach) >= 0


## 最近一次讓對方失望的做法，不論是否已經道歉。沒有時為空字串。
func last_setback() -> String:
	var index: int = events.rfind_custom(func(event: Event) -> bool: return event.is_setback)
	return events[index].approach if index >= 0 else ""


func count(approach: String) -> int:
	return events.reduce(func(total: int, event: Event) -> int: return total + int(event.approach == approach), 0)


func copy() -> RelationshipState:
	var other: RelationshipState = RelationshipState.new()
	other.start = start.duplicate()
	# 事件寫入後不再修改，因此共用內容、只複製索引。
	other.events = events.duplicate()
	return other
