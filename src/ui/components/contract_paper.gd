class_name ContractPaper
extends MarginContainer
## 合約紙張。右上角的印章標明這是畫面原型，內容不會生效。

const TEAR: float = 40.0

var _stamp: Label = Label.new()


func _init() -> void:
	for side: String in ["left", "top", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, {"left": 68, "right": 28}.get(side, 18))
	_stamp.text = "原型・不生效"
	_stamp.theme_type_variation = "SignLabel"
	_stamp.add_theme_color_override("font_color", UiTokens.DANGER)
	_stamp.top_level = false
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_border_width_all(4)
	frame.border_color = UiTokens.DANGER
	frame.set_corner_radius_all(6)
	frame.content_margin_left = 14
	frame.content_margin_right = 14
	_stamp.add_theme_stylebox_override("normal", frame)
	resized.connect(queue_redraw)


func _ready() -> void:
	# 印章不參與排版，直接蓋在紙張右上角。
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	layer.add_child(_stamp)
	layer.resized.connect(func() -> void:
		_stamp.size = _stamp.get_minimum_size()
		_stamp.pivot_offset = _stamp.size * 0.5
		_stamp.rotation = deg_to_rad(-9.0)
		_stamp.position = Vector2(layer.size.x - _stamp.size.x - 4.0, 14.0))


func _draw() -> void:
	Ticket.draw_on(self, Rect2(Vector2.ZERO, size), TEAR, UiTokens.PAPER, Color(UiTokens.INK, 0.35))
