extends "base.gd"
## 方案 C 的活動選擇：六項能力 × 三個等級的課程表，加上打工與休息。示範週五晚上，歌藝已經上滿。

const SLOT: int = Demo.PROBLEM_SLOT
const CHOSEN: String = "posture"


func _setup() -> void:
	params["title"] = Demo.slot_name(SLOT) + ("" if is_tight() else "要做什麼")
	stage(0.78, Vector2(0.1, 0.3), 0.18, 0.0)
	character.hide()
	var offers: Array[CourseOffer] = session.courses_at(plan, SLOT)
	var planned: Dictionary[String, Vector2i] = session.weekly_lessons(plan)
	var table: BoxContainer = box(true, 8)
	for ability: String in Abilities.IDS:
		var mine: Array[CourseOffer] = offers.filter(func(offer: CourseOffer) -> bool: return offer.course.ability == ability)
		# 整週排了幾堂，超額時另外寫實際上得到幾堂。這一格能不能上由各門課的卡片說明。
		var lessons: Vector2i = planned[ability]
		var is_over: bool = lessons.x > lessons.y
		var gap: String = " " if is_tight() else "　"
		var head: Label = text(Abilities.NAMES[ability] + gap + ("%d 堂上 %d" % [lessons.x, lessons.y] if is_over else "%d 堂" % lessons.x), "CaptionLabel", UiTokens.CORAL if is_over else UiTokens.PAPER)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var column: BoxContainer = box(false, 6, [head])
		for offer: CourseOffer in mine:
			column.add_child(_card(offer))
		table.add_child(fill(column))
	if is_tight():
		# 三個等級放不下，課程表改為上下捲動。
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(fill(table))
		rows.add_child(fill(scroll, true, true))
		rows.add_child(_detail(offers))
	else:
		rows.add_child(table)
		rows.add_child(fill(_detail(offers), true, true))
	rows.add_child(box(true, 12, [_plain("rest"), _plain("shift"), space(), button("排入%s" % Demo.slot_name(SLOT), "PrimaryButton", 270, "icon_check")]))


func _card(offer: CourseOffer) -> Button:
	var card: Button = button("", "Button", UiTokens.TOUCH)
	card.toggle_mode = true
	card.button_pressed = offer.course.id == CHOSEN
	card.disabled = not offer.can_join()
	var color: Color = UiTokens.PAPER if offer.can_join() else UiTokens.MUTED
	var note: String = "+%d" % offer.gain
	match offer.reason:
		LedgerEntry.Reason.LOCKED: note = "需要 %d" % offer.course.requires
		LedgerEntry.Reason.WEEKLY_LIMIT: note = "這週已滿"
		LedgerEntry.Reason.CAPPED: note = "到頂了"
		LedgerEntry.Reason.NO_CASH: note = "資金不足"
		LedgerEntry.Reason.EXHAUSTED: note = "太累了"
	var lines: BoxContainer = box(false, 0)
	for content: String in [offer.course.name, note]:
		var label: Label = text(content, "CaptionLabel", color if content == offer.course.name else (UiTokens.SUCCESS if offer.can_join() else UiTokens.MUTED))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(label)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(lines)
	return card


## 選了之後這一格與整週的變化。整週的數字重新向正式規則查詢，不在畫面相加。
func _detail(offers: Array[CourseOffer]) -> Control:
	var offer: CourseOffer = offers.filter(func(each: CourseOffer) -> bool: return each.course.id == CHOSEN)[0]
	var changed: WeekPlan = plan.copy()
	changed.slots[SLOT] = CHOSEN
	var after: WeekReport = session.preview(changed)
	var course: Courses.Course = offer.course
	var notes: Array[String] = []
	if offer.is_tired:
		notes.append("疲勞已達 %d，成長只剩 %d%%。" % [catalog.tired_fatigue, course.tired_percent])
	# 這一格更累之後，後面原本可以做的事可能跟著停掉。
	for entry: LedgerEntry in after.interrupted:
		if entry.slot != SLOT:
			notes.append("%s的%s會因為太累改成休息。" % [Demo.slot_name(entry.slot), Demo.action_name(catalog, entry.planned_id)])
	return box(false, 0, [
		wrapped("%s　%s %d → %d　費用 %s 元　疲勞 +%d" % [course.name, Abilities.NAMES[course.ability], offer.value, offer.value + offer.gain, UiTokens.money(course.cost), course.fatigue], "EmphasisLabel"),
		wrapped("".join(notes) if notes else course.text, "Label", UiTokens.CORAL if notes else UiTokens.PAPER),
	])


func _plain(id: String) -> Button:
	var choice: Button = button(Demo.NAMES[id], "Button", 190)
	var glyph: Glyph = Glyph.new()
	glyph.show_action(context.art, catalog, id, UiTokens.PAPER)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	glyph.offset_left = 24
	glyph.offset_right = 58
	choice.add_child(glyph)
	choice.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return choice
