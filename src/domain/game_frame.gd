class_name GameFrame
extends RefCounted
## 一局遊戲的前提：有多少錢、玩多久、怎樣算輸。開新遊戲時由當時的資料決定，之後不再改變，並隨存檔保存。
## 遊戲資料日後調整這三項時，只影響新的遊戲，進行中的這一局不變。
##
## 建立後無法修改：三個值只能讀取，指定新的值沒有效果。因此可以直接交給畫面與查詢使用。
## 合法範圍是固定的常數，不引用遊戲資料：資料的上限日後可以調整，已經存檔的遊戲不應該因此讀不出來。

const MAX_STARTING_CASH: int = 1_000_000_000_000
## 一百年。遠多於完整版的 520 週，只用來擋住明顯不合理的值。
const MAX_WEEKS: int = 5200

var _starting_cash: int
var _final_week: int
var _debt_grace_weeks: int

## 開局現金。探索階段的現金等於它，帳本由它開始推算。
var starting_cash: int:
	get:
		return _starting_cash
## 最後一週。這一週的週報看完後遊戲結束。
var final_week: int:
	get:
		return _final_week
## 連續以負現金結束超過這個週數就破產。
var debt_grace_weeks: int:
	get:
		return _debt_grace_weeks


func _init(cash: int, last_week: int, grace_weeks: int) -> void:
	_starting_cash = cash
	_final_week = last_week
	_debt_grace_weeks = grace_weeks


## 開新遊戲時，取當時資料的值。
static func of(catalog: Catalog) -> GameFrame:
	return GameFrame.new(catalog.starting_cash, catalog.final_week, catalog.debt_grace_weeks)


func is_valid() -> bool:
	return _starting_cash >= 0 and _starting_cash <= MAX_STARTING_CASH \
		and _final_week >= 1 and _final_week <= MAX_WEEKS \
		and _debt_grace_weeks >= 0 and _debt_grace_weeks <= MAX_WEEKS


func equals(other: GameFrame) -> bool:
	return other != null and [_starting_cash, _final_week, _debt_grace_weeks] == [other.starting_cash, other.final_week, other.debt_grace_weeks]
