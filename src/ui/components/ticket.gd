class_name Ticket
extends RefCounted
## 票根外形：紙張兩端有半圓缺口，沿撕線有虛線。存檔與合約共用。

const NOTCH: float = 15.0
const ARC_STEPS: int = 10


## tear 為撕線到左緣的距離。
static func draw_on(canvas: CanvasItem, rect: Rect2, tear: float, paper: Color, line: Color) -> void:
	var points: PackedVector2Array = _outline(rect, tear)
	canvas.draw_colored_polygon(points, paper)
	points.append(points[0])
	canvas.draw_polyline(points, paper, 1.5, true)
	var x: float = rect.position.x + tear
	canvas.draw_dashed_line(Vector2(x, rect.position.y + NOTCH + 8), Vector2(x, rect.end.y - NOTCH - 8), line, 3.0, 10.0)


static func _outline(rect: Rect2, tear: float) -> PackedVector2Array:
	var x: float = rect.position.x + tear
	var points: PackedVector2Array = [rect.position]
	_notch(points, Vector2(x, rect.position.y), PI, 0.0)
	points.append(Vector2(rect.end.x, rect.position.y))
	points.append(rect.end)
	_notch(points, Vector2(x, rect.end.y), TAU, PI)
	points.append(Vector2(rect.position.x, rect.end.y))
	return points


static func _notch(points: PackedVector2Array, center: Vector2, from: float, to: float) -> void:
	for step: int in ARC_STEPS + 1:
		var angle: float = lerpf(from, to, step / float(ARC_STEPS))
		points.append(center + Vector2(cos(angle), sin(angle)) * NOTCH)
