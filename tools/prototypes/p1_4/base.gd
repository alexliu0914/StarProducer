extends GameScreen
## 設計原型的共用骨架。**只供比較設計，不在遊戲中使用**，也不接上任何指令。
## 顏色、字級、頂列、立繪與背景都使用正式元件，數字全部來自 GameSession 的查詢。

const Demo = preload("demo.gd")
const SlotCell = preload("slot_cell.gd")
const Glyph = preload("glyph.gd")
const FatigueLine = preload("fatigue_line.gd")

var session: GameSession
var catalog: Catalog
var plan: WeekPlan
var week: WeekReport
var accent: Color
var character: CharacterView = CharacterView.new()
var rows: VBoxContainer = VBoxContainer.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var frame: SafeFrame = SafeFrame.new()
	frame.name = "SafeArea"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.owner = self
	frame.unique_name_in_owner = true
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## dim 為背景的變暗程度，face 為臉部中心的位置，zoom 為臉部高度。
func stage(dim: float, face: Vector2, zoom: float, right_from: float) -> void:
	session = context.service.session
	catalog = session.catalog
	plan = session.state.plan.copy()
	week = session.preview(plan) if session.state.phase == GameState.Phase.PLANNING else session.report(session.state.week)
	accent = context.world.location_of(Demo.ARTIST).accent
	var back: ArtView = ArtView.new()
	back.name = "Background"
	back.library = context.art
	back.asset_id = "bg_office"
	back.tint = Color(UiTokens.INK, dim)
	character.library = context.art
	character.framing = CharacterView.Framing.BUST
	character.anchor = face
	character.zoom = zoom
	character.show_character(Demo.ARTIST, "smile")
	var layers: Array[Control] = [back, character, _scrim("right", right_from, 0.0, 0.95), _scrim("bottom", 0.0, 0.42, 0.95), _scrim("top", 0.0, 0.0, 0.6, 0.22)]
	for index: int in layers.size():
		add_child(layers[index])
		move_child(layers[index], index)
		if index < 2:
			layers[index].set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rows.add_theme_constant_override("separation", 8)
	safe_area.add_child(rows)
	var bar: TopBar = TopBar.new()
	setup_top_bar(bar, params.get("can_go_back", true))
	rows.add_child(bar)
	bar.show_place(context.art, params["title"] + ("・原型" if is_tight() else ""), "icon_schedule", UiTokens.AMBER)
	if is_tight():
		return
	var tag: Label = text("設計原型　示範數據", "CaptionLabel", UiTokens.AMBER_LIGHT)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(tag)
	bar.move_child(tag, 2)


## 大字模式加上兩側瀏海時，可用寬度不到 1000，改用較省空間的排法。
func is_tight() -> bool:
	return get_viewport_rect().size.x - SafeFrame.simulated_insets.x - SafeFrame.simulated_insets.z - UiTokens.EDGE_X * 2 < 1000


func _scrim(side: String, left: float, top: float, strength: float, bottom: float = 1.0) -> Scrim:
	var scrim: Scrim = Scrim.new()
	scrim.from_side = side
	scrim.strength = strength
	scrim.anchor_left = left
	scrim.anchor_top = top
	scrim.anchor_right = 1.0
	scrim.anchor_bottom = bottom
	return scrim


func text(content: String, variation: String = "Label", color: Color = UiTokens.PAPER) -> Label:
	var label: Label = Label.new()
	label.text = content
	label.theme_type_variation = variation
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func wrapped(content: String, variation: String = "Label", color: Color = UiTokens.PAPER) -> Label:
	var label: Label = text(content, variation, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func box(is_row: bool, gap: int, children: Array = []) -> BoxContainer:
	var result: BoxContainer = HBoxContainer.new() if is_row else VBoxContainer.new()
	result.add_theme_constant_override("separation", gap)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in children:
		result.add_child(child)
	return result


func fill(control: Control, horizontal: bool = true, vertical: bool = false, ratio: float = 1.0) -> Control:
	if horizontal:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if vertical:
		control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio = ratio
	return control


func space(is_row: bool = true) -> Control:
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return fill(gap, is_row, not is_row)


func button(label: String, variation: String, width: float, icon_id: String = "", height: float = UiTokens.TOUCH) -> Button:
	var result: Button = Button.new()
	result.text = label
	result.theme_type_variation = variation
	result.custom_minimum_size = Vector2(width, height)
	if icon_id:
		result.icon = context.art.texture(icon_id)
		result.add_theme_constant_override("icon_max_width", 40)
	return result


func cell(slot: int, is_large: bool = false) -> Button:
	var result: SlotCell = SlotCell.new()
	result.setup(context.art, catalog, week.entries[slot], accent, is_large)
	return fill(result)


## 7 天 × 3 個時段。label_width 為時段名稱的寬度。
func board(height: float, label_width: float, gap: int = 6) -> VBoxContainer:
	var result: BoxContainer = box(false, gap)
	var head: BoxContainer = box(true, gap)
	head.add_child(_fixed("", label_width))
	for day: String in Demo.DAYS:
		var title: Label = text(day, "CaptionLabel", UiTokens.PAPER)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(fill(title))
	for title: Control in head.get_children():
		title.custom_minimum_size.x = maxf(title.custom_minimum_size.x, 0.0)
	result.add_child(head)
	for period: int in WeekPlan.PERIODS:
		var line: BoxContainer = box(true, gap)
		line.add_child(_fixed(Demo.PERIODS[period], label_width))
		for day: int in WeekPlan.DAYS:
			var each: Button = cell(day * WeekPlan.PERIODS + period)
			each.custom_minimum_size = Vector2(UiTokens.TOUCH, height)
			line.add_child(each)
		result.add_child(line)
	return result


func _fixed(content: String, width: float) -> Label:
	var label: Label = text(content, "EmphasisLabel", UiTokens.MUTED)
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func fatigue_now() -> int:
	return session.state.artist.fatigue


func fatigue_peak() -> int:
	return week.entries.map(func(entry: LedgerEntry) -> int: return entry.fatigue_after).max()


static func signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + UiTokens.money(amount)


func gains_text(separator: String = "　") -> String:
	var parts: Array[String] = []
	for ability: String in Abilities.IDS:
		if week.ability_gains.get(ability, 0) > 0:
			parts.append("%s +%d" % [Abilities.NAMES[ability], week.ability_gains[ability]])
	return separator.join(parts)


## 目前選取的那一格為什麼不能上課，文字來自正式規則。
func problem_text(slot: int) -> String:
	for offer: CourseOffer in session.courses_at(plan, slot):
		if offer.course.id == plan.action_at(slot):
			return offer.explain()
	return ""
