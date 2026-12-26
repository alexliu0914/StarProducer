class_name CharacterView
extends Control
## 人物立繪。由服裝與表情圖層疊成，依腳底或臉部定位，因此換圖不必調整畫面。

enum Framing {
	FULL, ## anchor 為腳底位置，zoom 為全身高度占畫面高度的比例
	BUST, ## anchor 為臉部中心，zoom 為臉部高度占畫面高度的比例
}

@export var framing: Framing = Framing.FULL
## 畫面比例座標。
@export var anchor: Vector2 = Vector2(0.65, 0.9)
@export var zoom: float = 0.8

var library: ArtLibrary
var character_id: String
var outfit: String = ArtLibrary.DEFAULT_OUTFIT
var expression: String = ArtLibrary.DEFAULT_EXPRESSION


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)


func show_character(id: String, new_expression: String = ArtLibrary.DEFAULT_EXPRESSION) -> void:
	character_id = id
	expression = new_expression
	queue_redraw()


func figure_rect() -> Rect2:
	var asset: ArtAsset = _body()
	if asset == null:
		return Rect2()
	var ratio: float = asset.size.x / asset.size.y
	var height: float = size.y * zoom
	var reference: Vector2 = asset.pivot
	if framing == Framing.BUST:
		height /= asset.face.size.y
		reference = asset.face.get_center()
	var figure: Vector2 = Vector2(height * ratio, height)
	return Rect2(anchor * size - reference * figure, figure)


## 臉部在這個元件內的範圍，介面不可遮住。
func face_rect() -> Rect2:
	var asset: ArtAsset = _body()
	if asset == null:
		return Rect2()
	var figure: Rect2 = figure_rect()
	return Rect2(figure.position + asset.face.position * figure.size, asset.face.size * figure.size)


func _body() -> ArtAsset:
	if library == null or not character_id:
		return null
	return library.assets.get(library.character_layers(character_id, outfit, expression)[0])


func _draw() -> void:
	if _body() == null:
		return
	var rect: Rect2 = figure_rect()
	var drawn: bool = false
	for layer: String in library.character_layers(character_id, outfit, expression):
		var texture: Texture2D = library.texture(layer)
		if texture:
			draw_texture_rect(texture, rect, false)
			drawn = true
	if not drawn:
		_draw_silhouette(rect)


## 完全沒有圖片時的剪影，維持相同的站位與高度。
func _draw_silhouette(rect: Rect2) -> void:
	var face: Rect2 = face_rect()
	var color: Color = UiTokens.DUSK
	draw_circle(face.get_center(), face.size.y * 0.6, color)
	var shoulder: float = rect.size.x * 0.16
	var center: float = face.get_center().x
	var top: float = face.end.y + face.size.y * 0.2
	draw_colored_polygon([
		Vector2(center - shoulder, top), Vector2(center + shoulder, top),
		Vector2(center + shoulder * 0.8, rect.position.y + rect.size.y * 0.96),
		Vector2(center - shoulder * 0.8, rect.position.y + rect.size.y * 0.96),
	], color)
