class_name ActivityTile
extends Button
## 行程的一格與選活動的卡片共用的外形：斜切外框、圖示與置中的文字。內容就地更新，不重建節點，焦點才不會跑掉。

## 外框的樣子。危險與選取都不只靠顏色：危險另有斜線、粗框與文字，選取另有白色粗框與底部的色條。
enum Edge { QUIET, NORMAL, CHOSEN, TROUBLE }

var icon_view: ActivityIcon = ActivityIcon.new()

var _tint: Color = UiTokens.MUTED
var _edge: Edge = Edge.QUIET
var _lines: VBoxContainer = VBoxContainer.new()
var _name: Label = _line("Name")
var _note: Label = _line("Note")
var _lock: IconView
var _title: String


func _init() -> void:
	theme_type_variation = "BareButton"
	custom_minimum_size = Vector2(UiTokens.TOUCH, UiTokens.TOUCH)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lines.name = "Lines"
	_lines.alignment = BoxContainer.ALIGNMENT_CENTER
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_theme_constant_override("separation", -2)
	add_child(_lines)
	icon_view.name = "Icon"
	icon_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "Footer"
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_note)
	for child: Control in [icon_view, _name, footer]:
		_lines.add_child(child)
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	for changed: Signal in [focus_entered, focus_exited, button_down, button_up, mouse_entered, mouse_exited]:
		changed.connect(queue_redraw)
	resized.connect(_break_title)


func paint(tint: Color, edge: Edge) -> void:
	_tint = tint
	_edge = edge
	queue_redraw()


func write(title: String, note: String, note_color: Color) -> void:
	_title = title
	_note.text = note
	_note.add_theme_color_override("font_color", note_color)
	_lines.get_node("Footer").visible = not note.is_empty()
	_break_title()


## 說明前面加上鎖頭，還沒解鎖不只靠顏色與文字分辨。
func show_lock(library: ArtLibrary, is_locked: bool) -> void:
	if _lock == null:
		_lock = IconView.create(library, "icon_lock", 20, UiTokens.MUTED)
		_note.add_sibling(_lock)
		_lock.get_parent().move_child(_lock, 0)
	_lock.visible = is_locked


## 太窄時分成兩行。課名以前兩個字為一個詞，例如「專業／聲樂指導」。
func _break_title() -> void:
	var needed: float = _name.get_theme_font("font").get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, _name.get_theme_font_size("font_size")).x
	_name.text = _title if needed <= size.x - 8.0 or _title.length() < 4 else "%s\n%s" % [_title.left(2), _title.substr(2)]


static func _line(node_name: String) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.theme_type_variation = "CaptionLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_constant_override("line_spacing", -8)
	label.add_theme_color_override("font_color", UiTokens.PAPER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _outline(margin: float) -> PackedVector2Array:
	var lean: float = minf(size.y * UiTokens.SKEW * 0.5, 9.0)
	return [Vector2(lean + margin, margin), Vector2(size.x - margin, margin), Vector2(size.x - lean - margin, size.y - margin), Vector2(margin, size.y - margin)]


func _draw() -> void:
	var shape: PackedVector2Array = _outline(1.0)
	draw_colored_polygon(shape, Color(UiTokens.INK, 0.66))
	draw_colored_polygon(shape, Color(_tint, 0.42 if button_pressed or is_hovered() else (0.07 if _edge == Edge.QUIET else 0.24)))
	var color: Color = Color(_tint, 0.32 if _edge == Edge.QUIET else 0.9)
	var width: float = 1.8
	match _edge:
		Edge.CHOSEN:
			color = UiTokens.PAPER
			width = 4.0
			draw_rect(Rect2(8, size.y - 9, size.x - 20, 5), UiTokens.AMBER)
		Edge.TROUBLE:
			color = UiTokens.DANGER.lightened(0.25)
			width = 4.0
			for start: float in range(0, int(size.x), 16):
				draw_line(Vector2(start, size.y - 3), Vector2(minf(start + 14.0, size.x - 6.0), size.y - 3 - minf(14.0, size.x - 6.0 - start)), Color(color, 0.7), 2.0, true)
	shape = _outline(maxf(width / 2.0, 1.0))
	shape.append(shape[0])
	draw_polyline(shape, color, width, true)
	if has_focus(true):
		var ring: PackedVector2Array = _outline(-3.0)
		ring.append(ring[0])
		draw_polyline(ring, UiTokens.FOCUS, 3.0, true)
