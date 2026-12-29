extends "base.gd"
## 方案 A 角色陪伴型：人物占左半邊，右邊一次只排一天，上方七張日期卡保留整週。

const DAY: int = 4


func _setup() -> void:
	stage(0.35, Vector2(0.215, 0.37), 0.25, 0.3)
	var person: BoxContainer = box(false, 2, [
		space(false),
		box(true, 16, [text(catalog.artists[Demo.ARTIST].name, "HeadingLabel"), _aligned(text("疲勞 %d" % fatigue_now(), "EmphasisLabel", accent))]),
		wrapped(context.content.story.impression_of(session, Demo.ARTIST)),
		text(_abilities(["sing", "create"]), "EmphasisLabel"),
	])
	if is_tight():
		person.get_child(-1).hide()
		(person.get_child(1) as BoxContainer).add_theme_constant_override("separation", 4)
	var days: BoxContainer = box(true, 6)
	for day: int in WeekPlan.DAYS:
		days.add_child(_day_card(day))
	if is_tight():
		days.add_theme_constant_override("separation", 4)
	var slots: BoxContainer = box(true, 8)
	for period: int in WeekPlan.PERIODS:
		var slot: int = DAY * WeekPlan.PERIODS + period
		var each: Button = cell(slot, true)
		each.custom_minimum_size = Vector2(UiTokens.TOUCH, 130 if is_tight() else 150)
		fill(each, true, true)
		slots.add_child(box(false, 4, [_centered(Demo.PERIODS[period] + "上" if period != 1 else "下午"), each]))
		fill(slots.get_child(-1))
	var outcome: BoxContainer = box(false, 0, [
		text("結算後資金 %s（%s）" % [UiTokens.money(week.cash_end), signed(week.cash_end - week.cash_start)], "EmphasisLabel"),
		text("%s　疲勞最高 %d" % [gains_text(), fatigue_peak()]),
	])
	var plan_side: BoxContainer = box(false, 8, [
		days, fill(slots, true, true),
		text("%s：%s" % [Demo.slot_name(Demo.PROBLEM_SLOT), problem_text(Demo.PROBLEM_SLOT)], "Label", UiTokens.CORAL),
		box(true, 12, [fill(outcome), button("預覽" if is_tight() else "看預覽", "PrimaryButton", 130 if is_tight() else 210)]),
	])
	rows.add_child(fill(box(true, 18, [fill(person, true, true, 0.3 if is_tight() else 0.62), fill(plan_side, true, true)]), true, true))


func _abilities(shown: Array[String]) -> String:
	return "　".join(shown.map(func(ability: String) -> String: return "%s %d" % [Abilities.NAMES[ability], session.known_ability(Demo.ARTIST, ability)]))


func _aligned(label: Label) -> Label:
	label.size_flags_vertical = Control.SIZE_SHRINK_END
	return label


func _centered(content: String) -> Label:
	var label: Label = text(content, "CaptionLabel", UiTokens.PAPER)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _day_card(day: int) -> Button:
	var card: Button = button("", "Button", UiTokens.TOUCH, "", 112 if is_tight() else 128)
	card.toggle_mode = true
	card.button_pressed = day == DAY
	var glyphs: BoxContainer = box(true, 1)
	glyphs.alignment = BoxContainer.ALIGNMENT_CENTER
	var has_problem: bool = false
	for period: int in WeekPlan.PERIODS:
		var entry: LedgerEntry = week.entries[day * WeekPlan.PERIODS + period]
		var glyph: Glyph = Glyph.new()
		glyph.custom_minimum_size = Vector2(24, 32)
		var is_problem: bool = entry.reason != LedgerEntry.Reason.PLANNED
		has_problem = has_problem or is_problem
		glyph.show_action(context.art, catalog, entry.planned_id, UiTokens.CORAL if is_problem else SlotCell.tint_of(catalog, entry.planned_id, accent))
		glyphs.add_child(glyph)
	var inside: BoxContainer = box(false, 6, [_centered(Demo.DAYS[day]), glyphs])
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(inside)
	return fill(card)
