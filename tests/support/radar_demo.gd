class_name RadarDemo
extends Control
## 雷達圖的元件測試畫面，只供測試與截圖，遊戲中沒有這個畫面。成長的數字是測試資料。

var charts: Array[RadarChart] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = load("res://assets/theme.tres")
	var background: ColorRect = ColorRect.new()
	background.color = UiTokens.NIGHT
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, UiTokens.EDGE_X)
	row.add_theme_constant_override("separation", 40)
	add_child(row)
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	var session: GameSession = GameSession.new_game(catalog, 42)
	var mu: Dictionary[String, int] = StateAccess.potential(session.state, "mu").start
	var yuan: Dictionary[String, int] = StateAccess.potential(session.state, "yuan").start
	var grown: Dictionary[String, int] = mu.duplicate()
	for ability: String in ["sing", "dance", "create"]:
		grown[ability] += {"sing": 48, "dance": 72, "create": 36}[ability]
	_add(row, catalog.abilities, "元件測試：兩人比較", [
		RadarChart.Series.create("江沐禾", mu, UiTokens.TEAL), RadarChart.Series.create("許知遠", yuan, UiTokens.CORAL, true)])
	_add(row, catalog.abilities, "元件測試：上週與本週", [
		RadarChart.Series.create("本週", grown, UiTokens.TEAL), RadarChart.Series.create("上週", mu, UiTokens.PAPER, true)])


func _add(row: Control, rules: Abilities, title: String, shown: Array[RadarChart.Series]) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var label: Label = Label.new()
	label.text = title
	label.theme_type_variation = "HeadingLabel"
	column.add_child(label)
	var chart: RadarChart = RadarChart.new()
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(chart)
	chart.setup(rules, shown)
	charts.append(chart)
