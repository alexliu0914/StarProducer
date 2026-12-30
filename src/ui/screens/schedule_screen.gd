class_name ScheduleScreen
extends GameScreen
## 本週行程：左側是人物，右側是 21 格。點一格選活動，或以連續填入一次排好幾格。
## 選活動與 21 格在同一個畫面切換，人物不動也沒有轉場。
##
## 修改一律經過 SlotTrial，數字一律來自 GameSession 的查詢。排好的行程由外殼在離開畫面、進入背景與關閉時保存。
## 執行這一週還沒有開放。行程含有不能執行的安排時仍會原樣顯示，一次修正的按鈕等 SAVE-005C 完成後加在訊息那一列。

## 還沒有選擇任何活動。
const NOTHING: String = ""
## 高度不到這個值時，例如大字模式，收起疲勞走勢並縮短文字。
const FULL_HEIGHT: float = 700.0

var _session: GameSession
var _accent: Color
## 正在為哪一格選活動。不是在選活動時為 NO_SLOT。
var _slot: int = LedgerEntry.NO_SLOT
## 連續填入中的活動。不在連續填入時為 NOTHING。
var _brush: String = NOTHING
## 正在選連續填入要用的活動。
var _is_picking_brush: bool = false
## 選活動時目前看的那一項。
var _choice: String = NOTHING
## 連續填入最近一次的結果。
var _reply: String = ""
var _reply_color: Color = UiTokens.PAPER
## 切換區塊之後，在這個時刻之前不接受操作，連點的第二下才不會落在剛出現的按鈕上。
var _ready_at: int = 0


func _setup() -> void:
	_session = context.service.session
	var artist_id: String = _session.active_artist_id()
	_accent = context.world.location_of(artist_id).accent
	(%Character as CharacterView).show_character(artist_id, "smile")
	setup_top_bar(%TopBar)
	%NameLabel.text = _session.catalog.artists[artist_id].name
	_fit_person()
	%Character.resized.connect(_fit_person)
	var label_width: float = _label_width()
	(%Board as WeekBoard).setup(label_width)
	%Board.slot_pressed.connect(_on_slot_pressed)
	(%Picker as ActivityPicker).setup(_session.catalog, _other_activities(), label_width)
	%Picker.picked.connect(_look_at)
	for ability: String in Abilities.IDS:
		var label: Label = Label.new()
		label.name = ability
		label.theme_type_variation = "CaptionLabel"
		# 寬度固定，數字變長時右邊的格子才不會跟著移動。
		label.custom_minimum_size.x = 105.0 if _is_roomy() else 44.0
		%Lessons.add_child(label)
	%Lessons.columns = 2 if _is_roomy() else 3
	%FatigueChart.visible = _is_roomy()
	if not _is_roomy():
		_tighten()
	for entry: Array in [[%FillButton, _pick_brush], [%ChangeButton, _pick_brush], [%StopButton, _stop_filling], [%ConfirmButton, _confirm]]:
		(entry[0] as Button).pressed.connect(_when_ready.bind(entry[1]))
	_show_board()
	_ready_at = 0


## 大字模式的高度剛好放得下 21 格，因此縮小間距與兩行重點的字級。
func _tighten() -> void:
	%Rows.add_theme_constant_override("separation", 3)
	%Week.add_theme_constant_override("separation", 2)
	for label: Label in [%CashLabel, %TitleLabel]:
		label.add_theme_font_size_override("font_size", UiTokens.SIZE_BODY)
	for bar: Control in [%BoardBar, %PickerBar]:
		bar.custom_minimum_size.y = 102


## 畫布夠高，放得下全部的資訊。
func _is_roomy() -> bool:
	return get_viewport_rect().size.y >= FULL_HEIGHT


## 人物欄至少要到臉部右側，較寬的螢幕人物會跟著往右。
func _fit_person() -> void:
	var left: float = safe_area.get_theme_constant("margin_left")
	%Person.custom_minimum_size.x = maxf(214.0 if _is_roomy() else 142.0, (%Character as CharacterView).face_rect().end.x - left)


func _label_width() -> float:
	return 40.0 if _is_roomy() else 28.0


## 課程以外可以新排入的活動，休息放在最前面。
func _other_activities() -> Array[String]:
	var ids: Array[String] = []
	for action: Catalog.Action in _session.catalog.actions.values():
		if action.course == null and action.is_offered and not action.event_only:
			ids.append(action.id)
	return ids


func _is_picking() -> bool:
	return _is_picking_brush or _slot != LedgerEntry.NO_SLOT


func _when_ready(command: Callable) -> void:
	if Time.get_ticks_msec() >= _ready_at:
		command.call()


## 返回鍵依序離開選活動、連續填入，最後才離開畫面。
func _on_back() -> void:
	if _is_picking():
		_show_board()
	elif _brush != NOTHING:
		_stop_filling()
	else:
		restart_at(Routes.OFFICE)


# ---- 21 格

func _on_slot_pressed(slot: int) -> void:
	_when_ready(_fill.bind(slot) if _brush != NOTHING else _pick_for.bind(slot))


func _show_board() -> void:
	var last: int = _slot
	_slot = LedgerEntry.NO_SLOT
	_is_picking_brush = false
	_switch()
	_refresh_board()
	(%Board as WeekBoard).cells[maxi(last, 0)].grab_focus(true)


func _switch() -> void:
	_ready_at = Time.get_ticks_msec() + context.motion.guard_msec()
	%Week.visible = not _is_picking()
	%BoardBar.visible = not _is_picking()
	%Picker.visible = _is_picking()
	%PickerBar.visible = _is_picking()


func _refresh_board() -> void:
	var catalog: Catalog = _session.catalog
	var plan: WeekPlan = _session.current_plan()
	var outlook: WeekOutlook = _session.outlook(plan)
	var report: WeekReport = outlook.report if outlook else null
	var problems: Array[PlanProblem] = _session.plan_problems(plan)
	var is_filling: bool = _brush != NOTHING
	(%TopBar as TopBar).show_place(context.art, "連續填入" if is_filling else "本週行程", "icon_schedule", UiTokens.AMBER)
	(%Board as WeekBoard).show_week(context.art, catalog, plan, report, problems, _accent, _brush)
	(%FatigueChart as FatigueLine).show_report(catalog, report, _accent, _label_width() + WeekBoard.GAP)
	%NowLabel.text = "疲勞 %d" % _session.active_fatigue()
	%CountsLabel.text = ScheduleWords.counts(_session)
	_show_lessons(plan)
	_show_outlook(outlook)
	_show_message(plan, report, problems)
	for button: Button in [%FillButton, %StartButton]:
		button.visible = not is_filling
	for button: Button in [%ChangeButton, %StopButton]:
		button.visible = is_filling
	if is_filling:
		%ChangeButton.text = "%s\n換活動" % catalog.name_of(_brush)


## 整週各排了幾堂。超過每週上限時加上驚嘆號。
func _show_lessons(plan: WeekPlan) -> void:
	var lessons: Dictionary[String, Vector2i] = _session.weekly_lessons(plan)
	var limit: int = _session.catalog.courses.weekly_limit
	for ability: String in Abilities.IDS:
		var label: Label = %Lessons.get_node(ability)
		var planned: int = lessons[ability].x if lessons else 0
		label.text = "%s %d/%d" % [Abilities.NAMES[ability], planned, limit] if _is_roomy() else "%s%d" % [Abilities.NAMES[ability].left(1), planned]
		if planned > limit:
			label.text += "!"
		label.add_theme_color_override("font_color", UiTokens.CORAL if planned > limit else (UiTokens.PAPER if planned else UiTokens.MUTED))


func _show_outlook(outlook: WeekOutlook) -> void:
	if outlook == null:
		%CashLabel.text = "先調整標示的格子，才能預估這一週。"
		for label: Label in [%CashDetailLabel, %FatigueLabel, %GrowthLabel]:
			label.text = ""
		return
	var report: WeekReport = outlook.report
	var warning: String = ""
	if outlook.is_bankrupt:
		warning = "　公司會撐不下去！"
	elif outlook.is_in_debt():
		warning = "　公司會欠錢！"
	var change: String = "（%s）" % ScheduleWords.signed(report.cash_end - report.cash_start)
	# 大字模式放不下全部，此時警語比增減重要。
	%CashLabel.text = "結算後 %s 元%s%s" % [UiTokens.money(report.cash_end), change if _is_roomy() or warning.is_empty() else "", warning]
	%CashLabel.add_theme_color_override("font_color", UiTokens.CORAL if warning else UiTokens.PAPER)
	%CashDetailLabel.text = "收入 %s・課程 %s・租金 %s" % [UiTokens.money(report.income), UiTokens.money(report.action_cost), UiTokens.money(report.rent)]
	%CashDetailLabel.visible = _is_roomy() and warning.is_empty()
	%FatigueLabel.text = "疲勞　開始 %d → 最高 %d → 週末 %d，帶到下週" % [report.fatigue_start, report.fatigue_peak, report.fatigue_end]
	var is_heavy: bool = report.fatigue_peak >= _session.catalog.exhausted_fatigue
	%FatigueLabel.add_theme_color_override("font_color", UiTokens.CORAL if is_heavy else (UiTokens.AMBER_LIGHT if report.fatigue_peak >= _session.catalog.tired_fatigue else UiTokens.PAPER))
	var gains: Array[String] = []
	for ability: String in Abilities.IDS:
		if report.ability_gains.get(ability, 0) > 0:
			gains.append(("%s +%d" if _is_roomy() else "%s+%d") % [Abilities.NAMES[ability] if _is_roomy() else Abilities.NAMES[ability].left(1), report.ability_gains[ability]])
	%GrowthLabel.text = "成長　%s" % ("　".join(gains) if gains else "這週沒有安排課程")
	%GrowthLabel.add_theme_color_override("font_color", UiTokens.SUCCESS if gains else UiTokens.MUTED)


## 一行說明：連續填入的結果、第一個問題，或一句提示。
func _show_message(plan: WeekPlan, report: WeekReport, problems: Array[PlanProblem]) -> void:
	var text: String = ""
	var color: Color = UiTokens.PAPER
	if _brush != NOTHING:
		text = _reply if _reply else "點格子填入「%s」。" % _session.catalog.name_of(_brush)
		color = _reply_color
	elif report == null:
		text = "%s的%s不能執行%s" % [ScheduleWords.slot_name(problems[0].slot), ScheduleWords.activity_name(_session.catalog, problems[0].action_id), _others(problems.size() - 1)]
		color = UiTokens.CORAL
	elif report.interrupted:
		var first: LedgerEntry = report.interrupted[0]
		text = "%s：%s%s" % [ScheduleWords.slot_name(first.slot), _session.explain_interruption(report, first.slot), _others(report.interrupted.size() - 1)]
		color = UiTokens.CORAL
	elif report.slowed:
		text = "%s已經累了，成長會減少%s" % [ScheduleWords.slot_name(report.slowed[0].slot), _others(report.slowed.size() - 1)]
		color = UiTokens.AMBER_LIGHT
	elif plan.slots.is_empty():
		text = "空著的格子會休息，恢復疲勞。點一格開始安排。"
	elif _is_roomy():
		text = "虛線：疲勞 %d 起成長減少，%d 起強制休息。" % [_session.catalog.tired_fatigue, _session.catalog.exhausted_fatigue]
		color = UiTokens.MUTED
	%MessageLabel.text = text
	%MessageLabel.add_theme_color_override("font_color", color)


static func _others(count: int) -> String:
	return "（另有 %d 格）" % count if count > 0 else ""


# ---- 連續填入

func _pick_brush() -> void:
	_is_picking_brush = true
	_open_picker(_brush)


func _stop_filling() -> void:
	_brush = NOTHING
	_show_board()


## 不能排入時行程不變，只說明原因。
func _fill(slot: int) -> void:
	var trial: SlotTrial = SlotTrial.put(_session, slot, _brush)
	var where: String = ScheduleWords.slot_name(slot)
	_reply_color = UiTokens.PAPER
	if trial.refusal:
		_reply_color = UiTokens.CORAL
		_reply = "%s沒有排入：%s" % [where, trial.refusal]
	elif trial.disrupted:
		_reply_color = UiTokens.AMBER_LIGHT
		_reply = "已填入%s，但%s會改成休息%s" % [where, ScheduleWords.slot_name(trial.disrupted[0].slot), _others(trial.disrupted.size() - 1)]
	else:
		_reply = "已把%s填入%s。" % [_session.catalog.name_of(_brush), where]
	_refresh_board()


# ---- 選活動

func _pick_for(slot: int) -> void:
	_slot = slot
	_open_picker(_session.current_plan().action_at(slot))


func _open_picker(current: String) -> void:
	_switch()
	(%TopBar as TopBar).show_place(context.art, "連續填入" if _is_picking_brush else ScheduleWords.slot_name(_slot), "icon_schedule", UiTokens.AMBER)
	_look_at(current, true)
	var cards: Dictionary[String, ActivityTile] = (%Picker as ActivityPicker).cards
	cards[_choice if cards.has(_choice) else Catalog.REST].grab_focus(true)


## 連續填入還沒有指定格子，以第一個休息的格子為例。
func _example_slot() -> int:
	if _slot != LedgerEntry.NO_SLOT:
		return _slot
	var plan: WeekPlan = _session.current_plan()
	for slot: int in WeekPlan.SLOT_COUNT:
		if plan.action_at(slot) == Catalog.REST:
			return slot
	return 0


func _look_at(id: String, is_opening: bool = false) -> void:
	if not is_opening and Time.get_ticks_msec() < _ready_at:
		return
	_choice = id
	var picker: ActivityPicker = %Picker
	picker.show_options(context.art, _session, _example_slot(), id, _accent, _is_roomy())
	if id == NOTHING:
		%TitleLabel.text = "要連續填入哪一項活動？"
		%FactsLabel.text = "選好之後，點格子就會直接排入。"
		_note("", UiTokens.PAPER)
		_offer_confirm("開始填入", false)
		return
	var trial: SlotTrial = SlotTrial.of(_session, _example_slot(), id)
	var course: CourseOffer = picker.courses.get(id)
	var activity: ActivityOffer = picker.activities.get(id)
	%TitleLabel.text = _describe_result(id, course, trial)
	%FactsLabel.text = _describe_cost(id, course, activity, trial)
	_describe_note(id, course, trial)
	if _is_picking_brush:
		# 上滿、太累或沒錢只和例子的那一格有關，換一格可能就可以，因此只擋還沒解鎖與已經排滿的。
		_offer_confirm("開始填入", not _is_locked(course) and (activity == null or activity.can_plan()))
	else:
		_offer_confirm("改成休息" if id == Catalog.REST else "排入%s" % ScheduleWords.slot_name(_slot), trial.refusal.is_empty())


static func _is_locked(course: CourseOffer) -> bool:
	return course != null and course.missing() > 0


func _offer_confirm(text: String, is_allowed: bool) -> void:
	%ConfirmButton.text = text if is_allowed or _choice == NOTHING else "不能排入"
	%ConfirmButton.disabled = not is_allowed


func _describe_result(id: String, course: CourseOffer, trial: SlotTrial) -> String:
	var parts: Array[String] = [ScheduleWords.activity_name(_session.catalog, id)]
	if course:
		parts.append(Courses.LEVELS[course.course.level])
		var ability: String = Abilities.NAMES[course.course.ability]
		if _is_locked(course):
			parts.append("提升%s・還沒解鎖" % ability)
		elif course.can_join():
			parts.append("%s %d → %d" % [ability, course.value, course.value + course.gain])
		else:
			parts.append("%s %d" % [ability, course.value])
	elif trial.entry and trial.entry.income:
		parts.append("公司收入 +%s 元" % UiTokens.money(trial.entry.income))
	return "　".join(parts)


func _describe_cost(id: String, course: CourseOffer, activity: ActivityOffer, trial: SlotTrial) -> String:
	var action: Catalog.Action = _session.catalog.actions.get(id)
	if action == null:
		return ""
	var parts: Array[String] = []
	if action.cost:
		parts.append("費用 %s 元" % UiTokens.money(action.cost))
	if trial.entry and trial.refusal.is_empty():
		parts.append("疲勞 %d → %d" % [trial.entry.fatigue_before, trial.entry.fatigue_after])
	else:
		parts.append("疲勞 %s" % ScheduleWords.signed(action.fatigue))
	if course:
		var lessons: Dictionary[String, Vector2i] = _session.weekly_lessons(_session.current_plan())
		parts.append("%s這週排了 %d 堂，最多 %d 堂" % [Abilities.NAMES[course.course.ability], lessons[course.course.ability].x, course.weekly_limit])
	elif activity and activity.weekly_limit:
		parts.append("這週其他時間排了 %d 格，最多 %d 格" % [activity.used, activity.weekly_limit])
	return ("以%s為例　" % ScheduleWords.slot_name(_example_slot()) if _is_picking_brush else "") + "　".join(parts)


func _describe_note(id: String, course: CourseOffer, trial: SlotTrial) -> void:
	if _is_locked(course):
		var easier: String = _easier_course(course)
		_note("%s需要 %d，目前 %d，還差 %d。%s" % [Abilities.NAMES[course.course.ability], course.course.requires, course.value, course.missing(), "可以先上「%s」。" % easier if easier else ""], UiTokens.CORAL)
	elif trial.refusal:
		_note(trial.refusal, UiTokens.CORAL)
	elif course and not course.can_join():
		# 原本就排在這裡，後來因為其他格子而停掉。
		_note(course.explain(), UiTokens.CORAL)
	elif trial.disrupted:
		var first: LedgerEntry = trial.disrupted[0]
		_note("排入之後，%s的%s會改成休息%s" % [ScheduleWords.slot_name(first.slot), ScheduleWords.activity_name(_session.catalog, first.planned_id), _others(trial.disrupted.size() - 1)], UiTokens.CORAL)
	elif course and course.is_tired:
		_note("這時已經累了，成長只剩 %d%%。先休息會更有效。" % course.course.tired_percent, UiTokens.AMBER_LIGHT)
	elif course:
		_note(course.course.text, UiTokens.PAPER)
	else:
		_note("休息也是安排，恢復之後上課更有效。" if id == Catalog.REST else "", UiTokens.PAPER)


## 同一項能力中，現在就能上的最高等級課程。
func _easier_course(locked: CourseOffer) -> String:
	var best: CourseOffer = null
	for offer: CourseOffer in (%Picker as ActivityPicker).courses.values():
		if offer.course.ability == locked.course.ability and offer.missing() == 0 and (best == null or offer.course.requires > best.course.requires):
			best = offer
	return best.course.name if best else ""


func _note(text: String, color: Color) -> void:
	%NoteLabel.text = text
	%NoteLabel.add_theme_color_override("font_color", color)


func _confirm() -> void:
	if _is_picking_brush:
		_brush = _choice
		_reply = ""
		_reply_color = UiTokens.PAPER
		_show_board()
		return
	# 查看時已經確認排得進去。萬一這時不行，就留在原處並說明。
	if SlotTrial.put(_session, _slot, _choice).refusal.is_empty():
		_show_board()
	else:
		_look_at(_choice)
