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
## 這週開始、最高與結束時的疲勞。結束時的疲勞原樣帶到下一週。
var fatigue_start: int
var fatigue_peak: int
var fatigue_end: int
## 因為疲勞而成長減少的課。
var slowed: Array[LedgerEntry] = []
## 被迫改成休息的格子，原因在每一筆的 reason。
var interrupted: Array[LedgerEntry] = []


## 該週沒有紀錄時回傳 null。tired_fatigue 只用來判斷沒有記錄疲勞倍率的舊帳本。
static func from_ledger(ledger: Dictionary[int, Array], report_week: int, tired_fatigue: int) -> WeekReport:
	if not ledger.has(report_week):
		return null
	var report: WeekReport = WeekReport.new()
	report.week = report_week
	for entry: LedgerEntry in ledger[report_week]:
		report._add(entry.copy(), tired_fatigue)
	var first: LedgerEntry = report.entries[0]
	report.cash_start = first.cash_after - first.income + first.expense
	report.cash_end = report.entries[-1].cash_after
	report.fatigue_start = first.fatigue_before
	report.fatigue_peak = maxi(report.fatigue_peak, first.fatigue_before)
	return report


func _add(entry: LedgerEntry, tired_fatigue: int) -> void:
	entries.append(entry)
	income += entry.income
	# 租金不屬於任何一格，它的疲勞固定是 0，不可當成週末的疲勞。
	if entry.slot != LedgerEntry.NO_SLOT:
		fatigue_peak = maxi(fatigue_peak, entry.fatigue_after)
		fatigue_end = entry.fatigue_after
	# 以當時記錄的倍率為準。舊公式的帳本只記錄了疲勞。
	if entry.stat and (entry.fatigue_before >= tired_fatigue if entry.formula == LedgerEntry.Formula.LEGACY else entry.condition < 100):
		slowed.append(entry)
	match entry.reason:
		LedgerEntry.Reason.RENT:
			rent += entry.expense
		LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.WEEKLY_LIMIT:
			interrupted.append(entry)
		LedgerEntry.Reason.PLANNED:
			action_cost += entry.expense
	if entry.stat:
		ability_gains[entry.stat] = ability_gains.get(entry.stat, 0) + entry.ability_after - entry.ability_before
