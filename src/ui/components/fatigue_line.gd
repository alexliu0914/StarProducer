class_name FatigueLine
extends Control
## 整週疲勞的走勢，21 個點對齊上方的行程格。虛線為成長減少與強制休息的門檻，超過門檻的點放大。

var _entries: Array[LedgerEntry] = []
var _tired: int
var _exhausted: int
var _accent: Color
## 左側留給時段名稱的寬度，走勢才會和上方的格子對齊。
var _left: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## report 為 null 時只畫底色。
func show_report(catalog: Catalog, report: WeekReport, accent: Color, left: float) -> void:
	_left = left
	_entries.assign(report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.slot != LedgerEntry.NO_SLOT) if report else [])
	_tired = catalog.tired_fatigue
	_exhausted = catalog.exhausted_fatigue
	_accent = accent
	queue_redraw()


func _height(fatigue: int) -> float:
	return size.y - 4.0 - (size.y - 8.0) * fatigue / 100.0


func _draw() -> void:
	draw_rect(Rect2(_left, 0, size.x - _left, size.y), Color(UiTokens.INK, 0.6))
	if _entries.is_empty():
		return
	for limit: Array in [[_tired, UiTokens.AMBER], [_exhausted, UiTokens.DANGER.lightened(0.25)]]:
		draw_dashed_line(Vector2(_left, _height(limit[0])), Vector2(size.x, _height(limit[0])), Color(limit[1], 0.8), 1.5, 8.0)
	var line: PackedVector2Array = []
	for index: int in _entries.size():
		line.append(Vector2(_left + (size.x - _left) * (index + 0.5) / _entries.size(), _height(_entries[index].fatigue_after)))
	for index: int in line.size() - 1:
		draw_colored_polygon([line[index], line[index + 1], Vector2(line[index + 1].x, size.y), Vector2(line[index].x, size.y)], Color(_accent, 0.22))
	draw_polyline(line, UiTokens.PAPER, 2.5, true)
	for index: int in _entries.size():
		var fatigue: int = _entries[index].fatigue_after
		var color: Color = UiTokens.DANGER.lightened(0.25) if fatigue >= _exhausted else (UiTokens.AMBER if fatigue >= _tired else UiTokens.PAPER)
		draw_circle(line[index], 3.0 if fatigue < _tired else 5.0, color, true, -1, true)
