class_name ScheduleScreen
extends GameScreen
## 本週行程：左側是人物，右側是 21 格。點一格選活動，或以連續填入一次排好幾格。
## 選活動與 21 格在同一個畫面切換，人物不動也沒有轉場。
##
## 修改一律經過 SlotTrial，數字一律來自 GameSession 的查詢。排好的行程由外殼在離開畫面、進入背景與關閉時保存。
## 執行之前先在同一個畫面預覽。執行的一定是玩家最後看到的那一份，由 GameSession.commit_preview 檢查。
## 行程含有不能執行的安排時仍會原樣顯示，但不能預覽。一次修正的按鈕由 P1.4F 加在訊息那一列。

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
## 連續填入最近一次的結果。還沒填過時為 null。文字在顯示時才決定，切換大字模式才會跟著換成短句。
var _filled: SlotTrial
## 正在確認的預覽。不在預覽時為 null。
var _preview: WeekPreview
## 進入預覽之前的焦點，回來時停在那裡。
var _focus_before: Control


func _setup() -> void:
	_session = context.service.session
	var artist_id: String = _session.active_artist_id()
	_accent = context.world.location_of(artist_id).accent
	(%Character as CharacterView).show_character(artist_id, "smile")
	setup_top_bar(%TopBar)
	%NameLabel.text = _session.catalog.artists[artist_id].name
	(%Board as WeekBoard).setup()
	%Board.slot_pressed.connect(_on_slot_pressed)
	(%Picker as ActivityPicker).setup(_session.catalog, _other_activities())
	%Picker.picked.connect(_look_at)
	for ability: String in Abilities.IDS:
		var label: Label = Label.new()
		label.name = ability
		label.theme_type_variation = "CaptionLabel"
		%Lessons.add_child(label)
	(%Preview as PreviewPanel).setup(self)
	context.service.autosaved.connect(_on_autosaved)
	_arrange()
	get_viewport().size_changed.connect(_on_canvas_changed)
	for entry: Array in [[%FillButton, _pick_brush], [%ChangeButton, _pick_brush], [%StopButton, _stop_filling], [%ConfirmButton, _confirm],
			[%StartButton, _open_preview], [%EditButton, _leave_preview], [%RunButton, _run]]:
		(entry[0] as Button).pressed.connect(_when_ready.bind(entry[1]))
	_watch_presses()
	_show_board()
	_ready_at = 0


## 設定可以在這個畫面切換大字模式，因此畫布改變時整個重排一次。
func _on_canvas_changed() -> void:
	_arrange()
	if _preview:
		_write_preview()
	elif _is_picking():
		_look_at(_choice, true)
	else:
		_refresh_board()


## 大字模式的高度剛好放得下 21 格，因此收起疲勞走勢、縮小間距與兩行重點的字級。
func _arrange() -> void:
	var is_roomy: bool = _is_roomy()
	%FatigueChart.visible = is_roomy
	%Rows.add_theme_constant_override("separation", 6 if is_roomy else 3)
	%Week.add_theme_constant_override("separation", 5 if is_roomy else 2)
	for label: Label in [%CashLabel, %TitleLabel]:
		label.add_theme_font_size_override("font_size", UiTokens.SIZE_EMPHASIS if is_roomy else UiTokens.SIZE_BODY)
	%NameLabel.add_theme_font_size_override("font_size", UiTokens.SIZE_HEADING if is_roomy else 32)
	%NowLabel.theme_type_variation = "EmphasisLabel" if is_roomy else "Label"
	for bar: Control in [%BoardBar, %PickerBar, %PreviewBar]:
		bar.custom_minimum_size.y = 105.0 if is_roomy else 102.0
	# 寬度固定，數字變長時右邊的格子才不會跟著移動。
	for label: Label in %Lessons.get_children():
		label.custom_minimum_size.x = 105.0 if is_roomy else 78.0
	(%Board as WeekBoard).set_label_width(_label_width())
	(%Picker as ActivityPicker).set_label_width(_label_width())
	# 人物欄至少要到臉部右側，較寬的螢幕人物會跟著往右。
	var face: Rect2 = (%Character as CharacterView).face_rect()
	%Person.custom_minimum_size.x = maxf(214.0 if is_roomy else 160.0, face.end.x - safe_area.get_theme_constant("margin_left"))


## 畫布夠高，放得下全部的資訊。
func _is_roomy() -> bool:
	return get_viewport_rect().size.y >= FULL_HEIGHT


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


## 返回鍵依序離開預覽、選活動、連續填入，最後才離開畫面。
func _on_back() -> void:
	if Time.get_ticks_msec() < _ready_at:
		return
	if _preview:
		_leave_preview()
	elif _is_picking():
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
	%Week.visible = not _is_picking() and _preview == null
	%BoardBar.visible = %Week.visible
	%Picker.visible = _is_picking()
	%PickerBar.visible = _is_picking()
	%Preview.visible = _preview != null
	%PreviewBar.visible = _preview != null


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
	_show_outlook(outlook, not problems.is_empty())
	%StartButton.disabled = outlook == null
	# 大字模式放不下兩者，此時要修正哪一格比活動分布重要。
	%CountsLabel.visible = _is_roomy() or problems.is_empty()
	_show_message(plan, report, problems)
	for button: Button in [%FillButton, %StartButton]:
		button.visible = not is_filling
	for button: Button in [%ChangeButton, %StopButton]:
		button.visible = is_filling
	if is_filling:
		%ChangeButton.text = "%s\n換活動" % catalog.name_of(_brush)


## 整週各排了幾堂。有課上不成時改寫實際上到幾堂。
func _show_lessons(plan: WeekPlan) -> void:
	var lessons: Dictionary[String, Vector2i] = _session.weekly_lessons(plan)
	var limit: int = _session.catalog.courses.weekly_limit
	for ability: String in Abilities.IDS:
		var label: Label = %Lessons.get_node(ability)
		var count: Vector2i = lessons.get(ability, Vector2i.ZERO)
		# 行程不能執行時查不到堂數，不可說成 0 堂。
		label.text = "%s %s" % [_short(ability), ScheduleWords.lessons(count, limit) if lessons.has(ability) else ScheduleWords.unknown_lessons(limit)]
		label.add_theme_color_override("font_color", UiTokens.CORAL if count.y < count.x else Color(UiTokens.PAPER, 1.0 if count.x else 0.8))


## 大字模式只寫能力的第一個字，六項的第一個字都不同。
func _short(ability: String) -> String:
	return Abilities.NAMES[ability] if _is_roomy() else Abilities.NAMES[ability].left(1)


## has_problems 為有格子要修正。沒有這種格子卻不能試算，代表這一週已經結算。
func _show_outlook(outlook: WeekOutlook, has_problems: bool) -> void:
	if outlook == null:
		%CashLabel.text = PreviewWords.ILLEGAL if has_problems else "這一週不能再安排。"
		for label: Label in [%CashDetailLabel, %FatigueLabel, %GrowthLabel]:
			label.text = ""
		return
	var report: WeekReport = outlook.report
	var warning: String = ""
	if outlook.is_bankrupt:
		warning = "　公司會破產！"
	elif outlook.is_in_debt():
		warning = "　公司會欠錢！"
	var change: String = "（%s）" % ScheduleWords.signed(report.cash_end - report.cash_start)
	# 大字模式放不下全部，此時警語比增減重要。
	%CashLabel.text = "結算後 %s 元%s%s" % [UiTokens.money(report.cash_end), change if _is_roomy() or warning.is_empty() else "", warning]
	%CashLabel.add_theme_color_override("font_color", UiTokens.CORAL if warning else UiTokens.PAPER)
	%CashDetailLabel.text = "收入 %s・課程 %s・租金 %s" % [UiTokens.money(report.income), UiTokens.money(report.action_cost), UiTokens.money(report.rent)]
	%CashDetailLabel.visible = _is_roomy() and warning.is_empty()
	%FatigueLabel.text = "疲勞　開始 %d → 最高 %d → 週末 %d%s" % [report.fatigue_start, report.fatigue_peak, report.fatigue_end, "" if outlook.is_final else "，帶到下週"]
	var is_heavy: bool = report.fatigue_peak >= _session.catalog.exhausted_fatigue
	%FatigueLabel.add_theme_color_override("font_color", UiTokens.CORAL if is_heavy else (UiTokens.AMBER_LIGHT if report.fatigue_peak >= _session.catalog.tired_fatigue else UiTokens.PAPER))
	var gains: Array[String] = []
	for ability: String in Abilities.IDS:
		if report.ability_gains.get(ability, 0) > 0:
			gains.append("%s +%d" % [_short(ability), report.ability_gains[ability]])
	%GrowthLabel.text = "成長　%s" % ("　".join(gains) if gains else ScheduleWords.no_growth(_session.summary_of(outlook.report), outlook.is_final))
	%GrowthLabel.add_theme_color_override("font_color", UiTokens.SUCCESS if gains else UiTokens.MUTED)


## 一行說明：連續填入的結果、第一個問題，或一句提示。
func _show_message(plan: WeekPlan, report: WeekReport, problems: Array[PlanProblem]) -> void:
	var text: String = ""
	var color: Color = UiTokens.PAPER
	if _brush != NOTHING:
		var reply: Array = _describe_fill()
		text = reply[0]
		color = reply[1]
	elif report == null and problems:
		text = "%s的%s不能執行%s" % [ScheduleWords.slot_name(problems[0].slot), ScheduleWords.activity_name(_session.catalog, problems[0].action_id), _others(problems.size() - 1)]
		color = UiTokens.CORAL
	elif report and report.interrupted:
		var first: LedgerEntry = report.interrupted[0]
		text = "%s：%s%s" % [ScheduleWords.slot_name(first.slot), _session.explain_interruption(report, first.slot), _others(report.interrupted.size() - 1)]
		color = UiTokens.CORAL
	elif report and report.slowed:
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


## 不能排入時行程不變，只說明原因。再點一次已經填好的格子時沒有新的消息，保留上一句，警告才不會被連點蓋掉。
func _fill(slot: int) -> void:
	var trial: SlotTrial = SlotTrial.put(_session, slot, _brush)
	if not trial.is_unchanged or trial.interruption or _filled == null:
		_filled = trial
	_refresh_board()


## 最近一次填入的結果，依序為文字與顏色。
func _describe_fill() -> Array:
	if _filled == null:
		return ["點格子填入「%s」。" % _session.catalog.name_of(_brush), UiTokens.PAPER]
	var where: String = ScheduleWords.slot_name(_filled.slot)
	if _filled.refusal:
		return ["%s沒有排入：%s" % [where, _filled.refusal], UiTokens.CORAL]
	if _filled.interruption:
		return ["%s會改成休息：%s" % [where, _filled.interruption], UiTokens.CORAL]
	var effects: Array[String] = _side_effects(_filled, true)
	if effects:
		# 大字模式只放得下最重要的一件，其他的格子上也有標示。
		return ["已填入%s，但%s" % [where, "；".join(effects) if _is_roomy() else effects[0]], UiTokens.CORAL if _filled.risk() != SlotTrial.Risk.NONE else UiTokens.AMBER_LIGHT]
	return ["已把%s填入%s。" % [_session.catalog.name_of(_brush), where], UiTokens.PAPER]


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
		# 上滿、太累或沒錢只和例子的那一格有關，換一格可能就可以。只擋整週都達不到門檻與已經排滿的。
		_offer_confirm("開始填入", not (course and course.is_locked() and _is_locked_all_week(id)) and (activity == null or activity.can_plan()))
	else:
		_offer_confirm("改成休息" if id == Catalog.REST else "排入%s" % ScheduleWords.slot_name(_slot), trial.refusal.is_empty())


## 能力只會增加，因此到了最後一格仍然沒有解鎖，就是整週都沒有。
func _is_locked_all_week(id: String) -> bool:
	return _session.courses_at(_session.current_plan(), WeekPlan.SLOT_COUNT - 1).any(func(offer: CourseOffer) -> bool: return offer.course.id == id and offer.is_locked())


func _offer_confirm(text: String, is_allowed: bool) -> void:
	%ConfirmButton.text = text if is_allowed or _choice == NOTHING else "不能排入"
	%ConfirmButton.disabled = not is_allowed


func _describe_result(id: String, course: CourseOffer, trial: SlotTrial) -> String:
	var parts: Array[String] = [ScheduleWords.activity_name(_session.catalog, id)]
	if course:
		parts.append(Courses.LEVELS[course.course.level])
		var ability: String = Abilities.NAMES[course.course.ability]
		if course.is_locked():
			parts.append("提升%s・還沒解鎖" % ability)
		elif course.can_join():
			parts.append("%s %d → %d" % [ability, course.value, course.value + course.gain])
		else:
			parts.append("%s %d" % [ability, course.value])
	elif trial.entry and trial.entry.income > 0:
		parts.append("公司收入 +%s 元" % UiTokens.money(trial.entry.income))
	return "　".join(parts)


func _describe_cost(id: String, course: CourseOffer, activity: ActivityOffer, trial: SlotTrial) -> String:
	var action: Catalog.Action = _session.catalog.actions.get(id)
	if action == null:
		return ""
	var parts: Array[String] = []
	if action.cost:
		parts.append("費用 %s 元" % UiTokens.money(action.cost))
	if trial.entry and trial.interruption.is_empty():
		parts.append("疲勞 %d → %d" % [trial.entry.fatigue_before, trial.entry.fatigue_after])
	else:
		parts.append("疲勞 %s" % ScheduleWords.signed(action.fatigue))
	if not _is_roomy():
		# 大字模式放不下，堂數改看欄頭。
		pass
	elif course:
		var lessons: Dictionary[String, Vector2i] = _session.weekly_lessons(_session.current_plan())
		# 行程還有不能執行的格子時沒有整週的堂數，不顯示這一項。
		if lessons.has(course.course.ability):
			parts.append("%s這週排了 %d 堂，最多 %d 堂" % [Abilities.NAMES[course.course.ability], lessons[course.course.ability].x, course.weekly_limit])
	elif activity and activity.weekly_limit:
		parts.append("這週其他時間排了 %d 格，最多 %d 格" % [activity.used, activity.weekly_limit])
	return ("以%s為例　" % ScheduleWords.slot_name(_example_slot()) if _is_picking_brush else "") + "　".join(parts)


func _describe_note(id: String, course: CourseOffer, trial: SlotTrial) -> void:
	if course and course.is_locked():
		_note("%s需要 %d，目前 %d，還差 %d。%s" % [Abilities.NAMES[course.course.ability], course.course.requires, course.value, course.missing(), _advice(course)], UiTokens.CORAL)
		return
	# 原本就排在這裡、後來因為其他格子而停掉的，也在這裡說明。
	var problem: String = trial.interruption if trial.interruption else trial.refusal
	var effects: Array[String] = _side_effects(trial)
	if problem:
		_note(problem, UiTokens.CORAL)
	elif effects:
		_note("%s後，%s" % ["改成休息" if id == Catalog.REST else "排入", "；".join(effects)], UiTokens.CORAL)
	elif trial.is_estimate:
		_note("%s。" % ScheduleWords.ESTIMATE, UiTokens.AMBER_LIGHT)
	elif course and course.is_tired:
		_note("這時已經累了，成長只剩 %d%%。先休息會更有效。" % course.course.tired_percent, UiTokens.AMBER_LIGHT)
	elif course:
		_note(course.course.text, UiTokens.PAPER)
	else:
		_note("休息也是安排，恢復之後上課更有效。" if id == Catalog.REST else "", UiTokens.PAPER)


## 排入之後對公司資金與其他格子的影響，最重要的在前面。is_brief 時不寫其他格子的活動名稱。
func _side_effects(trial: SlotTrial, is_brief: bool = false) -> Array[String]:
	var effects: Array[String] = []
	match trial.risk():
		SlotTrial.Risk.BANKRUPT:
			effects.append("公司會破產")
		SlotTrial.Risk.DEBT:
			effects.append("這週結算會欠 %s 元" % UiTokens.money(-trial.outlook.report.cash_end))
		SlotTrial.Risk.DEEPER:
			effects.append("欠款增加到 %s 元" % UiTokens.money(-trial.outlook.report.cash_end))
	if trial.disrupted:
		var first: LedgerEntry = trial.disrupted[0]
		var name: String = "的%s" % ScheduleWords.activity_name(_session.catalog, first.planned_id) if _is_roomy() and not is_brief else ""
		# 連續填入時已經先說了資金，其他格數就不再列，否則一行放不下。
		effects.append("%s%s會改成休息%s" % [ScheduleWords.slot_name(first.slot), name, "" if is_brief and effects else _others(trial.disrupted.size() - 1)])
	return effects


## 怎麼解鎖：同一項能力中已經達到門檻的最高等級課程，並且只說現在真的做得到的事。
func _advice(locked: CourseOffer) -> String:
	var best: CourseOffer = null
	for offer: CourseOffer in (%Picker as ActivityPicker).courses.values():
		if offer.course.ability == locked.course.ability and offer.missing() == 0 and (best == null or offer.course.requires > best.course.requires):
			best = offer
	if best == null:
		return ""
	if best.can_join():
		return "可以先上「%s」。" % best.course.name
	return "這週已經上滿，下週再上「%s」。" % best.course.name if best.reason == LedgerEntry.Reason.WEEKLY_LIMIT else ""


func _note(text: String, color: Color) -> void:
	%NoteLabel.text = text
	%NoteLabel.add_theme_color_override("font_color", color)


func _confirm() -> void:
	if _is_picking_brush:
		_brush = _choice
		_filled = null
		_show_board()
		return
	# 查看時已經確認排得進去。萬一這時不行，就留在原處並說明。
	if SlotTrial.put(_session, _slot, _choice).refusal.is_empty():
		_show_board()
	else:
		_look_at(_choice)


# ---- 預覽與執行

## 先保存有變動的草稿，執行途中被中斷時才會回到剛才看到的行程。存不進去也可以繼續。
func _open_preview() -> void:
	_focus_before = get_viewport().gui_get_focus_owner()
	context.service.flush_progress()
	_show_preview()


## 顯示目前行程的預覽。已經不能執行時回到行程。
func _show_preview() -> void:
	_preview = _session.preview_week()
	if _preview == null:
		_leave_preview()
		return
	_switch()
	(%TopBar as TopBar).show_place(context.art, "執行前確認", "icon_schedule", UiTokens.AMBER)
	_write_preview()
	var is_bankrupt: bool = _preview.outlook.is_bankrupt
	%RunButton.text = "執行第 %d 週" % _preview.outlook.report.week
	%RunButton.theme_type_variation = "DangerButton" if is_bankrupt else "PrimaryButton"
	(%EditButton if is_bankrupt else %RunButton).grab_focus(true)


func _write_preview() -> void:
	var width: float = get_viewport_rect().size.x - safe_area.get_theme_constant("margin_left") - safe_area.get_theme_constant("margin_right") - %Person.get_combined_minimum_size().x - %Person.get_parent().get_theme_constant("separation")
	(%Preview as PreviewPanel).show_week(_session, _preview.outlook, _accent, _is_roomy(), width)
	_on_autosaved(null)


## 還沒保存的提醒在預覽時一直看得到，存好就消失。
func _on_autosaved(_result: SaveResult) -> void:
	%DraftLabel.text = PreviewWords.not_saved(context.service.last_autosave)
	%DraftLabel.visible = context.service.would_lose_progress()


## 回到預覽之前的行程與焦點。
func _leave_preview() -> void:
	_preview = null
	_switch()
	_refresh_board()
	var wanted: Control = _focus_before if is_instance_valid(_focus_before) and _focus_before.is_visible_in_tree() else (%Board as WeekBoard).cells[0]
	wanted.grab_focus(true)


## 只有確定破產才再確認一次，其他情況預覽本身就是確認。
func _run() -> void:
	if _preview.outlook.is_bankrupt:
		modal.confirm(PreviewWords.BANKRUPT_TITLE, PreviewWords.bankruptcy(_preview.outlook), "仍要執行", _commit, "回去修改", true, _leave_preview)
	else:
		_commit()


## 換場途中不執行，否則結算之後換不了頁。執行之後立即換頁，中間不可等待。
func _commit() -> void:
	if not accepts_back or _preview == null or _session != context.service.session:
		return
	if _session.commit_preview(_preview) == GameSession.Outcome.OK or _session.state.phase != GameState.Phase.PLANNING:
		restart_at(Routes.for_progress(_session))
		return
	# 內容已經不是玩家確認過的那一份：沒有執行，換成最新的預覽。
	_show_preview()
	if _preview:
		modal.notice(PreviewWords.CHANGED_TITLE, PreviewWords.CHANGED)
