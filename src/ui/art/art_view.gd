class_name ArtView
extends Control
## 以等比例填滿畫面的背景。超出的部分依焦點裁切，永遠不拉伸。

@export var asset_id: String:
	set(value):
		asset_id = value
		_refresh()
## 疊在圖片上的顏色，用來壓暗或染上地點的氣氛。
@export var tint: Color = Color.TRANSPARENT:
	set(value):
		tint = value
		queue_redraw()

var library: ArtLibrary:
	set(value):
		library = value
		_refresh()

var _texture: Texture2D
## 交叉淡化時逐漸消失的前一張，結束後立即釋放。
var _previous: Texture2D
var _previous_id: String
var _previous_alpha: float = 0.0:
	set(value):
		_previous_alpha = value
		queue_redraw()
var _blend: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)


## 換成另一張背景，前一張在 seconds 秒內淡出。
func crossfade_to(id: String, seconds: float) -> void:
	if id == asset_id:
		return
	if _blend:
		_blend.kill()
	_previous = _texture if seconds > 0.0 else null
	_previous_id = asset_id
	asset_id = id
	if _previous == null:
		return
	_previous_alpha = 1.0
	_blend = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_blend.tween_property(self, "_previous_alpha", 0.0, seconds)
	_blend.tween_callback(func() -> void: _previous = null)


## 圖片在這個元件內的範圍，通常比元件大。
func image_rect() -> Rect2:
	var asset: ArtAsset = _asset()
	return cover(_image_size(), size, asset.focus if asset else Vector2(0.5, 0.5))


## 把圖片上的比例座標換算成元件座標，供地圖標記與人物站位使用。
func to_view(image_point: Vector2) -> Vector2:
	var rect: Rect2 = image_rect()
	return rect.position + image_point * rect.size


## 等比例放大到填滿 view，並讓焦點盡量靠近畫面中央。
static func cover(image: Vector2, view: Vector2, focus: Vector2) -> Rect2:
	if image.x <= 0.0 or image.y <= 0.0:
		return Rect2(Vector2.ZERO, view)
	var scaled: Vector2 = image * maxf(view.x / image.x, view.y / image.y)
	var offset: Vector2 = (view * 0.5 - scaled * focus).clamp(view - scaled, Vector2.ZERO)
	return Rect2(offset, scaled)


func _asset() -> ArtAsset:
	return library.assets.get(asset_id) if library else null


func _image_size() -> Vector2:
	var asset: ArtAsset = _asset()
	if _texture:
		return _texture.get_size()
	return asset.size if asset else size


func _refresh() -> void:
	_texture = library.texture(asset_id) if library and asset_id else null
	queue_redraw()


func _draw() -> void:
	if _texture:
		draw_texture_rect(_texture, image_rect(), false)
	else:
		# 沒有任何圖片時仍要看得清楚介面。
		draw_polygon(
			[Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)],
			[UiTokens.INK, UiTokens.INK, UiTokens.DUSK, UiTokens.DUSK])
	if _previous:
		draw_texture_rect(_previous, cover(_previous.get_size(), size, library.assets[_previous_id].focus), false, Color(1, 1, 1, _previous_alpha))
	if tint.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), tint)
