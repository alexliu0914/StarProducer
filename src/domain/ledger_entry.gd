class_name LedgerEntry
extends RefCounted
## 一筆結算紀錄。正式帳本的紀錄寫入後不再修改，對外只提供 copy。

enum Reason {
	PLANNED,
	EXHAUSTED, ## 疲勞過高，改為休息
	NO_CASH, ## 錢不足，改為休息
	RENT,
	LOCKED, ## 能力還沒達到課程門檻，改為休息
	CAPPED, ## 能力已經沒有成長空間，改為休息
	WEEKLY_LIMIT, ## 這項能力這週已經上滿，改為休息
}
## 成長公式的版本。讀檔時依當時的版本核對，不以新公式重算舊紀錄。
enum Formula {
	NONE, ## 不是課程
	LEGACY, ## 存檔第 7 版以前，只記得結果
	STAGED, ## 存檔第 8 版，整堂課只使用上課前的能力階段
	SEGMENTED, ## 跨過能力階段時分段計算，記錄經過的每一段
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
var formula: Formula
## 課程的基礎成長，以及上課前的能力階段、天賦與疲勞的百分比。不是課程時都是 0，舊公式只有 effect。
var gain: int
var stage: int
## 天賦倍率包含還沒揭露的天賦，因此不可直接顯示給玩家。
var effect: int
var condition: int
## 途中跨進的能力階段，每一筆為 (起點, 效率百分比)。保存當時的數字，因此日後調整課程資料不影響核對。
var crossed: Array[Vector2i] = []
## 結算後的零頭，以百萬分之一點為單位。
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
	other.formula = formula
	other.gain = gain
	other.stage = stage
	other.effect = effect
	other.condition = condition
	other.crossed = crossed.duplicate()
	other.rest = rest
	other.fatigue_before = fatigue_before
	other.fatigue_after = fatigue_after
	return other
