class_name RadarChart
extends Control
## 六維能力的雷達圖。方向固定，由正上方開始順時針為 Abilities.IDS 的順序。
##
## 只接收已經知道的能力。沒有傳入的能力顯示「？」與虛線軸，不會畫成 0，也沒有任何座標。
## 刻度只看傳入的數值，因此不可能受到潛力或未揭露的能力影響。

enum Mode {
	AUTO,
	LOW, ## 外圈 500
	HIGH, ## 外圈 1000
}

const LOW_LIMIT: int = 500
const HIGH_LIMIT: int = Abilities.MAXIMUM
const RINGS: int = 5
const HIDDEN_TEXT: String = "？"
## 名稱與圖形的距離。
const GAP: float = 4.0
## 左右四個名稱最多往圖形內側靠多少，利用斜邊外側的空角，窄螢幕也有足夠大的圖。
const MAX_INSET: float = 50.0
const SAMPLE_WIDTH: float = 34.0


## 一組要畫出來的能力。
class Series extends RefCounted:
	var label: String
	## 只放已經知道的能力。
	var values: Dictionary[String, int] = {}
	var color: Color
	## 虛線加菱形，沒有填色。用於上週或比較對象，不只靠顏色分辨。
	var is_dashed: bool

	static func create(series_label: String, known: Dictionary[String, int], tint: Color, dashed: bool = false) -> Series:
		var result: Series = Series.new()
		result.label = series_label
		result.values = known
		result.color = tint
		result.is_dashed = dashed
		return result


var mode: Mode = Mode.AUTO
var series: Array[Series] = []

var _rules: Abilities
var _names: Dictionary[String, Label] = {}
var _limit_label: Label = _create_label("LimitLabel", "CaptionLabel")
var _legend: Array[Label] = []
## 由 _measure 依文字與空間決定。
var _center: Vector2
var _radius: float
var _inset: float


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ability: String in Abilities.IDS:
		_names[ability] = _create_label("Vertex_%s" % ability, "Label")
		_names[ability].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resized.connect(_place)


## 第一組的數值會寫在各個方向旁邊。
func setup(rules: Abilities, shown: Array[Series], scale_mode: Mode = Mode.AUTO) -> void:
	_rules = rules
	series = shown
	mode = scale_mode
	for label: Label in _legend:
		remove_child(label)
		label.queue_free()
	_legend.clear()
	if series.size() > 1:
		for each: Series in series:
			_legend.append(_create_label("Legend%d" % _legend.size(), "CaptionLabel"))
			_legend[-1].text = each.label
	_write()


func set_mode(scale_mode: Mode) -> void:
	mode = scale_mode
	_write()


## 外圈代表的能力值。所有比較中的資料共用同一個刻度。
func limit() -> int:
	return limit_for(series, mode)


static func limit_for(shown: Array[Series], scale_mode: Mode) -> int:
	return HIGH_LIMIT if scale_mode == Mode.HIGH or exceeds_low(shown) else LOW_LIMIT


## 有能力超過 500 時不能使用 500 的刻度，否則圖形會被截斷。
static func exceeds_low(shown: Array[Series]) -> bool:
	return shown.any(func(each: Series) -> bool: return each.values.values().any(func(value: int) -> bool: return value > LOW_LIMIT))


func center() -> Vector2:
	return _center


func radius() -> float:
	return _radius


## ratio 為 0 在圓心，1 在外圈。
func corner(ability: String, ratio: float = 1.0) -> Vector2:
	return center() + Vector2.UP.rotated(TAU * Abilities.IDS.find(ability) / Abilities.IDS.size()) * radius() * ratio


## 只有已知的能力才有座標。
func points_of(each: Series) -> Dictionary[String, Vector2]:
	var result: Dictionary[String, Vector2] = {}
	for ability: String in each.values:
		result[ability] = corner(ability, float(each.values[ability]) / limit())
	return result


## 只連接相鄰而且都已知的能力，回傳每一段的起點能力。
func edges_of(each: Series) -> Array[String]:
	return Abilities.IDS.filter(func(ability: String) -> bool: return each.values.has(ability) and each.values.has(_next(ability)))


## 六項都知道才填色，缺一項就沒有完整的形狀。
func is_filled(each: Series) -> bool:
	return not each.is_dashed and each.values.size() == Abilities.IDS.size()


func _next(ability: String) -> String:
	return Abilities.IDS[(Abilities.IDS.find(ability) + 1) % Abilities.IDS.size()]


func _is_known(ability: String) -> bool:
	return series.any(func(each: Series) -> bool: return each.values.has(ability))


func _create_label(node_name: String, variation: String) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _write() -> void:
	_limit_label.text = str(limit())
	_place()


## 上下兩個名稱寫成一行，圖形才夠大。寬度不夠讓三個名稱並排時改成兩行。
func _measure() -> void:
	for separator: String in [" ", "\n"]:
		var ends: Vector2 = Vector2.ZERO
		var sides: float = 0.0
		# 左右名稱超出頂點之外的寬度。
		var outside: float = 0.0
		for ability: String in Abilities.IDS:
			var label: Label = _names[ability]
			var is_end: bool = Abilities.IDS.find(ability) % 3 == 0
			label.text = StatMeter.ABILITY_NAMES[ability] + (separator if is_end else "\n") + _value_text(ability)
			if is_end:
				ends = ends.max(label.get_minimum_size())
			else:
				sides = maxf(sides, label.get_minimum_size().x)
				outside = maxf(outside, label.get_minimum_size().x - _inset_of(label, MAX_INSET))
		var top: float = _legend[0].get_minimum_size().y + GAP if not _legend.is_empty() else 0.0
		_radius = maxf(minf((size.y - top) / 2.0 - ends.y - GAP, (size.x / 2.0 - outside) / cos(PI / 6.0)), 0.0)
		_center = Vector2(size.x / 2.0, top + (size.y - top) / 2.0)
		# 左右的名稱不可碰到上下的名稱。
		_inset = clampf(_radius * cos(PI / 6.0) - ends.x / 2.0 - GAP, 0.0, MAX_INSET)
		if sides + ends.x / 2.0 + GAP <= size.x / 2.0:
			return


## 短的名稱少靠一點，看起來仍在頂點外側。
func _inset_of(label: Label, limit_inset: float) -> float:
	return minf(limit_inset, label.get_minimum_size().x * 0.6)


func _value_text(ability: String) -> String:
	if series.is_empty() or not series[0].values.has(ability):
		return HIDDEN_TEXT
	return "%d %s" % [series[0].values[ability], AbilityRules.grade_of(_rules, series[0].values[ability])]


func _place() -> void:
	_measure()
	for ability: String in Abilities.IDS:
		var label: Label = _names[ability]
		var tip: Vector2 = corner(ability)
		var side: float = signf(roundf(tip.x - center().x))
		label.size = label.get_minimum_size()
		# 內側的角剛好在斜邊外，不會壓到圖形。
		var inset: float = _inset_of(label, _inset) if side else 0.0
		var lift: float = GAP + inset * tan(PI / 6.0)
		label.position.x = tip.x - label.size.x / 2.0 if side == 0.0 else tip.x - inset if side > 0.0 else tip.x + inset - label.size.x
		label.position.y = tip.y - lift - label.size.y if tip.y < center().y else tip.y + lift
	_limit_label.size = _limit_label.get_minimum_size()
	_limit_label.position = corner(Abilities.IDS[0]) + Vector2(GAP * 2.0, _limit_label.size.y * 0.55)
	var left: float = (size.x - _legend.reduce(func(total: float, label: Label) -> float: return total + SAMPLE_WIDTH + GAP * 6.0 + label.get_minimum_size().x, 0.0)) / 2.0
	for label: Label in _legend:
		label.size = label.get_minimum_size()
		label.position = Vector2(left + SAMPLE_WIDTH + GAP * 2.0, 0)
		left += SAMPLE_WIDTH + GAP * 6.0 + label.size.x
	queue_redraw()


func _draw() -> void:
	if radius() <= 0.0:
		return
	_draw_stage()
	# 第一組畫在最上面，數值相同時不會被其他組的標記蓋住。
	for index: int in range(series.size() - 1, -1, -1):
		_draw_series(series[index])
	for index: int in _legend.size():
		var at: Vector2 = Vector2(_legend[index].position.x - GAP * 2.0 - SAMPLE_WIDTH, _legend[index].get_rect().get_center().y)
		_draw_edge(at, at + Vector2(SAMPLE_WIDTH, 0), series[index])
		_draw_point(at + Vector2(SAMPLE_WIDTH / 2.0, 0), series[index])


## 半透明的深色底、五層網格與六條軸線。外圈用金色，內圈用紙白。
func _draw_stage() -> void:
	var outer: PackedVector2Array = _ring(1.0)
	draw_colored_polygon(outer, Color(UiTokens.INK, 0.62))
	for index: int in Abilities.IDS.size():
		draw_primitive([center(), outer[index], outer[(index + 1) % outer.size()]],
			[Color(UiTokens.AMBER_LIGHT, 0.16), Color(UiTokens.AMBER_LIGHT, 0.0), Color(UiTokens.AMBER_LIGHT, 0.0)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for step: int in range(1, RINGS):
		draw_polyline(_closed(_ring(float(step) / RINGS)), Color(UiTokens.PAPER, 0.22), 1.5, true)
	draw_polyline(_closed(outer), Color(UiTokens.AMBER, 0.85), 2.5, true)
	for ability: String in Abilities.IDS:
		if _is_known(ability):
			draw_line(center(), corner(ability), Color(UiTokens.PAPER, 0.3), 1.5, true)
		else:
			draw_dashed_line(center(), corner(ability), Color(UiTokens.PAPER, 0.18), 1.5, 8.0, true, true)


func _draw_series(each: Series) -> void:
	var points: Dictionary[String, Vector2] = points_of(each)
	if is_filled(each):
		for ability: String in Abilities.IDS:
			draw_primitive([center(), points[ability], points[_next(ability)]],
				[Color(each.color, 0.18), Color(each.color, 0.5), Color(each.color, 0.5)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for ability: String in edges_of(each):
		_draw_edge(points[ability], points[_next(ability)], each)
	for ability: String in points:
		_draw_point(points[ability], each)


func _draw_edge(from: Vector2, to: Vector2, each: Series) -> void:
	if each.is_dashed:
		draw_dashed_line(from, to, each.color, 2.5, 9.0, true, true)
	else:
		draw_line(from, to, each.color, 4.0, true)


func _draw_point(at: Vector2, each: Series) -> void:
	if each.is_dashed:
		draw_colored_polygon([at + Vector2(0, -7), at + Vector2(7, 0), at + Vector2(0, 7), at + Vector2(-7, 0)], each.color)
	else:
		draw_circle(at, 7.0, UiTokens.PAPER, true, -1.0, true)
		draw_circle(at, 4.5, each.color, true, -1.0, true)


func _ring(ratio: float) -> PackedVector2Array:
	return PackedVector2Array(Abilities.IDS.map(func(ability: String) -> Vector2: return corner(ability, ratio)))


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	points.append(points[0])
	return points
