class_name WeekReport
extends RefCounted
## 從結算紀錄彙總的一週結果。預覽與正式週報使用同一格式。
## 內容全是副本，修改週報不會影響帳本或其他週報。

var week: int
var entries: Array[LedgerEntry] = []
var cash_start: int
var cash_end: int
var income: int
var action_cost: int
var rent: int
var ability_gains: Dictionary[String, int] = {}
## 被迫改成休息的格子，原因在每一筆的 reason。
var interrupted: Array[LedgerEntry] = []


## 該週沒有紀錄時回傳 null。
static func from_ledger(ledger: Dictionary[int, Array], report_week: int) -> WeekReport:
	if not ledger.has(report_week):
		return null
	var report: WeekReport = WeekReport.new()
	report.week = report_week
	for entry: LedgerEntry in ledger[report_week]:
		report._add(entry.copy())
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
		LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.WEEKLY_LIMIT:
			interrupted.append(entry)
		LedgerEntry.Reason.PLANNED:
			action_cost += entry.expense
	if entry.stat:
		ability_gains[entry.stat] = ability_gains.get(entry.stat, 0) + entry.ability_after - entry.ability_before
