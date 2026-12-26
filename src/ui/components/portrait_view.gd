class_name PortraitView
extends Control
## 圓形頭像。頭像交付前，由全身立繪裁出臉部。兩者都沒有，或還不知道是誰時，畫成問號。

const STEPS: int = 48
## 由全身立繪裁切時，臉部高度占頭像高度的比例，以及臉部中心在頭像中的高度。
const FACE_SHARE: float = 0.52
const FACE_CENTER: float = 0.5

var _texture: Texture2D
## 要顯示的範圍，以圖片比例表示。
var _region: Rect2 = Rect2(0, 0, 1, 1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(library: ArtLibrary, artist_id: String) -> void:
	_texture = null
	if artist_id:
		_region = Rect2(0, 0, 1, 1)
		_texture = library.texture(ArtLibrary.portrait_id(artist_id))
		if _texture == null:
			_use_body(library, ArtLibrary.body_id(artist_id, ArtLibrary.DEFAULT_OUTFIT))
	queue_redraw()


func _use_body(library: ArtLibrary, body: String) -> void:
	_texture = library.texture(body)
	var asset: ArtAsset = library.assets[body]
	var height: float = asset.face.size.y / FACE_SHARE
	var side: Vector2 = Vector2(height * asset.size.y / asset.size.x, height)
	_region = Rect2(asset.face.get_center() - side * Vector2(0.5, FACE_CENTER), side)


func _draw() -> void:
	var radius: float = minf(size.x, size.y) * 0.5
	var center: Vector2 = size * 0.5
	draw_circle(center, radius, UiTokens.DUSK if _texture else UiTokens.PAPER_SHADE, true, -1, true)
	if _texture:
		var points: PackedVector2Array = []
		var uvs: PackedVector2Array = []
		for step: int in STEPS:
			var direction: Vector2 = Vector2.from_angle(TAU * step / STEPS)
			points.append(center + direction * radius)
			uvs.append(_region.get_center() + direction * 0.5 * _region.size)
		draw_colored_polygon(points, Color.WHITE, uvs, _texture)
	else:
		var font: Font = get_theme_font("font", "SignLabel")
		var font_size: int = int(radius)
		var width: float = font.get_string_size("？", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, center + Vector2(-width * 0.5, font_size * 0.36), "？", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiTokens.INK)
	draw_arc(center, radius - 1.5, 0, TAU, STEPS, UiTokens.INK, 3.0, true)
