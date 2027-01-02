extends Control
## 一個展示窗格：背景加上一位藝人的一種表情。單張顯示用一個，左右並排用兩個。
##
## 立繪與覆蓋圖由 expression_figure.gd 在一次繪製中混合，與正式的畫面驗收相同。切換只換覆蓋圖，沒有任何轉場。

const ExpressionFigure = preload("res://expression_figure.gd")

enum Framing { FULL, BUST, FACE }

## 名稱、人物定位點（畫面比例）與大小。全身的大小是人物高度占畫面高度的比例，其餘是臉部高度的比例。
## 全身與半身與正式畫面驗收（render.gd 的 full720 與 bust720）相同，因此看到的就是量過數值的畫面。
const VIEWS: Dictionary[Framing, Array] = {
	Framing.FULL: ["全身", Vector2(0.615, 0.825), 470.0 / 720.0],
	Framing.BUST: ["半身", Vector2(0.6137, 0.4391), 1620.6 / 720.0 * 0.0833],
	Framing.FACE: ["臉部放大", Vector2(0.62, 0.5), 0.6],
}

const FACE_WIDTH: float = 0.9

var framing: Framing = Framing.FULL
## 並排時人物放在窗格中央。
var centered: bool = false

var _canvas: Vector2
var _pivot: Vector2
var _face: Rect2
var _plain: ColorRect = ColorRect.new()
var _scene: TextureRect = TextureRect.new()
var _figure: ExpressionFigure = ExpressionFigure.new()


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_scene.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for node: Control in [_plain, _scene, _figure]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(node)
	resized.connect(place)


func set_background(texture: Texture2D, colour: Color) -> void:
	_scene.texture = texture
	_plain.color = colour


## 換人物或表情。patch 為 null 時只畫立繪，供對照使用。
func show_figure(person: Dictionary, body: Texture2D, patch: Texture2D) -> void:
	_canvas = person["canvas"]
	_pivot = person["pivot"]
	_face = person["face"]
	_figure.show_look(body, patch, person["patch"])
	place()


func place() -> void:
	if _canvas != Vector2.ZERO:
		_figure.figure_rect = figure_rect(framing, size, _canvas, _pivot, _face, centered)


## 立繪一個像素等於幾個畫面單位。
func scale_of_figure() -> float:
	return _figure.figure_rect.size.y / _canvas.y


## 臉部在這個窗格內的範圍，介面不可遮住。
func face_rect() -> Rect2:
	var figure: Rect2 = _figure.figure_rect
	return Rect2(figure.position + _face.position * figure.size, _face.size * figure.size)


## 與遊戲的 CharacterView.figure_rect() 相同的算法，以測試確認一致。
static func figure_rect(view: Framing, area: Vector2, canvas: Vector2, pivot: Vector2, face: Rect2, in_center: bool = false) -> Rect2:
	var anchor: Vector2 = VIEWS[view][1]
	if in_center:
		anchor.x = 0.5
	var height: float = area.y * VIEWS[view][2]
	var reference: Vector2 = pivot
	if view != Framing.FULL:
		height /= face.size.y
		reference = face.get_center()
	if view == Framing.FACE:
		# 窄窗格（例如 4:3 並排）以寬度為準，臉才不會超出去。遊戲沒有這種構圖。
		height = minf(height, area.x * FACE_WIDTH / face.size.x * canvas.y / canvas.x)
	var figure: Vector2 = Vector2(height * canvas.x / canvas.y, height)
	return Rect2(anchor * area - reference * figure, figure)
