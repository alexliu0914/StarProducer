class_name WeekSummary
extends RefCounted
## 一週的重點，供預覽、週報與結束提示使用。只由 WeekReport 推得，因此預覽與結算後的結果必定相同。
## 這裡只有判定與數字，正式的文字由畫面決定。判定表見 docs/P1.4D-DESIGN.md。

## 週報標題的情境，依優先順序。負債、破產與遊戲結束不在這裡，見 WeekOutlook.standing，畫面要另外顯示。
enum Headline {
	PROMOTED, ## 至少一項能力升上更高的等級
	IMPROVED, ## 有能力成長，但沒有升級
	ACCUMULATED, ## 有上課，但每一項的成長都不足 1 點
	ALL_STOPPED, ## 有排課，全部改成休息
	WORKED, ## 沒有排課，而且有打工收入
	RESTED, ## 沒有排課也沒有打工收入
}
## 為什麼沒有任何能力成長。
enum NoGrowth {
	NONE, ## 有成長
	NO_LESSONS, ## 沒有排課
	ALL_STOPPED, ## 排了課，全部改成休息
	TOO_SMALL, ## 有上課，不足 1 點的部分會累積
}


## 因為同一個原因改成休息的格子。
class Stop extends RefCounted:
	var reason: LedgerEntry.Reason
	## 依先後。每一格的完整說明見 GameSession.explain_interruption。
	var slots: Array[int] = []
	## 其中有幾堂課，其餘是打工等活動。
	var lessons: int
	## 停掉的課屬於哪些能力，依 Abilities.IDS 的順序。
	var abilities: Array[String] = []


var headline: Headline
## 標題要說的能力，最重要的在最前面。PROMOTED 時是全部升級的能力，IMPROVED 時是並列第一的能力，其他情況為空。
var highlights: Array[AbilityGrowth] = []
var no_growth: NoGrowth
## 停掉的格子依原因分組，格數多的在前，相同時先發生的在前。
var stops: Array[Stop] = []
## 排了幾堂課、實際上了幾堂、有收入的打工幾格。
var planned_lessons: int
var held_lessons: int
## 上過課的能力有幾項。
var held_abilities: int
var shifts: int
## 整週沒有安排任何活動。
var is_blank: bool


## growth 為 GameSession.growth_of 的結果，依 Abilities.IDS 的順序。
static func of(catalog: Catalog, report: WeekReport, growth: Array[AbilityGrowth]) -> WeekSummary:
	var summary: WeekSummary = WeekSummary.new()
	summary._count(catalog, report)
	summary.held_abilities = growth.size()
	summary._choose_highlights(catalog.abilities, growth)
	summary.no_growth = summary._why_no_growth()
	summary.headline = summary._choose_headline()
	return summary


func _count(catalog: Catalog, report: WeekReport) -> void:
	is_blank = true
	for entry: LedgerEntry in report.entries:
		if entry.slot == LedgerEntry.NO_SLOT:
			continue
		is_blank = is_blank and entry.planned_id == Catalog.REST
		var ability: String = catalog.ability_of(entry.planned_id)
		planned_lessons += int(ability != "")
		held_lessons += int(entry.stat != "")
		shifts += int(entry.income > 0)
	for entry: LedgerEntry in report.interrupted:
		_add_stop(entry, catalog.ability_of(entry.planned_id))
	for stop: Stop in stops:
		stop.abilities.assign(Abilities.IDS.filter(func(id: String) -> bool: return id in stop.abilities))
	stops.sort_custom(func(a: Stop, b: Stop) -> bool:
		return a.slots.size() > b.slots.size() if a.slots.size() != b.slots.size() else a.slots[0] < b.slots[0])


func _add_stop(entry: LedgerEntry, ability: String) -> void:
	var matching: Array[Stop] = stops.filter(func(stop: Stop) -> bool: return stop.reason == entry.reason)
	var stop: Stop = matching[0] if matching else Stop.new()
	if matching.is_empty():
		stop.reason = entry.reason
		stops.append(stop)
	stop.slots.append(entry.slot)
	if ability:
		stop.lessons += 1
		stop.abilities.append(ability)


## 有升級時只說升級的，否則說成長最多的。
func _choose_highlights(rules: Abilities, growth: Array[AbilityGrowth]) -> void:
	highlights = growth.filter(func(each: AbilityGrowth) -> bool: return each.is_promoted())
	if highlights:
		highlights.sort_custom(func(a: AbilityGrowth, b: AbilityGrowth) -> bool: return _comes_first(rules, a, b))
		return
	var most: int = 0
	for each: AbilityGrowth in growth:
		most = maxi(most, each.gain())
	if most > 0:
		highlights = growth.filter(func(each: AbilityGrowth) -> bool: return each.gain() == most)


## 升上的等級較高的在前，其次是成長較多的，最後依能力的固定順序。
static func _comes_first(rules: Abilities, a: AbilityGrowth, b: AbilityGrowth) -> bool:
	if a.grade_after != b.grade_after:
		return _rank(rules, a) > _rank(rules, b)
	if a.gain() != b.gain():
		return a.gain() > b.gain()
	return Abilities.IDS.find(a.ability) < Abilities.IDS.find(b.ability)


static func _rank(rules: Abilities, growth: AbilityGrowth) -> int:
	return rules.grades.find_custom(func(grade: Abilities.Grade) -> bool: return grade.id == growth.grade_after)


func _why_no_growth() -> NoGrowth:
	if highlights:
		return NoGrowth.NONE
	if planned_lessons == 0:
		return NoGrowth.NO_LESSONS
	return NoGrowth.TOO_SMALL if held_lessons > 0 else NoGrowth.ALL_STOPPED


func _choose_headline() -> Headline:
	match no_growth:
		NoGrowth.NONE:
			return Headline.PROMOTED if highlights[0].is_promoted() else Headline.IMPROVED
		NoGrowth.TOO_SMALL:
			return Headline.ACCUMULATED
		NoGrowth.ALL_STOPPED:
			return Headline.ALL_STOPPED
	return Headline.WORKED if shifts > 0 else Headline.RESTED
