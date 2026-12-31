extends ScheduleCase
## 預覽這週、執行、破產確認、不合法行程、連點與沒有保存，全部以真實按鈕操作。

const HARD: Dictionary[String, Array] = {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]}
const CANVASES: Array = [[Vector2i(1280, 720), 0], [Vector2i(1600, 720), 0], [Vector2i(1113, 626), 0], [Vector2i(1113, 626), 56]]


## 排好 week 的一局，停在行程。
func _planned(week: Dictionary = EXAMPLE, cash: int = 60000, debt_weeks: int = 0, frame: GameFrame = null, files: SaveFiles = null, artist_id: String = "mu") -> AppShell:
	var shell: AppShell = await _signed(artist_id, files)
	var state: GameState = _session(shell).state
	state.cash = cash
	state.debt_weeks = debt_weeks
	if frame:
		state.frame = frame
	for id: String in week:
		for slot: int in week[id]:
			state.plan.slots[slot] = id
	# 直接改過數值的內容不符合帳本，存不進去，因此假裝已經保存。要測試保存時使用合法的前提。
	_gallery._pretend_saved()
	shell.open(Routes.SCHEDULE, {}, true)
	await tree.process_frame
	return shell


func _preview(shell: AppShell) -> void:
	_tap(shell, "StartButton")
	await _until_ready(shell)


func _is_shown(shell: AppShell, name: String) -> bool:
	var node: CanvasItem = shell.screen.get_node_or_null("%" + name)
	return node != null and node.is_visible_in_tree()


func _ledger(shell: AppShell) -> int:
	return _session(shell).state.ledger.size()


func _resize(layout: Array) -> void:
	SafeFrame.simulated_insets = Vector4(layout[1], 0, layout[1], 0)
	# 大小沒有改變時不會重新排版，因此先換成別的大小。
	_viewport.size = Vector2i(1200, 700)
	_viewport.size = layout[0]


func _reset() -> void:
	tear_down()
	await tree.process_frame


# ---- 預覽

func test_the_preview_opens_in_place_and_shows_the_official_forecast() -> void:
	for id: String in ["mu", "yuan"]:
		var shell: AppShell = await _planned(EXAMPLE, 60000, 0, null, null, id)
		var screen: GameScreen = shell.screen
		var person: CharacterView = _node(shell, "Character")
		var place: Array = [person.figure_rect(), person.expression, person.get_global_transform(), (_node(shell, "TopBar") as Control).get_global_rect()]
		check_eq(_text(shell, "StartButton"), "預覽這週", "按鈕名稱")
		var before: String = JSON.stringify(SaveCodec.encode(_session(shell), 1000, "0"))
		await _preview(shell)
		check(shell.screen == screen and shell.current_route() == Routes.SCHEDULE, "同一個畫面")
		check_eq([person.figure_rect(), person.expression, person.get_global_transform(), (_node(shell, "TopBar") as Control).get_global_rect()], place, "人物與上方列不動")
		check(_is_shown(shell, "Preview") and not _is_shown(shell, "Board") and not _is_shown(shell, "BoardBar"), "換成預覽")
		check_eq(JSON.stringify(SaveCodec.encode(_session(shell), 1000, "0")), before, "沒有改變")
		var session: GameSession = _session(shell)
		var report: WeekReport = session.preview(session.current_plan())
		var shown: String = _texts(shell.screen)
		for amount: String in [UiTokens.money(report.cash_end), ScheduleWords.signed(report.cash_end - report.cash_start), ScheduleWords.signed(report.income), ScheduleWords.signed(-report.action_cost), ScheduleWords.signed(-report.rent),
				"最高 %d" % report.fatigue_peak, "週末 %d" % report.fatigue_end, "執行前確認"]:
			check(shown.contains(amount), "%s：應顯示「%s」" % [id, amount])
		for growth: AbilityGrowth in session.growth_of(report):
			check(shown.contains("%s %d → %d" % [Abilities.NAMES[growth.ability], growth.before, growth.after]) and shown.contains("+%d" % growth.gain()), "%s：%s" % [id, growth.ability])
		check_eq([_text(shell, "RunButton"), _text(shell, "EditButton")], ["執行第 1 週", "回去修改"], "按鈕名稱")
		await _reset()


## 回到預覽前的行程與焦點，行程沒有改變。返回鍵與「回去修改」相同。
func test_leaving_the_preview_returns_to_the_same_place() -> void:
	for way: String in ["button", "key"]:
		var shell: AppShell = await _planned()
		(_node(shell, "StartButton") as Button).grab_focus()
		await _preview(shell)
		check(_viewport.gui_get_focus_owner() == _node(shell, "RunButton"), "焦點在執行")
		if way == "button":
			_tap(shell, "EditButton")
		else:
			await _back(shell)
		check(_is_shown(shell, "Board") and not _is_shown(shell, "Preview") and shell.current_route() == Routes.SCHEDULE, "%s：回到行程" % way)
		check(_viewport.gui_get_focus_owner() == _node(shell, "StartButton"), "%s：焦點回到原處" % way)
		check_eq([_plan(shell).size(), _ledger(shell)], [13, 0], "%s：行程不變" % way)
		await _until_ready(shell)
		await _back(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "%s：再按一次返回工作室" % way)
		await _reset()


## 每一種處境與全部休息的正式文字。只有確定破產使用危險樣式。
func test_approved_forecast_words() -> void:
	# [行程, 資金, 已負債週數, 前提, 文字, 是否破產]
	for sample: Array in [
		[{"vocal": [0]}, 60000, 0, null, "", false],
		[{}, 1000, 0, GameFrame.new(60000, 9, 3), "這週結算後將負債 7,000 元，記得安排收入。", false],
		[{}, 1000, 0, null, "這週結算後將負債 7,000 元，下週若仍有負債，公司將會破產。", false],
		[{}, 1000, 1, null, "這週結算後將負債 7,000 元，公司將會破產。", true],
		[{}, 60000, 0, GameFrame.new(60000, 1, 1), "這是最後一週，執行後將進入首月結算。", false],
		[{}, 1000, 0, GameFrame.new(60000, 1, 1), "這是最後一週，結算後仍將負債 7,000 元。", false],
		[{}, 1000, 1, GameFrame.new(60000, 1, 1), "這週結算後將負債 7,000 元，公司將會破產。", true],
	]:
		for layout: Array in CANVASES:
			var shell: AppShell = await _planned(sample[0], sample[1], sample[2], sample[3])
			_resize(layout)
			await _preview(shell)
			await tree.process_frame
			var expected: String = sample[4]
			if expected.contains("下週若仍有負債") and (layout[0] as Vector2i).y < 700:
				expected = "結算後將負債 7,000 元，下週若仍負債就會破產。"
			check_eq(_text(shell, "ForecastLabel").replace("\n", ""), expected, "%s" % [layout])
			check_eq(_texts(shell.screen).contains("這週將全程休息，仍需支付租金。"), sample[0].is_empty(), "全部休息")
			check_eq((_node(shell, "RunButton") as Button).theme_type_variation == &"DangerButton", sample[5], "危險樣式")
			check_eq(_texts(shell.screen).contains("下週") and (sample[4] as String).contains("最後一週"), false, "最後一週不提下週")
			await _reset()


## 預覽不說還沒發現的天賦，也不顯示倍率。
func test_the_preview_never_tells_hidden_traits() -> void:
	var tried: int = 0
	for seed_value: int in [13, 32, 42]:
		var shell: AppShell = await _signed()
		var service: GameService = shell.context.service
		service.start_new_game(seed_value)
		Scout.sign(service.session, "mu")
		for slot: int in [0, 3, 6]:
			service.session.set_slot(slot, "vocal")
		shell.open(Routes.SCHEDULE, {}, true)
		await _preview(shell)
		var shown: String = _texts(shell.screen)
		check(not shown.contains("天賦") and not shown.contains("%"), "沒有天賦與倍率：%s" % shown)
		_tap(shell, "RunButton")
		for found: Traits.Trait in _session(shell).discoveries(1):
			tried += 1
			check(not shown.contains(found.name), "沒有先說出 %s" % found.name)
		await _reset()
	check(tried > 0, "至少有一局真的發現了天賦")


func test_the_preview_only_shows_queries() -> void:
	for path: String in ["res://src/ui/screens/schedule_screen.gd", "res://src/ui/components/preview_panel.gd", "res://src/ui/preview_words.gd"]:
		check(FileAccess.file_exists(path), "%s 存在" % path)
		var source: String = FileAccess.get_file_as_string(path)
		for forbidden: String in ["state.plan", "state.artist", ".set_slot(", "commit_week", "final_week", "debt_grace_weeks", "starting_cash", "SeededRng", ".effect", ".gain)", "entry.rest", "condition", "repair_plan"]:
			check(not source.contains(forbidden), "%s 不應使用 %s" % [path.get_file(), forbidden])


## 停課的原因與格數一定看得到，不會說成每一格都照安排進行。
func test_stopped_slots_are_told_before_running() -> void:
	for sample: Array in [[{"vocal": [0, 3, 6, 9]}, 60000, 0, "這週上滿（歌藝） 1 格"], [{"vocal": [0, 3, 6]}, 60000, 100, "太累"], [{"vocal": [0, 3, 6]}, 1600, 0, "資金不足 2 格"], [{"vocal": [0]}, 60000, 0, ""]]:
		for layout: Array in CANVASES:
			var shell: AppShell = await _planned(sample[0], sample[1])
			_session(shell).state.artist.fatigue = sample[2]
			_resize(layout)
			await _preview(shell)
			var shown: String = _texts(_node(shell, "Preview")).replace("\u00a0", " ")
			check_eq([shown.contains("會改成休息"), shown.contains("每一格都會照安排進行")], [sample[3] != "", sample[3] == ""], "%s %s" % [layout, sample])
			check(sample[3] == "" or shown.contains(sample[3]), "%s：%s" % [sample, shown])
			await _reset()


## 全部停課的說明只在標點之後換行，最後一行不會只剩一個字。
func test_the_reason_without_growth_never_leaves_one_character() -> void:
	for cash: int in [500, 0, -7500]:
		for layout: Array in CANVASES:
			var shell: AppShell = await _planned({"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]}, cash)
			_resize(layout)
			await _preview(shell)
			await tree.process_frame
			var found: int = 0
			for label: Label in (_node(shell, "Preview") as Control).find_children("*", "Label", true, false):
				if label.text.contains("堂課"):
					found += 1
					check_eq(label.get_line_count(), label.text.count("\n") + 1, "%s：沒有另外自動換行：%s" % [layout, label.text])
			check_eq(found, 1, "有說明")
			await _reset()


# ---- 執行

func test_running_leads_to_the_report_and_the_next_schedule() -> void:
	var shell: AppShell = await _planned()
	var expected: WeekReport = _session(shell).preview(_session(shell).current_plan())
	await _preview(shell)
	_tap(shell, "RunButton")
	check_eq([shell.current_route(), _session(shell).state.phase, _ledger(shell)], [Routes.REPORT, GameState.Phase.REPORT, 1], "週報")
	check_eq(_session(shell).state.cash, expected.cash_end, "和預覽相同")
	check_eq(_stored().state.phase, GameState.Phase.REPORT, "已自動保存")
	await tree.process_frame
	await _back(shell)
	check_eq(shell.current_route(), Routes.REPORT, "返回鍵不能回到行程")
	if shell.screen.modal.is_open():
		shell.screen.modal.close()
	_tap(shell, "NextButton")
	check_eq([shell.current_route(), _session(shell).state.week, _plan(shell).size()], [Routes.SCHEDULE, 2, 0], "直接安排下一週")
	check(_texts(shell.screen).contains("第 2 週"), "第 2 週")
	check_eq(_stored().state.week, 2, "已自動保存")
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "可以返回工作室")
	_tap(shell, "ScheduleButton")
	check_eq(shell.current_route(), Routes.SCHEDULE, "再進入行程")


## 讀檔的導向不受週報之後的導向影響：空的行程仍然由工作室開始。
func test_loading_an_empty_week_still_opens_the_studio() -> void:
	var shell: AppShell = await _planned({})
	check_eq(Routes.for_progress(_session(shell)), Routes.OFFICE, "空行程")
	check_eq(Routes.after_report(_session(shell)), Routes.SCHEDULE, "週報之後")
	_session(shell).set_slot(0, "vocal")
	check_eq([Routes.for_progress(_session(shell)), Routes.after_report(_session(shell))], [Routes.SCHEDULE, Routes.SCHEDULE], "排到一半")
	for phase: Array in [[GameState.Phase.FINISHED, Routes.ENDING], [GameState.Phase.REPORT, Routes.REPORT], [GameState.Phase.SCOUTING, Routes.OFFICE]]:
		_session(shell).state.phase = phase[0]
		check_eq(Routes.after_report(_session(shell)), phase[1], "正式階段優先")


## 連按、換場途中再按、按住確認鍵，都只結算一次，而且一定停在週報。
func test_repeated_input_runs_once() -> void:
	var shell: AppShell = await _planned()
	shell.context.motion.instant = false
	_tap(shell, "StartButton")
	(_node(shell, "RunButton") as Button).pressed.emit()
	check_eq(_ledger(shell), 0, "連點的第二下落在執行上，不會執行")
	await _until_ready(shell)
	var button: Button = _node(shell, "RunButton")
	button.grab_focus()
	for count: int in 5:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = true
		event.echo = count > 0
		_viewport.push_input(event)
	if is_instance_valid(button):
		button.pressed.emit()
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await ScreenGallery.settled(shell)
	check_eq([shell.current_route(), _ledger(shell), _session(shell).state.week], [Routes.REPORT, 1, 1], "只結算一次")


## 一般連點的節奏：第二下在切換保護內按下，保護結束後才放開。滑鼠、觸控與確認鍵都不能因此執行沒看過的預覽。
func test_a_slow_double_tap_never_runs_the_week() -> void:
	for with_key: bool in [false, true]:
		var shell: AppShell = await _planned()
		shell.context.motion.instant = false
		var start: Button = _node(shell, "StartButton")
		start.grab_focus()
		var at: Vector2 = start.get_global_rect().get_center()
		_push(with_key, at, true)
		_push(with_key, at, false)
		check(_is_shown(shell, "Preview"), "打開預覽")
		await _pause(100)
		_push(with_key, at, true)
		await _pause(180)
		_push(with_key, at, false)
		await ScreenGallery.settled(shell)
		check_eq([_ledger(shell), shell.current_route(), _is_shown(shell, "Preview")], [0, Routes.SCHEDULE, true], "%s：沒有執行" % ("確認鍵" if with_key else "點擊"))
		_push(with_key, (_node(shell, "RunButton") as Button).get_global_rect().get_center(), true)
		_push(with_key, (_node(shell, "RunButton") as Button).get_global_rect().get_center(), false)
		check_eq(_ledger(shell), 1, "之後重新按下可以執行")
		await ScreenGallery.settled(shell)
		await _reset()


## 破產確認剛打開時，連點的第二下不會讓它一閃就消失。
func test_the_confirmation_does_not_flash_away() -> void:
	var shell: AppShell = await _planned({}, 1000, 1)
	await _preview(shell)
	shell.context.motion.instant = false
	(_node(shell, "RunButton") as Button).grab_focus()
	_push(true, Vector2.ZERO, true)
	_push(true, Vector2.ZERO, false)
	await _pause(60)
	_push(true, Vector2.ZERO, true)
	await _pause(200)
	_push(true, Vector2.ZERO, false)
	check(shell.screen.modal.is_open() and _is_shown(shell, "Preview"), "說明還在")
	_push(true, Vector2.ZERO, true)
	_push(true, Vector2.ZERO, false)
	check(not shell.screen.modal.is_open() and _is_shown(shell, "Board") and _ledger(shell) == 0, "看過之後可以回去修改")


func _pause(milliseconds: int) -> void:
	var until: int = Time.get_ticks_msec() + milliseconds
	while Time.get_ticks_msec() < until:
		await tree.process_frame


func _push(with_key: bool, at: Vector2, pressed: bool) -> void:
	if with_key:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		_viewport.push_input(key)
		return
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = pressed
	_viewport.push_input(click)


## 換場途中不接受執行，否則結算了卻停在行程。
func test_nothing_runs_while_changing_screens() -> void:
	var shell: AppShell = await _planned()
	await _preview(shell)
	shell._changing = true
	shell.screen.accepts_back = false
	(_node(shell, "RunButton") as Button).pressed.emit()
	check_eq([_ledger(shell), shell.current_route()], [0, Routes.SCHEDULE], "沒有執行")
	shell._changing = false
	shell.screen.accepts_back = true
	_tap(shell, "RunButton")
	check_eq([_ledger(shell), shell.current_route()], [1, Routes.REPORT], "換場結束之後可以執行")


## 看著預覽時內容改變：不執行，換成最新的預覽並說明，要再確認一次。改成不能執行時回到行程。
func test_a_changed_week_is_previewed_again() -> void:
	var shell: AppShell = await _planned()
	await _preview(shell)
	_session(shell).set_slot(20, "drama")
	_tap(shell, "RunButton")
	check_eq([_ledger(shell), shell.current_route()], [0, Routes.SCHEDULE], "沒有執行")
	check(shell.screen.modal.is_open() and _text(shell, "NoticeTitle").contains("預覽"), "說明要重新確認：%s" % _text(shell, "NoticeTitle"))
	shell.screen.modal.close()
	check(_is_shown(shell, "Preview") and _texts(shell.screen).contains("演技"), "最新的預覽")
	await _until_ready(shell)
	_session(shell).state.plan.slots[2] = "removed_course"
	_tap(shell, "RunButton")
	check(_ledger(shell) == 0 and _is_shown(shell, "Board") and (_node(shell, "StartButton") as Button).disabled, "回到行程並停用")
	shell.screen.modal.close()
	_session(shell).set_slot(2, Catalog.REST)
	shell.open(Routes.SCHEDULE, {}, true)
	await _preview(shell)
	_tap(shell, "RunButton")
	check_eq(_ledger(shell), 1, "重新確認之後執行")


## 別的地方已經結算時，直接到正式階段的畫面，不留在行程。
func test_a_settled_week_goes_to_its_report() -> void:
	var shell: AppShell = await _planned()
	await _preview(shell)
	_session(shell).commit_week(_session(shell).current_plan())
	_tap(shell, "RunButton")
	check_eq([_ledger(shell), shell.current_route()], [1, Routes.REPORT], "週報")


# ---- 破產確認

func test_only_a_certain_bankruptcy_asks_again() -> void:
	# [行程, 資金, 已負債週數, 前提, 是否確認]
	for sample: Array in [
		[{}, 60000, 0, null, false], [{}, 1000, 0, GameFrame.new(60000, 9, 3), false], [{}, 1000, 0, null, false], [HARD, 60000, 0, null, false], [{"vocal": [0, 3, 6, 9]}, 60000, 0, null, false],
		[{}, 1000, 0, GameFrame.new(60000, 1, 1), false], [{}, 1000, 1, null, true], [{}, 1000, 1, GameFrame.new(60000, 1, 1), true], [{}, 1000, 0, GameFrame.new(60000, 4, 0), true],
	]:
		var shell: AppShell = await _planned(sample[0], sample[1], sample[2], sample[3])
		await _preview(shell)
		_tap(shell, "RunButton")
		check_eq([shell.screen.modal.is_open(), _ledger(shell)], [sample[4], int(not sample[4])], "%s" % [sample])
		await _reset()


func test_the_bankruptcy_confirmation() -> void:
	var shell: AppShell = await _planned({"vocal": [0]}, 1000, 1)
	await _preview(shell)
	check(_viewport.gui_get_focus_owner() == _node(shell, "EditButton"), "確定破產時，預設停在回去修改")
	_tap(shell, "RunButton")
	check_eq([_text(shell, "NoticeTitle"), _text(shell, "NoticeBody"), _text(shell, "NoticeCloseButton"), _text(shell, "NoticeConfirmButton")], ["這週結束後公司將會破產",
		"結算後公司將負債 7,000 元，已超過負債寬限。\n執行後，本局遊戲將結束。\n你可以回去調整行程，增加收入或減少支出。", "回去修改", "仍要執行"], "正式文字")
	check(_viewport.gui_get_focus_owner() == _node(shell, "NoticeCloseButton") and (_node(shell, "NoticeConfirmButton") as Button).theme_type_variation == &"DangerButton", "預設焦點與危險樣式")
	_tap(shell, "NoticeCloseButton")
	check(_ledger(shell) == 0 and _is_shown(shell, "Board") and _plan(shell).size() == 1, "回到行程，什麼都沒有改變")
	await tree.process_frame
	await _until_ready(shell)
	await _preview(shell)
	_tap(shell, "RunButton")
	await _back(shell)
	check(_ledger(shell) == 0 and _is_shown(shell, "Preview"), "返回鍵只關閉視窗")
	await _until_ready(shell)
	_tap(shell, "RunButton")
	var confirm: Button = _node(shell, "NoticeConfirmButton")
	confirm.pressed.emit()
	if is_instance_valid(confirm):
		confirm.pressed.emit()
	check_eq([_ledger(shell), shell.current_route(), _session(shell).is_bankrupt()], [1, Routes.REPORT, true], "確認之後只結算一次")
	_tap(shell, "NextButton")
	check_eq(shell.current_route(), Routes.ENDING, "破產結局")


## 視窗開著的時候行程改變，按下仍要執行也不會執行沒看過的內容。
func test_the_confirmation_is_not_a_blank_cheque() -> void:
	var shell: AppShell = await _planned({}, 1000, 1)
	await _preview(shell)
	_tap(shell, "RunButton")
	_session(shell).set_slot(0, "vocal")
	_tap(shell, "NoticeConfirmButton")
	check_eq([_ledger(shell), shell.current_route()], [0, Routes.SCHEDULE], "沒有執行")
	check(_is_shown(shell, "Preview") and shell.screen.modal.is_open(), "最新的預覽與說明")


## 預覽的內容被改成沒有破產時，不會略過確認：不執行，換回真正的預覽，仍然要確認。
func test_an_edited_preview_cannot_skip_the_confirmation() -> void:
	var shell: AppShell = await _planned({}, 1000, 1)
	await _preview(shell)
	shell.screen._preview.outlook.is_bankrupt = false
	_tap(shell, "RunButton")
	check_eq([_ledger(shell), shell.current_route()], [0, Routes.SCHEDULE], "沒有執行")
	if shell.current_route() != Routes.SCHEDULE:
		return
	check_eq(_text(shell, "NoticeTitle"), PreviewWords.CHANGED_TITLE, "說明要重新確認")
	shell.screen.modal.close()
	check(_text(shell, "ForecastLabel").contains("公司將會破產"), "真正的預覽")
	await _until_ready(shell)
	_tap(shell, "RunButton")
	check_eq([_ledger(shell), _text(shell, "NoticeTitle")], [0, PreviewWords.BANKRUPT_TITLE], "仍然要確認")
	_tap(shell, "NoticeConfirmButton")
	check_eq(_ledger(shell), 1, "確認之後才執行")


# ---- 不合法的行程

func test_an_illegal_week_cannot_be_previewed() -> void:
	for layout: Array in CANVASES:
		var shell: AppShell = await _planned()
		_session(shell).state.plan.slots[2] = "removed_course"
		_session(shell).state.plan.slots[20] = "another_removed"
		_resize(layout)
		shell.open(Routes.SCHEDULE, {}, true)
		await tree.process_frame
		await tree.process_frame
		var label: String = "%s" % [layout]
		check((_node(shell, "StartButton") as Button).disabled, "%s：停用" % label)
		check(_text(shell, "CashLabel").contains("請先修正標示的行程，才能預覽這週。"), "%s：說明：%s" % [label, _text(shell, "CashLabel")])
		check_eq((shell.screen.safe_area as Control).size, Vector2(layout[0]), "%s：沒有撐開" % label)
		var counts: String = ScheduleWords.counts(_session(shell))
		check(counts.contains("停辦活動 2") and counts.count("停辦活動") == 1, "%s：合併相同的名稱：%s" % [label, counts])
		check_eq(_session(shell).current_plan().action_at(2), "removed_course", "%s：原始活動不變" % label)
		for ability: String in Abilities.IDS:
			check(_text(shell, "Lessons/%s" % ability).ends_with("—/3"), "%s：不知道的堂數：%s" % [label, _text(shell, "Lessons/%s" % ability)])
		_session(shell).set_slot(2, Catalog.REST)
		_session(shell).set_slot(20, Catalog.REST)
		shell.open(Routes.SCHEDULE, {}, true)
		check(not (_node(shell, "StartButton") as Button).disabled and _text(shell, "Lessons/sing").contains("3/3"), "%s：修正之後恢復" % label)
		await _reset()


## 各種類的格數加起來一定是 21，同一格不會重複計數。
func test_merged_counts_still_add_up() -> void:
	var shell: AppShell = await _planned()
	for slot: int in [2, 5, 8]:
		_session(shell).state.plan.slots[slot] = "removed_%d" % (slot % 2)
	var total: int = 0
	for part: String in ScheduleWords.counts(_session(shell)).split("・"):
		total += part.get_slice(" ", part.get_slice_count(" ") - 1).to_int()
	check_eq(total, WeekPlan.SLOT_COUNT, "21 格")


## 已經結算的行程畫面因為畫布改變而重畫時，沒有任何問題格可以指出，也不會出錯。
func test_a_stale_schedule_can_be_redrawn() -> void:
	var shell: AppShell = await _planned()
	_session(shell).commit_week(_session(shell).current_plan())
	_viewport.size = Vector2i(1113, 626)
	await tree.process_frame
	check((_node(shell, "StartButton") as Button).disabled and not _text(shell, "CashLabel").contains("標示"), "不說要修正標示的行程：%s" % _text(shell, "CashLabel"))


# ---- 草稿與保存

func test_the_draft_is_saved_before_the_preview() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _planned({}, 60000, 0, null, files)
	_choose(shell, 0, "vocal")
	check(_stored().current_plan().slots.is_empty(), "逐格安排時不寫入")
	await _until_ready(shell)
	await _preview(shell)
	check_eq(_stored().current_plan().slots, {0: "vocal"} as Dictionary[int, String], "進入預覽時保存")
	check(not _is_shown(shell, "DraftLabel"), "已經保存，不提醒")
	var writes: int = files.writes
	_tap(shell, "EditButton")
	await _until_ready(shell)
	await _preview(shell)
	check_eq(files.writes, writes, "沒有變動就不重寫")


## 草稿存不進去時仍可繼續，但一直看得到還沒保存。提醒不會蓋掉破產確認，結算之後由週報接手。
func test_a_failed_draft_is_told_but_never_blocks() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	# 開局 1,000 元、沒有寬限的一局：第一週就會破產，內容合法，存得進去。
	var shell: AppShell = await _planned({}, 1000, 0, GameFrame.new(1000, 4, 0), files)
	shell.context.service.autosave()
	files.is_broken = true
	_choose(shell, 0, "shift")
	await _until_ready(shell)
	_tap(shell, "StartButton")
	await tree.process_frame
	check(shell.screen.modal.is_open() and _text(shell, "NoticeTitle") == "自動存檔失敗", "說明失敗")
	shell.screen.modal.close()
	await tree.process_frame
	await _until_ready(shell)
	check(_text(shell, "DraftLabel").contains("還沒保存"), "固定顯示：%s" % _text(shell, "DraftLabel"))
	_tap(shell, "RunButton")
	shell.context.service.flush_progress()
	await tree.process_frame
	await tree.process_frame
	check_eq(_text(shell, "NoticeTitle"), "這週結束後公司將會破產", "破產確認沒有被蓋掉")
	_tap(shell, "NoticeConfirmButton")
	check_eq([_ledger(shell), shell.current_route()], [1, Routes.REPORT], "仍可執行")
	check(_is_shown(shell, "UnsavedButton"), "週報顯示還沒保存")
	var cash: int = _session(shell).state.cash
	files.is_broken = false
	shell.context.service.flush_progress()
	check_eq([_session(shell).state.cash, _ledger(shell), _stored().state.phase, _stored().state.cash], [cash, 1, GameState.Phase.REPORT, cash], "補存不會再結算")


## 破產確認開著時才第一次存檔失敗：提醒等確認關閉、換頁之後再說，不取代確認。
func test_a_new_failure_never_replaces_the_confirmation() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _planned({"shift": [0]}, 1000, 0, GameFrame.new(1000, 4, 0), files)
	shell.context.service.autosave()
	await _preview(shell)
	_tap(shell, "RunButton")
	files.is_broken = true
	shell.context.service.autosave()
	await tree.process_frame
	await tree.process_frame
	check_eq([_text(shell, "NoticeTitle"), _ledger(shell)], ["這週結束後公司將會破產", 0], "確認還在")
	_tap(shell, "NoticeCloseButton")


## 不同的失敗原因，說得到做得到的事。受保護的自動欄位再試也存不進去。
func test_the_unsaved_note_is_true_for_every_cause() -> void:
	for sample: Array in [[SaveResult.Cause.NO_SPACE, "再試著保存", true], [SaveResult.Cause.PROTECTED, "另存到其他欄位", false], [SaveResult.Cause.INVALID_STATE, "無法存檔", false]]:
		var shell: AppShell = await _planned()
		await _preview(shell)
		shell.context.service._copies.clear()
		shell.context.service.last_autosave = SaveResult.new(SaveResult.Status.IO_ERROR, "", sample[0])
		shell.context.service.autosaved.emit(shell.context.service.last_autosave)
		check(_text(shell, "DraftLabel").begins_with("行程還沒保存。") and _text(shell, "DraftLabel").contains(sample[1]), "%s" % _text(shell, "DraftLabel"))
		check_eq(_text(shell, "DraftLabel").contains("再試著保存"), sample[2], "%s" % _text(shell, "DraftLabel"))
		await _reset()


func test_the_unsaved_note_goes_away_after_a_retry() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _planned({}, 60000, 0, null, files)
	shell.context.service.autosave()
	files.is_broken = true
	_choose(shell, 0, "vocal")
	await _until_ready(shell)
	await _preview(shell)
	await tree.process_frame
	files.is_broken = false
	shell.context.service.flush_progress()
	check(not _is_shown(shell, "DraftLabel"), "存好之後不再提醒")


# ---- 版面與鍵盤

## 每一種內容在每一種螢幕都不撐開，換大字模式時停在預覽並重排。
func test_the_preview_fits_every_screen() -> void:
	var everything: Dictionary = {"vocal": [0, 3, 6, 9], "drama": [1, 4], "posture": [7, 10], "rhythm_basics": [13, 16], "speech_basics": [2, 5], "idea_sparks": [8, 11], "shift": [12, 15, 18]}
	# 四種停課原因同時出現，是右欄最長的情況，只有測試資料走得到。
	var every_reason: Dictionary = {"pop_singing": [0], "scene_acting": [1], "vocal": [2, 3], "drama": [4, 5], "posture": [6, 7], "rhythm_basics": [8, 9, 10], "speech_basics": [11, 12, 13, 14], "songwriting": [15], "idea_sparks": [16, 17, 18]}
	for sample: Array in [[every_reason, 12000, 0, null], [everything, 9000, 0, null], [HARD, 60000, 0, null], [everything, 5000, 1, null], [{}, 1000, 0, null], [EXAMPLE, 60000, 0, GameFrame.new(60000, 1, 1)]]:
		var shell: AppShell = await _planned(sample[0], sample[1], sample[2], sample[3])
		if sample[0] == every_reason:
			_session(shell).state.artist.fatigue = 79
			_session(shell).state.candidates["mu"].potential.caps["charm"] = _session(shell).state.artist.abilities["charm"]
			check(_session(shell).summary_of(_session(shell).preview(_session(shell).current_plan())).stops.size() >= 4, "四種原因：%s" % [_session(shell).summary_of(_session(shell).preview(_session(shell).current_plan())).stops.map(ReportWords.stop)])
		await _preview(shell)
		for layout: Array in CANVASES + [[Vector2i(1280, 720), 0]]:
			_resize(layout)
			await tree.process_frame
			await tree.process_frame
			var area: Control = shell.screen.safe_area
			check(_is_shown(shell, "Preview"), "%s：停在預覽" % [layout])
			check_eq(area.size, Vector2(layout[0]), "%s：沒有撐開" % [layout])
			var inside: Rect2 = Rect2(Vector2(layout[1], 0), Vector2(layout[0]) - Vector2(layout[1] * 2, 0))
			for node: Node in (_node(shell, "Preview") as Control).find_children("*", "Label", true, false):
				if (node as Control).is_visible_in_tree():
					# 小數的捨入不算超出。
					check(inside.grow(1.0).encloses((node as Control).get_global_rect()), "%s：「%s」在畫面內" % [layout, node.get("text")])
		await _reset()


func test_the_preview_works_with_the_keyboard() -> void:
	var shell: AppShell = await _planned()
	(_node(shell, "StartButton") as Button).grab_focus()
	await _press_enter()
	await _until_ready(shell)
	check(_viewport.gui_get_focus_owner() == _node(shell, "RunButton"), "焦點在執行")
	for step: Array in [[KEY_LEFT, "EditButton"], [KEY_RIGHT, "RunButton"]]:
		await _press_key(step[0])
		check(_viewport.gui_get_focus_owner() == _node(shell, step[1]), "移到 %s" % step[1])
	await _press_enter()
	check_eq([_ledger(shell), shell.current_route()], [1, Routes.REPORT], "以確認鍵執行")


func _press_enter() -> void:
	await _press_key(KEY_ENTER)


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)
	await tree.process_frame
