class_name ReportScreen
extends OutcomeScreen
## 週報，亮點優先：先說這週最值得記住的一件事，資金、疲勞與停課直接寫出數字，點開才看明細。
## 負債、破產與結束另外一條，每一頁都看得到。返回鍵只會回到重點，不能跳過週報。

var _summary: WeekSummary
var _growth: Array[AbilityGrowth] = []


func _setup() -> void:
	super()
	var report: WeekReport = _outlook.report
	_summary = _session.summary_of(report)
	_growth = _session.growth_of(report)
	(%TopBar as TopBar).show_place(context.art, "%s的週報" % _artist_name(), "icon_schedule", UiTokens.AMBER)
	%Standing.visible = _outlook.standing() != WeekOutlook.Standing.SAFE
	var tone: Color = UiTokens.AMBER_LIGHT if _outlook.standing() == WeekOutlook.Standing.ENDED else UiTokens.CORAL
	%StandingLabel.add_theme_color_override("font_color", tone)
	%StandingMark.color = tone
	%NextButton.text = "看結果" if _outlook.is_final else "安排第 %d 週" % (report.week + 1)
	%NextButton.pressed.connect(_when_ready.bind(_finish))
	%AbilityFact.text = "能力\n雷達圖"
	%MoneyFact.text = "資金\n%s" % UiTokens.money(report.cash_end)
	%FatigueFact.text = "疲勞\n%d → %d" % [report.fatigue_start, report.fatigue_end]
	%DaysFact.text = "改成休息\n%d 格" % report.interrupted.size()
	for entry: Array in [[%AbilityFact, %Abilities], [%MoneyFact, %Money], [%FatigueFact, %Fatigue], [%DaysFact, %Days]]:
		(entry[0] as Button).pressed.connect(_when_ready.bind(show_page.bind(entry[1])))
	_write_radar()
	for day: String in ScheduleWords.DAYS:
		var title: Label = _add_label(%FatigueDays, day, "CaptionLabel", UiTokens.MUTED)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrange()
	_show_highlight()
	_ready_at = 0
	%NextButton.grab_focus(true)


func show_page(page: Control) -> void:
	super(page)
	%Facts.visible = is_at_highlight()
	# 琥珀色的主要按鈕只有一顆，處理存檔時讓給「再存一次」。
	%NextButton.theme_type_variation = "Button" if %UnsavedPanel.visible else "PrimaryButton"
	_refocus()


func _main_button() -> Button:
	return %NextButton


## 設定可以在這個畫面切換大字模式，因此文字在每次重排時重寫。
func _arrange() -> void:
	super()
	%Rows.add_theme_constant_override("separation", 8 if _is_roomy() else 5)
	_write_standing()
	%Facts.add_theme_constant_override("separation", 10 if _is_roomy() else 2)
	for fact: Button in %Facts.get_children():
		fact.add_theme_font_size_override("font_size", UiTokens.SIZE_EMPHASIS if _is_roomy() else 24)
	_write_highlight()
	_write_abilities()
	_write_money()
	_write_fatigue()
	_write_days()


func _write_standing() -> void:
	var label: Label = %StandingLabel
	var room: float = get_viewport_rect().size.x - safe_area.get_theme_constant("margin_left") - safe_area.get_theme_constant("margin_right") - %Side.custom_minimum_size.x \
		- %StandingMark.custom_minimum_size.x - %Standing.get_theme_constant("separation")
	label.text = PhraseWrap.wrap(ReportWords.standing(_outlook, not _is_roomy()), label.get_theme_font("font"), label.get_theme_font_size("font_size"), room)


# ---- 重點

func _write_highlight() -> void:
	_clear(%Highlight)
	var is_roomy: bool = _is_roomy()
	var title: Label = _add_label(%Highlight, ReportWords.headline(_summary), "HeadingLabel")
	title.name = "HeadlineLabel"
	title.owner = self
	title.unique_name_in_owner = true
	title.add_theme_font_size_override("font_size", 60 if is_roomy else 40)
	var note: String = ReportWords.explain(_summary, _outlook)
	if note:
		_add_label(%Highlight, note, "EmphasisLabel")
	# 只有一項時把數字寫大，多項時逐項列出。
	var led: Array[AbilityGrowth] = _summary.highlights.slice(0, 2)
	var line: HBoxContainer = null
	for growth: AbilityGrowth in led:
		# 大字模式把兩項放在同一行。
		if line == null or is_roomy:
			line = _add_line(%Highlight)
		var name: String = "" if _summary.highlights.size() == 1 else Abilities.NAMES[growth.ability] + " "
		_add_label(line, "%s%d → %d" % [name, growth.before, growth.after], "HeadingLabel" if led.size() == 1 else "EmphasisLabel")
		_add_label(line, "+%d" % growth.gain(), "HeadingLabel" if led.size() == 1 else "EmphasisLabel", UiTokens.SUCCESS)
	var others: Array = _growth.filter(func(growth: AbilityGrowth) -> bool: return growth.gain() > 0 and not led.any(func(shown: AbilityGrowth) -> bool: return shown.ability == growth.ability))
	if others:
		_add_label(%Highlight, "　".join(others.map(func(growth: AbilityGrowth) -> String: return "%s +%d" % [Abilities.NAMES[growth.ability], growth.gain()])), "Label", UiTokens.SUCCESS)
	_write_discoveries(%Highlight)


func _write_discoveries(parent: Node) -> void:
	var found: Array[Traits.Trait] = _session.discoveries(_outlook.report.week)
	if found:
		_add_label(parent, "發現天賦：%s" % "、".join(found.map(func(each: Traits.Trait) -> String: return each.name)), "CaptionLabel", UiTokens.AMBER_LIGHT).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _artist_name() -> String:
	return _session.catalog.artists[_session.active_artist_id()].name


# ---- 明細

func _write_radar() -> void:
	var now: Dictionary[String, int] = _session.known_abilities(_session.active_artist_id())
	var shown: Array[RadarChart.Series] = [RadarChart.Series.create("現在", now, _accent)]
	if _summary.highlights:
		var before: Dictionary[String, int] = now.duplicate()
		for growth: AbilityGrowth in _growth:
			before[growth.ability] = growth.before
		shown.append(RadarChart.Series.create("上週", before, UiTokens.PAPER, true))
	(%Radar as RadarChart).setup(_session.catalog.abilities, shown)


func _write_abilities() -> void:
	_clear(%GrowthRows)
	var variation: String = "Label" if _is_roomy() else "CaptionLabel"
	var courses: Array[String] = []
	for growth: AbilityGrowth in _growth:
		var line: HBoxContainer = _add_line(%GrowthRows)
		_add_label(line, "%s %d → %d" % [Abilities.NAMES[growth.ability], growth.before, growth.after], variation)
		_add_label(line, "+%d" % growth.gain() if growth.gain() > 0 else "不足 1 點", variation, UiTokens.SUCCESS if growth.gain() > 0 else UiTokens.MUTED)
		if growth.is_promoted():
			_add_label(line, "%s 級" % growth.grade_after, variation, UiTokens.AMBER_LIGHT)
		courses.append_array(growth.unlocked.map(func(course: Courses.Course) -> String: return course.name))
	if courses:
		_add_label(%GrowthRows, "解鎖：%s" % "、".join(courses), "CaptionLabel", UiTokens.AMBER_LIGHT).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _growth.is_empty():
		_add_label(%GrowthRows, "這週沒有上到課", variation, UiTokens.MUTED)
	_write_discoveries(%GrowthRows)


func _write_money() -> void:
	_clear(%Money)
	var report: WeekReport = _outlook.report
	var variation: String = "EmphasisLabel" if _is_roomy() else "Label"
	for entry: Array in [["週初資金", UiTokens.money(report.cash_start), 0], ["打工收入", ScheduleWords.signed(report.income), report.income],
			["課程費用", ScheduleWords.signed(-report.action_cost), -report.action_cost], ["租金", ScheduleWords.signed(-report.rent), -report.rent], ["結餘", UiTokens.money(report.cash_end), mini(report.cash_end, 0)]]:
		var line: HBoxContainer = _add_line(%Money)
		_add_label(line, entry[0], variation).custom_minimum_size.x = 160.0
		var amount: Label = _add_label(line, entry[1], variation, UiTokens.CORAL if entry[2] < 0 else (UiTokens.SUCCESS if entry[2] > 0 else UiTokens.PAPER))
		amount.custom_minimum_size.x = 200.0
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _write_fatigue() -> void:
	_clear(%FatigueText)
	var report: WeekReport = _outlook.report
	(%FatigueChart as FatigueLine).show_report(_session.catalog, report, _accent, 0.0)
	%FatigueChart.custom_minimum_size.y = 90.0 if _is_roomy() else 50.0
	%FatigueText.add_theme_constant_override("separation", 2 if _is_roomy() else 0)
	var numbers: String = "開始 %d　最高 %d　週末 %d%s" % [report.fatigue_start, report.fatigue_peak, report.fatigue_end, "" if _outlook.is_final else "，下週由 %d 開始" % report.fatigue_end]
	_add_label(%FatigueText, numbers, "EmphasisLabel" if _is_roomy() else "Label")
	_add_label(%FatigueText, "%d 堂課因為累了，成長減少" % report.slowed.size() if report.slowed else "沒有課因為累了而減少成長", "CaptionLabel", UiTokens.AMBER_LIGHT if report.slowed else UiTokens.PAPER)
	_add_label(%FatigueText, "虛線：%d 起成長減少，%d 起強制休息" % [_session.catalog.tired_fatigue, _session.catalog.exhausted_fatigue], "CaptionLabel", UiTokens.MUTED)


## 每天做了什麼。不必點選，因此用文字而不是 21 顆按鈕，大字模式才放得下。停掉的格子以「×」與顏色標示。
func _write_days() -> void:
	_clear(%Days)
	var report: WeekReport = _outlook.report
	if _summary.stops:
		_add_label(%Days, "× 改成休息　%s" % "　".join(_summary.stops.map(ReportWords.stop)), "CaptionLabel", UiTokens.CORAL).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		_add_label(%Days, "每一格都照安排進行", "CaptionLabel", UiTokens.SUCCESS)
	var table: GridContainer = GridContainer.new()
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table.columns = 1 + WeekPlan.PERIODS
	table.add_theme_constant_override("h_separation", 24 if _is_roomy() else 14)
	table.add_theme_constant_override("v_separation", 4 if _is_roomy() else 0)
	%Days.add_child(table)
	for title: String in [""] + ScheduleWords.PERIODS:
		_add_label(table, title, "CaptionLabel", UiTokens.MUTED)
	var stopped: Array = report.interrupted.map(func(entry: LedgerEntry) -> int: return entry.slot)
	for day: int in WeekPlan.DAYS:
		_add_label(table, ScheduleWords.DAYS[day], "CaptionLabel", UiTokens.MUTED)
		for period: int in WeekPlan.PERIODS:
			var slot: int = day * WeekPlan.PERIODS + period
			var id: String = report.entries[slot].planned_id
			var is_stopped: bool = slot in stopped
			var color: Color = UiTokens.CORAL if is_stopped else (UiTokens.MUTED if id == Catalog.REST else UiTokens.PAPER)
			var cell: Label = _add_label(table, ("× " if is_stopped else "") + ScheduleWords.activity_name(_session.catalog, id), "CaptionLabel", color)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 大字模式另外放大 1.15 倍，因此仍不小於一般模式的說明文字。
	if not _is_roomy():
		for label: Label in table.get_children():
			label.add_theme_font_size_override("font_size", 20)


func _add_line(parent: Node) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 16 if _is_roomy() else 10)
	parent.add_child(line)
	return line


# ---- 離開

## 進入下一週，或看結果。已經離開週報階段時不再執行，因此連點只前進一週。
func _finish() -> void:
	if _session.close_report() == GameSession.Outcome.OK:
		restart_at(Routes.for_progress(_session))


func _on_back() -> void:
	if Time.get_ticks_msec() < _ready_at:
		return
	if is_at_highlight():
		modal.notice("週報還沒看完", "看完之後，按「%s」繼續。" % %NextButton.text)
	else:
		_show_highlight()
