class_name WeekBoard
extends GridContainer
## 一週 7 天 × 早午晚，共 21 格。只顯示傳入的查詢結果，點了哪一格由畫面決定要做什麼。

signal slot_pressed(slot: int)

const GAP: int = 5

var cells: Array[ActivityTile] = []

var _periods: Array[Label] = []


func _init() -> void:
	columns = 1 + WeekPlan.DAYS
	add_theme_constant_override("h_separation", GAP)
	add_theme_constant_override("v_separation", GAP)


func setup() -> void:
	add_child(title(""))
	for day: String in ScheduleWords.DAYS:
		add_child(title(day))
	cells.resize(WeekPlan.SLOT_COUNT)
	for period: int in WeekPlan.PERIODS:
		var label: Label = title(ScheduleWords.PERIODS[period])
		_periods.append(label)
		add_child(label)
		for day: int in WeekPlan.DAYS:
			var slot: int = day * WeekPlan.PERIODS + period
			var cell: ActivityTile = ActivityTile.new()
			cell.name = "Slot%d" % slot
			cell.pressed.connect(slot_pressed.emit.bind(slot))
			add_child(cell)
			cells[slot] = cell


func set_label_width(width: float) -> void:
	for label: Label in _periods:
		label.custom_minimum_size.x = width


## report 為 null 代表行程含有不能執行的安排，此時仍原樣畫出 21 格，並依 problems 標示。
## brush 為連續填入中的活動，已經是同一項的格子會標示為選取。
func show_week(library: ArtLibrary, catalog: Catalog, plan: WeekPlan, report: WeekReport, problems: Array[PlanProblem], accent: Color, brush: String = "") -> void:
	var illegal: Array = problems.map(func(problem: PlanProblem) -> int: return problem.slot)
	var stopped: Array = _slots_of(report.interrupted) if report else []
	var slowed: Array = _slots_of(report.slowed) if report else []
	for slot: int in cells.size():
		var id: String = plan.action_at(slot)
		var action: Catalog.Action = catalog.actions.get(id)
		var is_trouble: bool = slot in illegal or slot in stopped
		var tint: Color = tint_of(action, accent)
		var edge: ActivityTile.Edge = ActivityTile.Edge.QUIET if id == Catalog.REST else ActivityTile.Edge.NORMAL
		if is_trouble:
			tint = UiTokens.MUTED
			edge = ActivityTile.Edge.TROUBLE
		elif id == brush:
			edge = ActivityTile.Edge.CHOSEN
		var note: String = "不能執行" if slot in illegal else ("改休息" if slot in stopped else ("成長減少" if slot in slowed else ""))
		var cell: ActivityTile = cells[slot]
		cell.paint(tint, edge)
		cell.write(ScheduleWords.activity_name(catalog, id), note, UiTokens.CORAL if is_trouble else UiTokens.AMBER_LIGHT)
		cell.icon_view.show_action(library, action, UiTokens.MUTED if id == Catalog.REST or is_trouble else UiTokens.PAPER)
		# 名稱要分兩行又有說明時放不下圖示。
		cell.icon_view.visible = note.is_empty() or catalog.name_of(id).length() <= 4


## 顏色只有三種意思：上課是人物的代表色，其他活動是琥珀，休息是灰。
static func tint_of(action: Catalog.Action, accent: Color) -> Color:
	if action == null or action.id == Catalog.REST:
		return UiTokens.MUTED
	return accent if action.course else UiTokens.AMBER


static func _slots_of(entries: Array[LedgerEntry]) -> Array:
	return entries.map(func(entry: LedgerEntry) -> int: return entry.slot)


static func title(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = "CaptionLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", UiTokens.PAPER)
	return label
