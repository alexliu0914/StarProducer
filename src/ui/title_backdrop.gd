class_name TitleBackdrop
extends Control
## 原創夜景剪影：潮川市天際線、高架捷運與唱片行樓上的工作室。

const SKY_TOP: Color = Color("#10162a")
const SKY_BOTTOM: Color = Color("#2b3763")
const FAR_BUILDING: Color = Color("#222c50")
const NEAR_BUILDING: Color = Color("#161d38")
const RAIL: Color = Color("#0c1122")
const WARM_LIGHT: Color = Color("#f2a93b")
const PALE_LIGHT: Color = Color("#f6f0e4")

## 建築高度，單位為畫面高度的千分比。
const FAR_HEIGHTS: Array[int] = [360, 440, 300, 500, 410, 330, 470, 380, 540, 350, 430, 310]
const NEAR_HEIGHTS: Array[int] = [240, 180, 290, 210, 330, 190, 260, 220]
const STARS: Array[Vector2] = [
	Vector2(0.06, 0.10), Vector2(0.17, 0.05), Vector2(0.29, 0.13), Vector2(0.41, 0.06),
	Vector2(0.52, 0.15), Vector2(0.63, 0.07), Vector2(0.74, 0.12), Vector2(0.94, 0.09),
]


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	_draw_sky()
	_draw_skyline(FAR_HEIGHTS, FAR_BUILDING, 5)
	_draw_train()
	_draw_skyline(NEAR_HEIGHTS, NEAR_BUILDING, 3)
	_draw_studio()


func _draw_sky() -> void:
	draw_polygon(
		[Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)],
		[SKY_TOP, SKY_TOP, SKY_BOTTOM, SKY_BOTTOM]
	)
	for star: Vector2 in STARS:
		draw_circle(star * size, 2.0, PALE_LIGHT)


func _draw_skyline(heights: Array[int], color: Color, lit_every: int) -> void:
	var width: float = size.x / heights.size()
	for index: int in heights.size():
		var height: float = size.y * heights[index] / 1000.0
		var origin: Vector2 = Vector2(index * width, size.y - height)
		draw_rect(Rect2(origin, Vector2(width - 6.0, height)), color)
		_draw_windows(origin, width, height, index, lit_every)


func _draw_windows(origin: Vector2, width: float, height: float, seed_index: int, lit_every: int) -> void:
	var columns: int = int((width - 30.0) / 24.0)
	var rows: int = int((height - 20.0) / 34.0)
	for row: int in rows:
		for column: int in columns:
			# 固定的雜湊式讓亮燈位置看似零散，但每次重繪都相同。
			if (row * 7 + column * 11 + seed_index * 5) % (lit_every * 3) != 0:
				continue
			var corner: Vector2 = origin + Vector2(16.0 + column * 24.0, 18.0 + row * 34.0)
			draw_rect(Rect2(corner, Vector2(10, 14)), Color(WARM_LIGHT, 0.45))


func _draw_train() -> void:
	var rail_y: float = size.y * 0.70
	draw_rect(Rect2(0, rail_y, size.x, 10), RAIL)
	for pillar: int in range(0, int(size.x), 220):
		draw_rect(Rect2(pillar + 60, rail_y, 16, size.y - rail_y), RAIL)
	for car: int in 3:
		var origin: Vector2 = Vector2(size.x * 0.30 + car * 126.0, rail_y - 34.0)
		draw_rect(Rect2(origin, Vector2(120, 32)), PALE_LIGHT.darkened(0.35))
		for window: int in 5:
			draw_rect(Rect2(origin + Vector2(10 + window * 21, 7), Vector2(14, 12)), WARM_LIGHT)


func _draw_studio() -> void:
	var building: Rect2 = Rect2(size.x * 0.05, size.y * 0.76, 300, size.y * 0.24)
	draw_rect(building, RAIL)
	draw_rect(Rect2(building.position + Vector2(24, 20), Vector2(110, 48)), WARM_LIGHT)
	draw_rect(Rect2(building.position + Vector2(76, 20), Vector2(5, 48)), RAIL)
	var record_center: Vector2 = building.position + Vector2(216, 46)
	draw_circle(record_center, 32, NEAR_BUILDING.lightened(0.12))
	draw_arc(record_center, 22, 0, TAU, 40, FAR_BUILDING.lightened(0.25), 2.0, true)
	draw_circle(record_center, 10, WARM_LIGHT)
