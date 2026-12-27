class_name StatMeter
extends VBoxContainer
## 能力值。以音量表的斜格呈現，格數代表大小，右側是實際數值。還沒揭露時為問號與空格。

const CELLS: int = 14
const HIDDEN_TEXT: String = "？"
const ABILITY_NAMES: Dictionary[String, String] = {
	"sing": "歌藝", "act": "演技", "dance": "舞藝", "charm": "魅力", "speech": "口才", "create": "創作",
}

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


## 六項並列時使用較矮的樣式。
func make_compact() -> void:
	add_theme_constant_override("separation", 2)
	_number.theme_type_variation = "EmphasisLabel"
	_cells.custom_minimum_size = Vector2(0, 14)


func setup(label: String, amount: int, color: Color) -> void:
	_name.text = label
	_number.text = HIDDEN_TEXT if amount == GameSession.UNKNOWN else str(amount)
	value = maxi(amount, 0)
	accent = color
	_cells.queue_redraw()


## 第 index 格的四個角。格子很窄時斜度與間隔一起縮小，否則左右兩邊會交叉而畫不出來。
static func cell(index: int, area: Vector2) -> PackedVector2Array:
	var pitch: float = area.x / CELLS
	var lean: float = minf(area.y * 0.22, pitch * 0.25)
	var left: float = index * pitch
	var right: float = left + pitch - minf(4.0, pitch * 0.35)
	return [Vector2(left + lean, 0), Vector2(right, 0), Vector2(right - lean, area.y), Vector2(left, area.y)]


func _draw_cells() -> void:
	var filled: int = ceili(CELLS * clampf(float(value) / Abilities.MAXIMUM, 0.0, 1.0))
	for index: int in CELLS:
		var color: Color = accent.lerp(UiTokens.PAPER, index / float(CELLS) * 0.5) if index < filled else Color(UiTokens.PAPER, 0.16)
		_cells.draw_colored_polygon(cell(index, _cells.size), color)
