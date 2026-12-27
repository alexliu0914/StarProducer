class_name TraitDemo
extends Control
## 只供檢查與截圖：全部天賦的圖示與名稱，依種類與稀有度排列，並附上未揭露的樣子。不在遊戲中使用。


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = load(ProjectSettings.get_setting("gui/theme/custom"))
	var back: ColorRect = ColorRect.new()
	back.color = UiTokens.INK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	rows.add_theme_constant_override("separation", 2)
	add_child(rows)
	var rules: Traits = ContentLoader.load_catalog().catalog.traits
	var groups: Array[Array] = [TraitRules.candidates(rules, Traits.Kind.CORE, "", [])]
	for rarity: Traits.Rarity in rules.rarities:
		groups.append(TraitRules.candidates(rules, Traits.Kind.POSITIVE, rarity.id, []))
	groups.append(TraitRules.candidates(rules, Traits.Kind.NEGATIVE, "", []))
	for ids: Array[String] in groups:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		rows.add_child(row)
		row.add_child(_label(TraitWords.kind(rules, rules.all[ids[0]]), 100, TraitIcon.color_of(rules.all[ids[0]])))
		for id: String in ids:
			row.add_child(_cell(rules, rules.all[id]))
		if ids == groups[0]:
			row.add_child(_cell(rules, null))


func _cell(rules: Traits, item: Traits.Trait) -> Control:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.add_theme_constant_override("separation", -2)
	var icon: TraitIcon = TraitIcon.new()
	icon.show_trait(rules, item)
	cell.add_child(icon)
	cell.add_child(_label(item.name if item else "還不知道", 94, TraitIcon.color_of(item)))
	return cell


func _label(text: String, width: float, tint: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = "CaptionLabel"
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", tint)
	return label
