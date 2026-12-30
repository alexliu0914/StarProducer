class_name ActivityIcon
extends Control
## 行程活動的線條圖示。課程沿用資料指定的圖案，有收入的活動是錢幣，休息是月亮。

var tint: Color = UiTokens.PAPER

var _action: Catalog.Action
var _coin: Texture2D


func _init(edge: float = 30.0) -> void:
	custom_minimum_size = Vector2(edge, edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)


## action 為 null 代表已經不存在的活動，畫成問號。
func show_action(library: ArtLibrary, action: Catalog.Action, color: Color) -> void:
	_action = action
	_coin = library.texture("icon_cash")
	tint = color
	queue_redraw()


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	var corner: Vector2 = (size - Vector2(side, side)) / 2.0
	var width: float = maxf(side * 0.07, 2.0)
	if _action == null:
		draw_string(get_theme_font("font", "EmphasisLabel"), corner + Vector2(0, side * 0.85), "？", HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.8), tint)
	elif _action.course:
		TraitIcon.draw_motif(self, _action.course.icon, corner, side, tint, width)
	elif _action.gross > 0:
		if _coin:
			draw_texture_rect(_coin, Rect2(corner, Vector2(side, side)), false, tint)
		else:
			draw_arc(corner + Vector2(0.5, 0.5) * side, side * 0.4, 0, TAU, 32, tint, width, true)
	elif _action.id == Catalog.REST:
		_draw_moon(corner, side, width)
	else:
		# 其他活動，例如排練：舞台上的三角形播放記號。
		draw_arc(corner + Vector2(0.5, 0.5) * side, side * 0.4, 0, TAU, 32, tint, width, true)
		draw_colored_polygon([corner + Vector2(0.42, 0.33) * side, corner + Vector2(0.68, 0.5) * side, corner + Vector2(0.42, 0.67) * side], tint)


## 兩段圓弧共用上下兩個尖端，組成向右開口的月牙。
func _draw_moon(corner: Vector2, side: float, width: float) -> void:
	var center: Vector2 = corner + Vector2(0.5, 0.5) * side
	var line: PackedVector2Array = []
	for step: int in 25:
		line.append(center + Vector2.from_angle(lerpf(-0.3 * PI, -1.7 * PI, step / 24.0)) * side * 0.38)
	var bite: Vector2 = Vector2(cos(0.3 * PI) * 0.38 + 0.09, 0.0) * side
	var reach: Vector2 = line[-1] - center - bite
	for step: int in 17:
		line.append(center + bite + reach.rotated(lerpf(0.0, TAU - 2.0 * reach.angle(), step / 16.0)))
	draw_polyline(line, tint, width, true)
