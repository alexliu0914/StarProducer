class_name LedgerEntry
extends RefCounted
## 一筆結算紀錄。正式帳本的紀錄寫入後不再修改，對外只提供 copy。

enum Reason {
	PLANNED,
	EXHAUSTED, ## 疲勞過高，改為休息
	NO_CASH, ## 錢不足，改為休息
	RENT,
}

const RENT_SOURCE: String = "rent"
## 不屬於任何格子的紀錄，例如租金。
const NO_SLOT: int = -1

var week: int
var slot: int = NO_SLOT
var reason: Reason
## 原本排定的動作。租金為空字串。
var planned_id: String
## 實際執行的動作，或 RENT_SOURCE。
var action_id: String
## 公司實得，已扣除藝人分帳。
var income: int
var artist_income: int
var expense: int
var cash_after: int
## 沒有訓練時為空字串。
var stat: String
var ability_before: int
var ability_after: int
## 成長倍率的百分比與結算後的零頭。沒有訓練時都是 0。倍率包含還沒揭露的天賦，因此不可直接顯示給玩家。
var effect: int
var rest: int
var fatigue_before: int
var fatigue_after: int


func copy() -> LedgerEntry:
	var other: LedgerEntry = LedgerEntry.new()
	other.week = week
	other.slot = slot
	other.reason = reason
	other.planned_id = planned_id
	other.action_id = action_id
	other.income = income
	other.artist_income = artist_income
	other.expense = expense
	other.cash_after = cash_after
	other.stat = stat
	other.ability_before = ability_before
	other.ability_after = ability_after
	other.effect = effect
	other.rest = rest
	other.fatigue_before = fatigue_before
	other.fatigue_after = fatigue_after
	return other
