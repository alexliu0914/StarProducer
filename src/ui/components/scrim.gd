class_name Scrim
extends Control
## 由畫面一側淡出的暗色，讓文字直接壓在場景上也看得清楚，不必加底框。

@export_enum("left", "top", "right", "bottom") var from_side: String = "bottom"
@export var color: Color = UiTokens.INK
@export_range(0.0, 1.0) var strength: float = 0.9


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func looks_like(other: Scrim) -> bool:
	return from_side == other.from_side and color == other.color and strength == other.strength and get_rect().is_equal_approx(other.get_rect())


func _draw() -> void:
	var solid: Color = Color(color, strength)
	var clear: Color = Color(color, 0.0)
	# 依左上、右上、右下、左下的順序。
	var corners: Dictionary[String, Array] = {
		"left": [solid, clear, clear, solid],
		"top": [solid, solid, clear, clear],
		"right": [clear, solid, solid, clear],
		"bottom": [clear, clear, solid, solid],
	}
	# 錨點換算成像素時會進位，多畫一點才不會在螢幕邊緣露出一條線。
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(2.0)
	draw_polygon(
		[area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)],
		PackedColorArray(corners[from_side]))
