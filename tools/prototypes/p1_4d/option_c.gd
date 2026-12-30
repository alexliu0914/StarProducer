extends "base.gd"
## 方案 C 分頁：人物、標題與警告固定不動，底部以「成長、收支、每天」三個頁籤切換，與人物資料頁的操作相同。

const TABS: Array[String] = ["成長", "收支", "每天"]


func _setup() -> void:
	begin(0.5, Vector2(0.115, 0.335), 0.185, 0.22)
	var tight: bool = is_tight()
	var page: String = params.get("page", TABS[0])
	var tabs: BoxContainer = box(true, 8)
	for each: String in TABS:
		var tab: Button = button(each, "Button", 96 if tight else 120)
		tab.toggle_mode = true
		tab.button_pressed = each == page
		tabs.add_child(tab)
	var right: BoxContainer = box(false, 8, [text(headline(), "HeadingLabel")])
	add_present(right, [warning()])
	if tight and right.get_child_count() > 1:
		(right.find_child("Standing", true, false) as Label).theme_type_variation = "CaptionLabel"
	var body: Control
	match page:
		"收支":
			body = _money()
		"每天":
			body = _days()
		_:
			var side: BoxContainer = growth_rows("Label" if tight else "EmphasisLabel")
			side.alignment = BoxContainer.ALIGNMENT_CENTER
			if found:
				side.add_child(text(found_line(), "CaptionLabel", UiTokens.AMBER_LIGHT))
			body = box(true, 12, [fill(radar(330 if tight else 420), true, true, 1.2), fill(side, true, true)])
	right.add_child(fill(body, true, true))
	rows.add_child(fill(box(true, 12, [person(150 if tight else 230), fill(right, true, true)]), true, true))
	rows.add_child(box(true, 12, [tabs, space(), next_button()]))


## 逐日的文字。21 個格子在大字模式會小於觸控尺寸，而這裡不需要點選。
func _days() -> Control:
	var result: GridContainer = GridContainer.new()
	result.columns = 1 + WeekPlan.PERIODS
	result.add_theme_constant_override("h_separation", 22)
	result.add_theme_constant_override("v_separation", 0 if is_tight() else 6)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stopped: Array = outlook.report.interrupted.map(func(entry: LedgerEntry) -> int: return entry.slot)
	for day: int in WeekPlan.DAYS:
		result.add_child(text(Demo.DAYS[day], "CaptionLabel", UiTokens.MUTED))
		for period: int in WeekPlan.PERIODS:
			var slot: int = day * WeekPlan.PERIODS + period
			var id: String = outlook.report.entries[slot].planned_id
			var is_stopped: bool = slot in stopped
			result.add_child(fill(text(catalog.name_of(id) + ("　改休息" if is_stopped else ""), "CaptionLabel", UiTokens.CORAL if is_stopped else (UiTokens.MUTED if id == Catalog.REST else UiTokens.PAPER))))
	return result


func _money() -> Control:
	var result: BoxContainer = box(false, 0 if is_tight() else 6)
	var size: String = "Label" if is_tight() else "EmphasisLabel"
	var report: WeekReport = outlook.report
	for line: Array in [["上週留下", report.cash_start, false], ["打工收入", report.income, true], ["課程費用", -report.action_cost, true], ["租金", -report.rent, true], ["結餘", report.cash_end, false]]:
		result.add_child(box(true, 12, [text(line[0], size), space(), text(signed(line[1]) if line[2] else UiTokens.money(line[1]), size, UiTokens.CORAL if line[1] < 0 else UiTokens.PAPER)]))
	result.add_child(text(fatigue_line(), "CaptionLabel", UiTokens.PAPER))
	if summary.stops:
		result.add_child(text("改成休息：%s" % stops_line(), "CaptionLabel", UiTokens.CORAL))
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	return result
