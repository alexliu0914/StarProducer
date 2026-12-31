class_name PreviewPanel
extends MarginContainer
## 執行前的預覽：資金、成長、疲勞、停課，以及負債、破產或最後一週的提示。只顯示傳入的查詢結果。
##
## 夠高時分成左右兩欄，較寬的螢幕才不會全部擠在左邊；大字模式改成一欄。

## 與人物之間多留的距離。螢幕比 16:9 寬時再多留一些，內容才不會都擠在人物旁邊。
const GAP: int = 28
const NARROW: float = 944.0
## 停課的原因到這個數量時，不寫疲勞會帶到下週，讓出原因的空間。
const MANY_STOPS: int = 3
## 左欄與右欄的寬度比例。
const MAIN_RATIO: float = 1.35

var _rows: VBoxContainer
var _columns: BoxContainer
var _main: VBoxContainer
var _side: VBoxContainer
var _fatigue: VBoxContainer
## 一直留在畫面上，不需要時隱藏，離開時才會跟著釋放。
var _chart: FatigueLine
var _notes: VBoxContainer
var _strip: HBoxContainer
var _mark: ColorRect
var _forecast: Label


## screen 讓提示可以用 %名稱 取得。
func setup(screen: Control) -> void:
	_rows = _box(self, 14)
	_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_columns = BoxContainer.new()
	_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(_columns)
	_main = _box(_columns, 6)
	_side = _box(_columns, 6)
	_main.size_flags_stretch_ratio = MAIN_RATIO
	_fatigue = _box(_side, 0)
	_chart = FatigueLine.new()
	_side.add_child(_chart)
	_notes = _box(_side, 6)
	_strip = HBoxContainer.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_theme_constant_override("separation", 12)
	_rows.add_child(_strip)
	_mark = ColorRect.new()
	_mark.custom_minimum_size.x = 6.0
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_mark)
	_forecast = _label(_strip, "", "EmphasisLabel")
	_forecast.name = "ForecastLabel"
	_forecast.owner = screen
	_forecast.unique_name_in_owner = true


## width 為這個區塊可以使用的寬度，用來在標點之後換行。
func show_week(session: GameSession, outlook: WeekOutlook, accent: Color, is_roomy: bool, width: float) -> void:
	add_theme_constant_override("margin_left", GAP + roundi(maxf(width - NARROW, 0.0) * 0.15) if is_roomy else 8)
	_rows.add_theme_constant_override("separation", 14 if is_roomy else 5)
	_columns.vertical = not is_roomy
	_columns.add_theme_constant_override("separation", 36 if is_roomy else 3)
	for column: VBoxContainer in [_main, _side, _notes]:
		column.add_theme_constant_override("separation", 6 if is_roomy else 3)
	for column: Node in [_main, _fatigue, _notes]:
		for old: Node in column.get_children():
			column.remove_child(old)
			old.queue_free()
	var summary: WeekSummary = session.summary_of(outlook.report)
	_write_money(outlook.report, is_roomy)
	var inside: float = width - get_theme_constant("margin_left")
	var main_width: float = (inside - _columns.get_theme_constant("separation")) * MAIN_RATIO / (MAIN_RATIO + 1.0) if is_roomy else inside
	_write_growth(session.growth_of(outlook.report), summary, outlook.is_final, is_roomy, main_width)
	_write_fatigue(session.catalog, outlook, accent, is_roomy, summary.stops.size() >= MANY_STOPS)
	_write_stops(summary, is_roomy)
	# 沒有內容時不占一段間距。
	_notes.visible = _notes.get_child_count() > 0
	var words: String = PreviewWords.forecast(outlook, not is_roomy)
	_strip.visible = not words.is_empty()
	var tone: Color = UiTokens.AMBER_LIGHT if outlook.standing() == WeekOutlook.Standing.ENDED else UiTokens.CORAL
	_mark.color = tone
	_forecast.add_theme_color_override("font_color", tone)
	var room: float = inside - _mark.custom_minimum_size.x - _strip.get_theme_constant("separation")
	_forecast.text = PhraseWrap.wrap(words, _forecast.get_theme_font("font"), _forecast.get_theme_font_size("font_size"), room)


func _write_money(report: WeekReport, is_roomy: bool) -> void:
	var line: HBoxContainer = _line(_main, 16)
	_label(line, "結算後資金", "Label", UiTokens.MUTED).size_flags_vertical = Control.SIZE_SHRINK_END
	_label(line, "%s 元" % UiTokens.money(report.cash_end), "HeadingLabel", UiTokens.CORAL if report.cash_end < 0 else UiTokens.PAPER).add_theme_font_size_override("font_size", 46 if is_roomy else 36)
	var change: int = report.cash_end - report.cash_start
	var tone: Color = UiTokens.PAPER if change == 0 else (UiTokens.CORAL if change < 0 else UiTokens.SUCCESS)
	_label(line, "這週 %s" % ScheduleWords.signed(change), "EmphasisLabel" if is_roomy else "Label", tone).size_flags_vertical = Control.SIZE_SHRINK_END
	_label(_main, "打工 %s　課程 %s　租金 %s" % [ScheduleWords.signed(report.income), ScheduleWords.signed(-report.action_cost), ScheduleWords.signed(-report.rent)], "Label" if is_roomy else "CaptionLabel", UiTokens.MUTED)


func _write_growth(growth: Array[AbilityGrowth], summary: WeekSummary, is_final: bool, is_roomy: bool, width: float) -> void:
	var kind: String = "EmphasisLabel" if is_roomy else "Label"
	var grown: Array[AbilityGrowth] = growth.filter(func(each: AbilityGrowth) -> bool: return each.gain() > 0)
	if grown.is_empty():
		var note: Label = _label(_main, PreviewWords.RESTING if summary.is_blank else ScheduleWords.no_growth(summary, is_final), kind)
		note.text = PhraseWrap.wrap(note.text, note.get_theme_font("font"), note.get_theme_font_size("font_size"), width)
		return
	var grid: GridContainer = GridContainer.new()
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 夠高時一項一行，數字上下對齊。大字模式的高度不夠，改成兩欄。
	grid.columns = 1 if is_roomy else 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 0)
	_main.add_child(grid)
	for each: AbilityGrowth in grown:
		var line: HBoxContainer = _line(grid, 10 if is_roomy else 6)
		_label(line, "%s %d → %d" % [Abilities.NAMES[each.ability], each.before, each.after], kind)
		_label(line, "+%d" % each.gain(), kind, UiTokens.SUCCESS)
		if each.is_promoted():
			_label(line, "%s 級" % each.grade_after, kind, UiTokens.AMBER_LIGHT)


## 最後一週沒有下一週，不說疲勞會帶到下週。
func _write_fatigue(catalog: Catalog, outlook: WeekOutlook, accent: Color, is_roomy: bool, is_crowded: bool) -> void:
	var report: WeekReport = outlook.report
	var tone: Color = UiTokens.CORAL if report.fatigue_peak >= catalog.exhausted_fatigue else (UiTokens.AMBER_LIGHT if report.fatigue_peak >= catalog.tired_fatigue else UiTokens.PAPER)
	var numbers: String = "疲勞　最高 %d　週末 %d" % [report.fatigue_peak, report.fatigue_end]
	_label(_fatigue, numbers if is_roomy or outlook.is_final else numbers + "，帶到下週", "Label", tone)
	_chart.visible = is_roomy
	if is_roomy:
		_chart.custom_minimum_size.y = 84.0
		_chart.show_report(catalog, report, accent, 0.0)
		if not outlook.is_final and not is_crowded:
			_label(_notes, "週末的疲勞會帶到下週", "CaptionLabel", UiTokens.MUTED)


func _write_stops(summary: WeekSummary, is_roomy: bool) -> void:
	if summary.stops:
		# 一欄較窄時每個原因一行。原因與格數之間不換行，否則會只剩「格」一個字。
		_label(_notes, ("會改成休息\n%s" % "\n".join(summary.stops.map(ReportWords.stop)) if is_roomy else "會改成休息　%s" % "　".join(summary.stops.map(ReportWords.stop))).replace(" ", "\u00a0"), "Label", UiTokens.CORAL).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif not summary.is_blank:
		_label(_notes, "每一格都會照安排進行", "Label", UiTokens.SUCCESS)


func _box(parent: Node, separation: int) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _line(parent: Node, separation: int) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", separation)
	parent.add_child(line)
	return line


func _label(parent: Node, text: String, kind: String, color: Color = UiTokens.PAPER) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = kind
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
