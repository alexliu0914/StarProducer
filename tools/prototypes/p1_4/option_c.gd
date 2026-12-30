extends "base.gd"
## 方案 C 混合平衡型：左側半身人物與狀態，右側完整的一週，下方是這週的疲勞走勢與預期結果。


func _setup() -> void:
	stage(0.55, Vector2(0.115, 0.335), 0.185, 0.12)
	var person: BoxContainer = box(false, 2, [
		space(false), text(catalog.artists[Demo.ARTIST].name, "HeadingLabel"), text("疲勞 %d" % fatigue_now(), "EmphasisLabel", accent),
		wrapped(context.content.story.impression_of(session, Demo.ARTIST), "CaptionLabel", UiTokens.PAPER),
	])
	person.custom_minimum_size.x = 150 if is_tight() else 214
	if is_tight():
		person.get_child(-1).hide()
	var line: FatigueLine = FatigueLine.new()
	line.setup(catalog, week.entries, accent)
	line.custom_minimum_size.y = 24
	var right: BoxContainer = box(false, 6, [
		board(96 if is_tight() else 97, 30 if is_tight() else 46, 5),
		fill(box(true, 5, [_strip_name(), fill(line, true, true)]), true, true),
		box(true, 8, [
			text(_problem(), "Label", UiTokens.CORAL), space(),
			text("疲勞 %d 成長減少　%d 強制休息" % [catalog.tired_fatigue, catalog.exhausted_fatigue], "CaptionLabel"),
		]),
	])
	rows.add_child(fill(box(true, 14, [person, fill(right, true, true)]), true, true))
	if is_tight():
		# 疲勞走勢與說明讓位給格子，問題改寫在下方的第二行。
		right.get_child(1).hide()
		right.get_child(2).hide()
	var outlook: BoxContainer = box(false, 0, [
		text("結算後資金 %s（%s）" % [UiTokens.money(week.cash_end), signed(week.cash_end - week.cash_start)] + ("　疲勞最高 %d" % fatigue_peak() if is_tight() else ""), "EmphasisLabel"),
		text(_problem(), "Label", UiTokens.CORAL) if is_tight() else text("%s　疲勞最高 %d" % [gains_text(), fatigue_peak()]),
	])
	outlook.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(box(true, 12, [fill(outlook), button("連續填入", "Button", 170 if is_tight() else 200), button("看預覽", "PrimaryButton", 160 if is_tight() else 230)]))


func _problem() -> String:
	return "%s：%s" % [Demo.slot_name(Demo.PROBLEM_SLOT), problem_text(Demo.PROBLEM_SLOT)]


func _strip_name() -> Label:
	var label: Label = _fixed("疲勞", 46)
	label.theme_type_variation = "CaptionLabel"
	return label
