class_name MapPin
extends Button
## 地圖標記。底端尖點對準地圖位置，整個元件都可觸控。

const PIN_SIZE: Vector2 = Vector2(200, 158)
const RADIUS: float = 40.0

var accent: Color = UiTokens.AMBER
var _label: Label = Label.new()


func _init() -> void:
	theme_type_variation = "BareButton"
	custom_minimum_size = PIN_SIZE
	size = PIN_SIZE
	toggle_mode = true
	_label.theme_type_variation = "SignLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	for changed: Signal in [toggled, focus_entered, focus_exited, mouse_entered, mouse_exited]:
		changed.connect(queue_redraw.unbind(1) if changed == toggled else queue_redraw)


func setup(library: ArtLibrary, place_name: String, icon_id: String, color: Color) -> void:
	accent = color
	_label.text = place_name
	_label.position = Vector2(0, 0)
	_label.size = Vector2(PIN_SIZE.x, 50)
	var view: IconView = IconView.create(library, icon_id, 48, UiTokens.INK)
	view.position = Vector2(PIN_SIZE.x * 0.5 - 24, 54 + RADIUS - 24)
	view.size = Vector2(48, 48)
	add_child(view)


func point_at(target: Vector2) -> void:
	position = target - Vector2(PIN_SIZE.x * 0.5, PIN_SIZE.y)


func _draw() -> void:
	var center: Vector2 = Vector2(PIN_SIZE.x * 0.5, 54 + RADIUS)
	var active: bool = button_pressed or is_hovered() or has_focus(true)
	var color: Color = accent.lightened(0.25) if active else accent
	draw_circle(Vector2(center.x, PIN_SIZE.y), 9, Color(UiTokens.INK, 0.55), true, -1, true)
	if active:
		draw_circle(center, RADIUS + 9, Color(UiTokens.PAPER, 0.9), true, -1, true)
	draw_colored_polygon([center + Vector2(-24, 28), center + Vector2(24, 28), Vector2(center.x, PIN_SIZE.y)], color)
	draw_circle(center, RADIUS, color, true, -1, true)
	# 招牌底板依文字寬度決定。
	var width: float = _label.get_minimum_size().x + 36.0
	var plate: StyleBoxFlat = StyleBoxFlat.new()
	plate.bg_color = UiTokens.PAPER
	plate.set_corner_radius_all(6)
	plate.shadow_color = Color(UiTokens.INK, 0.5)
	plate.shadow_size = 6
	draw_style_box(plate, Rect2((PIN_SIZE.x - width) * 0.5, 2, width, 46))
