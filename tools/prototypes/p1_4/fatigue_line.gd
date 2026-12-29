extends Control
## 整週疲勞的走勢，21 個點對齊上方的行程格。虛線為成長減半與強制休息的門檻。

var entries: Array[LedgerEntry] = []
var tired: int
var exhausted: int
var accent: Color


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(catalog: Catalog, week: Array[LedgerEntry], color: Color) -> void:
	entries = week.filter(func(entry: LedgerEntry) -> bool: return entry.slot != LedgerEntry.NO_SLOT)
	tired = catalog.tired_fatigue
	exhausted = catalog.exhausted_fatigue
	accent = color


func _at(index: int, fatigue: int) -> Vector2:
	return Vector2(size.x * (index + 0.5) / entries.size(), size.y - 3.0 - (size.y - 6.0) * fatigue / 100.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiTokens.INK, 0.55))
	for limit: Array in [[tired, UiTokens.AMBER], [exhausted, UiTokens.CORAL]]:
		var y: float = _at(0, limit[0]).y
		draw_dashed_line(Vector2(0, y), Vector2(size.x, y), Color(limit[1], 0.75), 1.5, 8.0)
	var line: PackedVector2Array = []
	for index: int in entries.size():
		line.append(_at(index, entries[index].fatigue_after))
	var area: PackedVector2Array = line.duplicate()
	area.append(Vector2(line[-1].x, size.y))
	area.append(Vector2(line[0].x, size.y))
	for index: int in line.size() - 1:
		draw_colored_polygon([line[index], line[index + 1], Vector2(line[index + 1].x, size.y), Vector2(line[index].x, size.y)], Color(accent, 0.25))
	draw_polyline(line, UiTokens.PAPER, 2.5, true)
	for index: int in entries.size():
		draw_circle(line[index], 3.5, UiTokens.AMBER if entries[index].fatigue_after >= tired else UiTokens.PAPER, true, -1, true)
