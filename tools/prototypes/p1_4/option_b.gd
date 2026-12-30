extends "base.gd"
## 方案 B 行程操作型：行程表橫跨整個畫面。先在下方選活動，再連續點格子填入。

const PALETTE: Array[String] = ["rest", "shift", "vocal", "drama", "rhythm_basics", "posture", "speech_basics", "idea_sparks"]


func _setup() -> void:
	stage(0.72, Vector2(0.08, 0.3), 0.18, 0.0)
	character.hide()
	rows.add_child(board(96 if is_tight() else 98, 40))
	var portrait: PortraitView = PortraitView.new()
	portrait.custom_minimum_size = Vector2(72, 72)
	portrait.setup(context.art, Demo.ARTIST)
	var outlook: BoxContainer = box(false, 0, [
		text("結算後資金 %s（%s）　疲勞最高 %d%s" % [UiTokens.money(week.cash_end), signed(week.cash_end - week.cash_start), fatigue_peak(), "" if is_tight() else "　" + gains_text()], "EmphasisLabel"),
		text("%s：%s" % [Demo.slot_name(Demo.PROBLEM_SLOT), problem_text(Demo.PROBLEM_SLOT)], "Label", UiTokens.CORAL),
	])
	rows.add_child(fill(box(true, 16, [portrait, outlook]), true, true))
	var palette: BoxContainer = box(true, 4 if is_tight() else 6)
	for id: String in PALETTE:
		palette.add_child(_brush(id, id == "vocal"))
	palette.add_child(button("預覽" if is_tight() else "看預覽", "PrimaryButton", 112 if is_tight() else 200))
	rows.add_child(palette)


func _brush(id: String, chosen: bool) -> Button:
	var brush: Button = button("", "Button", UiTokens.TOUCH)
	brush.toggle_mode = true
	brush.button_pressed = chosen
	var glyph: Glyph = Glyph.new()
	glyph.custom_minimum_size = Vector2(36, 36)
	glyph.show_action(context.art, catalog, id, SlotCell.tint_of(catalog, id, accent) if id != "rest" else UiTokens.PAPER)
	var ability: String = catalog.ability_of(id)
	var label: Label = text(Demo.NAMES.get(id, ""), "CaptionLabel", UiTokens.PAPER)
	if ability:
		var lessons: Vector2i = session.weekly_lessons(plan)[ability]
		label.text = "%s %d" % [Abilities.NAMES[ability], lessons.x]
		if lessons.x > lessons.y:
			label.add_theme_color_override("font_color", UiTokens.CORAL)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var inside: BoxContainer = box(false, 2, [glyph, label])
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brush.add_child(inside)
	return fill(brush)
