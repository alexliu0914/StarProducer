class_name StatMeter
extends VBoxContainer
## 能力值。以音量表的斜格呈現，格數代表大小，右側是實際數值。還沒揭露時為問號與空格。

const MAXIMUM: int = 1000
const CELLS: int = 14
const HIDDEN_TEXT: String = "？"
const ABILITY_NAMES: Dictionary[String, String] = {"sing": "歌藝", "act": "演技"}

var value: int = 0
var accent: Color = UiTokens.AMBER

var _name: Label = Label.new()
var _number: Label = Label.new()
var _cells: Control = Control.new()


func _init() -> void:
	add_theme_constant_override("separation", 6)
	var row: HBoxContainer = HBoxContainer.new()
	_name.theme_type_variation = "EmphasisLabel"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_number.theme_type_variation = "HeadingLabel"
	row.add_child(_name)
	row.add_child(_number)
	add_child(row)
	_cells.custom_minimum_size = Vector2(0, 28)
	_cells.draw.connect(_draw_cells)
	_cells.resized.connect(_cells.queue_redraw)
	add_child(_cells)


func setup(label: String, amount: int, color: Color) -> void:
	_name.text = label
	_number.text = HIDDEN_TEXT if amount == GameSession.UNKNOWN else str(amount)
	value = maxi(amount, 0)
	accent = color
	_cells.queue_redraw()


func _draw_cells() -> void:
	var pitch: float = _cells.size.x / CELLS
	var height: float = _cells.size.y
	var lean: float = height * 0.22
	var filled: int = ceili(CELLS * clampf(float(value) / MAXIMUM, 0.0, 1.0))
	for index: int in CELLS:
		var left: float = index * pitch
		var right: float = left + pitch - 4.0
		var color: Color = accent.lerp(UiTokens.PAPER, index / float(CELLS) * 0.5) if index < filled else Color(UiTokens.PAPER, 0.16)
		_cells.draw_colored_polygon([
			Vector2(left + lean, 0), Vector2(right, 0), Vector2(right - lean, height), Vector2(left, height),
		], color)
