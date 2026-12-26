class_name LedgerEntry
extends RefCounted
## 一筆結算紀錄。建立後不再修改，週報只從這些紀錄彙總。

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
var fatigue_before: int
var fatigue_after: int
