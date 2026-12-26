class_name PortraitView
extends Control
## 圓形頭像。沒有圖片時畫成單色圓形。

const STEPS: int = 48

var _texture: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(library: ArtLibrary, artist_id: String) -> void:
	_texture = library.texture(ArtLibrary.portrait_id(artist_id)) if artist_id else null
	queue_redraw()


func _draw() -> void:
	var radius: float = minf(size.x, size.y) * 0.5
	var center: Vector2 = size * 0.5
	if _texture:
		var points: PackedVector2Array = []
		var uvs: PackedVector2Array = []
		for step: int in STEPS:
			var direction: Vector2 = Vector2.from_angle(TAU * step / STEPS)
			points.append(center + direction * radius)
			uvs.append(Vector2(0.5, 0.5) + direction * 0.5)
		draw_colored_polygon(points, Color.WHITE, uvs, _texture)
	else:
		draw_circle(center, radius, UiTokens.PAPER_SHADE, true, -1, true)
	draw_arc(center, radius - 1.5, 0, TAU, STEPS, UiTokens.INK, 3.0, true)
