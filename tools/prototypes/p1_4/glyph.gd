extends Control
## 行程的線條圖示。課程沿用 TraitIcon 的圖案，打工使用既有的資金圖示，休息畫成月亮。

var action_id: String
var icon: String
var tint: Color = UiTokens.PAPER
var texture: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_action(library: ArtLibrary, catalog: Catalog, id: String, color: Color) -> void:
	action_id = id
	tint = color
	var course: Courses.Course = catalog.actions[id].course
	icon = course.icon if course else ""
	texture = library.texture("icon_cash") if id == "shift" else null
	queue_redraw()


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	var corner: Vector2 = (size - Vector2(side, side)) / 2.0
	var width: float = maxf(side * 0.065, 1.6)
	if texture:
		draw_texture_rect(texture, Rect2(corner, Vector2(side, side)), false, tint)
	elif icon:
		for stroke: Array in TraitIcon.MOTIFS[icon]:
			var points: PackedVector2Array = []
			for index: int in range(0, stroke.size(), 2):
				points.append(corner + Vector2(stroke[index], stroke[index + 1]) * side)
			draw_polyline(points, tint, width, true)
		for circle: Array in TraitIcon.CIRCLES.get(icon, []):
			draw_arc(corner + Vector2(circle[0], circle[1]) * side, circle[2] * side, 0, TAU, 24, tint, width, true)
	else:
		# 兩段圓弧共用上下兩個尖端，組成向右開口的月牙。
		var center: Vector2 = corner + Vector2(0.5, 0.5) * side
		var line: PackedVector2Array = []
		for step: int in 25:
			line.append(center + Vector2.from_angle(lerpf(-0.3 * PI, -1.7 * PI, step / 24.0)) * side * 0.36)
		var bite: Vector2 = Vector2(cos(0.3 * PI) * 0.36 + 0.09, 0.0) * side
		var reach: Vector2 = line[-1] - center - bite
		for step: int in 17:
			line.append(center + bite + reach.rotated(lerpf(0.0, TAU - 2.0 * reach.angle(), step / 16.0)))
		draw_polyline(line, tint, width, true)
