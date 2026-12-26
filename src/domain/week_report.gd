class_name WeekReport
extends RefCounted
## 從結算紀錄彙總的一週結果。預覽與正式週報使用同一格式。

var week: int
var entries: Array[LedgerEntry] = []
var cash_start: int
var cash_end: int
var income: int
var action_cost: int
var rent: int
var ability_gains: Dictionary[String, int] = {}
## 被迫改成休息的格子。
var interrupted: Array[LedgerEntry] = []


## 該週沒有紀錄時回傳 null。
static func from_ledger(ledger: Array[LedgerEntry], report_week: int) -> WeekReport:
	var report: WeekReport = WeekReport.new()
	report.week = report_week
	for entry: LedgerEntry in ledger:
		if entry.week == report_week:
			report._add(entry)
	if report.entries.is_empty():
		return null
	var first: LedgerEntry = report.entries[0]
	report.cash_start = first.cash_after - first.income + first.expense
	report.cash_end = report.entries[-1].cash_after
	return report


func _add(entry: LedgerEntry) -> void:
	entries.append(entry)
	income += entry.income
	match entry.reason:
		LedgerEntry.Reason.RENT:
			rent += entry.expense
		LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH:
			interrupted.append(entry)
		LedgerEntry.Reason.PLANNED:
			action_cost += entry.expense
	if entry.stat:
		ability_gains[entry.stat] = ability_gains.get(entry.stat, 0) + entry.ability_after - entry.ability_before
