extends "res://tools/prototypes/p1_4/base.gd"
## 週報版面原型的共用內容。**只供比較設計，不在遊戲中使用**。
## 判定與數字全部來自 GameSession 的正式查詢，文字是示意，正式文字另外核准。

const Weeks = preload("weeks.gd")
const STANDINGS: Dictionary[WeekOutlook.Standing, String] = {
	WeekOutlook.Standing.IN_DEBT: "公司這週欠了 %s 元",
	WeekOutlook.Standing.LAST_CHANCE: "公司欠了 %s 元。下週再還不清，就撐不下去了",
	WeekOutlook.Standing.BANKRUPT: "公司欠了 %s 元，撐不下去了",
	WeekOutlook.Standing.ENDED: "第一個月結束了",
	WeekOutlook.Standing.ENDED_IN_DEBT: "第一個月結束了，公司還欠 %s 元",
}
const STOPS: Dictionary[LedgerEntry.Reason, String] = {
	LedgerEntry.Reason.EXHAUSTED: "太累", LedgerEntry.Reason.NO_CASH: "資金不足", LedgerEntry.Reason.LOCKED: "還沒解鎖",
	LedgerEntry.Reason.CAPPED: "沒有成長空間", LedgerEntry.Reason.WEEKLY_LIMIT: "這週上滿",
}

var outlook: WeekOutlook
var summary: WeekSummary
var growth: Array[AbilityGrowth] = []
var found: Array[Traits.Trait] = []


func begin(dim: float, face: Vector2, zoom: float, right_from: float) -> void:
	params["can_go_back"] = false
	stage(dim, face, zoom, right_from)
	outlook = session.settled_outlook()
	summary = session.summary_of(outlook.report)
	growth = session.growth_of(outlook.report)
	found = session.discoveries(session.state.week)


func headline() -> String:
	var lead: AbilityGrowth = summary.highlights[0] if summary.highlights else null
	match summary.headline:
		WeekSummary.Headline.PROMOTED:
			return "%s升上 %s 級" % [Abilities.NAMES[lead.ability], lead.grade_after]
		WeekSummary.Headline.IMPROVED:
			return "%s進步最多" % "、".join(summary.highlights.map(func(each: AbilityGrowth) -> String: return Abilities.NAMES[each.ability]))
		WeekSummary.Headline.ACCUMULATED:
			return "慢慢累積的一週"
		WeekSummary.Headline.ALL_STOPPED:
			return "這週沒上到課"
		WeekSummary.Headline.WORKED:
			return "努力打工的一週"
	return "好好休息的一週"


func radar(width: float) -> RadarChart:
	var now: Dictionary[String, int] = session.known_abilities(Demo.ARTIST)
	var before: Dictionary[String, int] = now.duplicate()
	for each: AbilityGrowth in growth:
		before[each.ability] = each.before
	var chart: RadarChart = RadarChart.new()
	chart.setup(catalog.abilities, [RadarChart.Series.create("現在", now, accent), RadarChart.Series.create("上週", before, UiTokens.PAPER, true)])
	chart.custom_minimum_size.x = width
	return chart


## 上過課的能力，一列一項。
func growth_rows(variation: String = "EmphasisLabel") -> BoxContainer:
	var result: BoxContainer = box(false, 2)
	for each: AbilityGrowth in growth:
		var line: BoxContainer = box(true, 12, [text("%s %d → %d" % [Abilities.NAMES[each.ability], each.before, each.after], variation), text("+%d" % each.gain(), variation, UiTokens.SUCCESS)])
		if each.is_promoted():
			line.add_child(text("%s → %s" % [each.grade_before, each.grade_after], variation, UiTokens.AMBER_LIGHT))
		result.add_child(line)
	return result


func money_line() -> String:
	return "資金 %s → %s" % [UiTokens.money(outlook.report.cash_start), UiTokens.money(outlook.report.cash_end)]


func money_detail(separator: String = "　") -> String:
	return separator.join(["打工 %s" % signed(outlook.report.income), "課程 %s" % signed(-outlook.report.action_cost), "租金 %s" % signed(-outlook.report.rent)])


func fatigue_line() -> String:
	return "疲勞 %d → %d%s" % [outlook.report.fatigue_start, outlook.report.fatigue_end, "" if outlook.is_final else "，下週由 %d 開始" % outlook.report.fatigue_end]


func stops_line() -> String:
	return "　".join(summary.stops.map(func(stop: WeekSummary.Stop) -> String: return "%s %d 格" % [STOPS[stop.reason], stop.slots.size()]))


func found_line() -> String:
	return "發現天賦：%s" % "、".join(found.map(func(each: Traits.Trait) -> String: return each.name))


## 負債、破產與結束。沒有時為 null。永遠獨立一條，不和標題寫在一起。
func warning() -> Control:
	var kind: WeekOutlook.Standing = outlook.standing()
	if kind == WeekOutlook.Standing.SAFE:
		return null
	var words: String = STANDINGS[kind]
	var is_bad: bool = kind != WeekOutlook.Standing.ENDED
	var label: Label = text(words % UiTokens.money(-outlook.report.cash_end) if is_bad else words, "EmphasisLabel", UiTokens.CORAL if is_bad else UiTokens.AMBER_LIGHT)
	label.name = "Standing"
	var bar: ColorRect = ColorRect.new()
	bar.color = UiTokens.CORAL if is_bad else UiTokens.AMBER
	bar.custom_minimum_size = Vector2(6, 0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box(true, 12, [bar, label])


func next_button() -> Button:
	return button("看結果" if outlook.is_final else "安排第 %d 週" % (outlook.report.week + 1), "PrimaryButton", 260 if is_tight() else 290)


func person(width: float) -> BoxContainer:
	var result: BoxContainer = box(false, 2, [space(false), text(catalog.artists[Demo.ARTIST].name, "HeadingLabel"), text("第 %d 週" % outlook.report.week, "CaptionLabel", UiTokens.PAPER)])
	result.custom_minimum_size.x = width
	return result


func add_present(target: BoxContainer, children: Array) -> void:
	for child: Variant in children:
		if child:
			target.add_child(child)
