extends Button
## 行程的一格。形狀沿用斜切外形，顏色只分三種意思：上課、賺錢、休息。有問題的格子另外加粗框與警告圖示。

const Demo = preload("demo.gd")
const Glyph = preload("glyph.gd")

var tint: Color
var is_problem: bool
var is_quiet: bool


func _init() -> void:
	theme_type_variation = "BareButton"


## entry 為預覽得到的這一格。is_large 時在名稱下方多寫一行影響。
func setup(library: ArtLibrary, catalog: Catalog, entry: LedgerEntry, accent: Color, is_large: bool = false) -> void:
	name = "Slot%d" % entry.slot
	is_problem = entry.reason != LedgerEntry.Reason.PLANNED
	is_quiet = entry.planned_id == Catalog.REST
	tint = tint_of(catalog, entry.planned_id, accent)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 2)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lines)
	var glyph: Glyph = Glyph.new()
	glyph.custom_minimum_size = Vector2(44, 44) if is_large else Vector2(34, 34)
	glyph.show_action(library, catalog, entry.planned_id, UiTokens.CORAL if is_problem else (UiTokens.MUTED if is_quiet else UiTokens.PAPER))
	lines.add_child(glyph)
	_line(lines, Demo.action_name(catalog, entry.planned_id), "EmphasisLabel" if is_large else "CaptionLabel", UiTokens.MUTED if is_quiet else UiTokens.PAPER)
	if is_problem:
		var mark: IconView = IconView.create(library, "icon_warning", 28, UiTokens.CORAL)
		mark.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		mark.offset_left = -36
		mark.offset_right = -8
		mark.offset_top = 6
		mark.offset_bottom = 34
		add_child(mark)
	if is_large:
		_line(lines, _effect(entry), "CaptionLabel", UiTokens.CORAL if is_problem else UiTokens.PAPER)


static func tint_of(catalog: Catalog, id: String, accent: Color) -> Color:
	if id == Catalog.REST:
		return UiTokens.MUTED
	return accent if catalog.actions[id].course else UiTokens.AMBER


func _effect(entry: LedgerEntry) -> String:
	if is_problem:
		return "會改成休息"
	if entry.stat:
		return "%s +%d\n疲勞 +%d" % [Abilities.NAMES[entry.stat], entry.ability_after - entry.ability_before, entry.fatigue_after - entry.fatigue_before]
	if entry.income:
		return "收入 +%s\n疲勞 +%d" % [UiTokens.money(entry.income), entry.fatigue_after - entry.fatigue_before]
	return "疲勞 %d → %d" % [entry.fatigue_before, entry.fatigue_after]


func _line(parent: Control, content: String, variation: String, color: Color) -> void:
	var label: Label = Label.new()
	label.text = content
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)


func _draw() -> void:
	var lean: float = minf(size.y * UiTokens.SKEW * 0.5, 10.0)
	var points: PackedVector2Array = [Vector2(lean, 1), Vector2(size.x - 1, 1), Vector2(size.x - lean, size.y - 1), Vector2(1, size.y - 1)]
	draw_colored_polygon(points, Color(UiTokens.INK, 0.62))
	draw_colored_polygon(points, Color(tint, 0.05 if is_quiet else 0.24))
	points.append(points[0])
	var edge: Color = UiTokens.CORAL if is_problem else Color(tint, 0.3 if is_quiet else 0.85)
	draw_polyline(points, edge, 4.0 if is_problem else 1.8, true)
