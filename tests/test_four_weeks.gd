extends JourneyCase
## 四週完整流程：由標題、簽約、排程、預覽、執行、週報到首月結束，全部使用畫面上的按鈕。
## 只有最後一節使用測試專用的存檔，因為正式的開局玩不到那些情況。

const PLANS: Dictionary[String, Array] = {
	"mu": [
		{"shift": [0, 3, 6, 9, 12, 15], "vocal": [1, 7, 13], "idea_sparks": [4, 16], "posture": [10, 19]},
		{"shift": [0, 3, 6, 9, 12, 15], "speech_basics": [1, 7, 13], "vocal": [10, 16, 19, 4], "idea_sparks": [18]},
		{"vocal": [1, 2, 4], "speech_basics": [7, 8], "idea_sparks": [10, 13], "posture": [16, 17], "shift": [0, 3]},
		{"shift": [0, 6, 12], "vocal": [3, 9, 15], "drama": [18]},
	],
	"yuan": [
		{"shift": [0, 3, 6, 9, 12, 15], "drama": [1, 7, 13], "speech_basics": [4, 16], "posture": [10, 19]},
		{"shift": [0, 3, 6, 9, 12, 15], "drama": [4, 7, 10, 1], "posture": [13]},
		{"drama": [1, 2, 4], "posture": [7, 8], "speech_basics": [10, 14], "rhythm_basics": [16], "shift": [0, 3, 6]},
		{"drama": [0, 6, 12], "speech_basics": [3, 9, 15]},
	],
}
## 每週五堂課而沒有打工，第 4 週剛好首次負債。
const FEW_LESSONS: Dictionary = {"drama": [0, 6, 12], "speech_basics": [3, 9]}
## 每週九堂課而沒有打工：第 3 週負債，第 4 週破產。
const NINE_LESSONS: Dictionary = {"vocal": [0, 6, 12], "drama": [3, 9, 15], "posture": [18, 19, 20]}
## 種子 181：前兩週盡量排最貴的課而沒有打工，第 2 週負債，第 3 週破產。這是正式操作走得到最早的破產。
const EARLY_SEED: int = 181
const EARLY_WEEKS: Array[Dictionary] = [
	{0: "posture", 1: "speech_basics", 2: "idea_sparks", 3: "songwriting", 4: "songwriting", 6: "vocal", 8: "vocal", 9: "rhythm_basics", 11: "posture", 13: "speech_basics", 15: "rhythm_basics", 16: "rhythm_basics", 18: "drama", 20: "speech_basics"},
	{1: "songwriting", 5: "songwriting", 6: "songwriting", 7: "drama", 8: "rhythm_basics", 10: "rhythm_basics", 12: "drama", 14: "posture", 15: "posture", 17: "posture", 19: "speech_basics"},
	{},
]


func _finish(shell: AppShell, title_text: String, is_bankrupt: bool = false) -> void:
	check_eq([shell.current_route(), _session(shell).state.phase, _session(shell).is_bankrupt()], [Routes.ENDING, GameState.Phase.FINISHED, is_bankrupt], "結束")
	check_eq(_text(shell, "TitleLabel"), title_text, "結局")
	check_eq(_stored().state.phase, GameState.Phase.FINISHED, "結局已保存")


# ---- 主要流程

func test_a_whole_month_with_mu() -> void:
	await _play_a_month("mu", 0)


func test_a_whole_month_with_yuan() -> void:
	await _play_a_month("yuan", 0)


## 談到不同的公司分成，收入跟著改變，其他流程相同。
func test_a_whole_month_with_another_share() -> void:
	await _play_a_month("mu", 1)
	tear_down()
	await tree.process_frame
	await _play_a_month("yuan", 1)


func _play_a_month(id: String, raises: int) -> void:
	var shell: AppShell = await title()
	await sign_from_title(shell, id, raises)
	var share: int = _session(shell).state.artist.contract.company_share
	var cash: int = 60000
	for week: int in 4:
		var plan: Dictionary = PLANS[id][week]
		check(_texts(shell.screen).contains("第 %d 週" % (week + 1)), "第 %d 週的行程" % (week + 1))
		arrange(shell, plan)
		run_week(shell)
		# 另外以紀錄核對收支：打工一格 5,000 元，真正進行的才有收入與費用。
		var report: WeekReport = _session(shell).settled_outlook().report
		var held: int = report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat != "").size()
		check_eq(report.income, report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.action_id == "shift").size() * 5000 * share / 100, "收入依公司分成")
		cash += report.income - held * 1500 - 8000
		check_eq([report.action_cost, _session(shell).state.cash], [held * 1500, cash], "第 %d 週的收支" % (week + 1))
		next_week(shell)
	_finish(shell, "星途的第一步")
	check(_text(shell, "StoryLabel").contains(_session(shell).catalog.artists[id].name), "結局提到藝人")
	print_log("%s %d%%" % [id, share])


## 疲勞停課、課程超額與能力升級都在正式的四週裡發生過。
func test_the_formal_month_covers_the_main_events() -> void:
	var reasons: Dictionary = {}
	var promoted: int = 0
	var slowed: int = 0
	for id: String in PLANS:
		var session: GameSession = GameSession.new_game(ContentLoader.load_catalog().catalog, 42)
		Scout.sign(session, id, 60)
		for plan: Dictionary in PLANS[id]:
			for activity: String in plan:
				for slot: int in plan[activity]:
					session.set_slot(slot, activity)
			session.commit_preview(session.preview_week())
			var report: WeekReport = session.settled_outlook().report
			slowed += report.slowed.size()
			promoted += session.growth_of(report).filter(func(each: AbilityGrowth) -> bool: return each.is_promoted()).size()
			for entry: LedgerEntry in report.interrupted:
				reasons[entry.reason] = true
			session.close_report()
	check(reasons.has(LedgerEntry.Reason.WEEKLY_LIMIT) and reasons.has(LedgerEntry.Reason.EXHAUSTED), "超額與太累：%s" % [reasons.keys()])
	check(promoted > 0 and slowed > 0, "升級 %d 次，太累而成長減少 %d 堂" % [promoted, slowed])


# ---- 其他結局

func test_a_month_of_rest() -> void:
	var shell: AppShell = await title()
	await sign_from_title(shell, "mu")
	for week: int in 4:
		run_week(shell)
		next_week(shell)
	_finish(shell, "星途的第一步")
	check_eq(_session(shell).state.cash, 28000, "只付租金")
	check(not _text(shell, "StoryLabel").contains("練習"), "沒有練習過，不說每一次練習")
	print_log("全部休息")


func test_first_debt_in_the_last_week() -> void:
	var shell: AppShell = await title()
	await sign_from_title(shell, "yuan")
	for week: int in 4:
		arrange(shell, FEW_LESSONS)
		run_week(shell)
		next_week(shell)
	_finish(shell, "夢想仍在繼續")
	check_eq(_session(shell).state.cash, -2000, "第 4 週首次負債，不算破產")
	print_log("第四週首次負債")


func test_an_early_bankruptcy() -> void:
	var shell: AppShell = await title(EARLY_SEED)
	await sign_from_title(shell, "mu")
	for week: int in 3:
		arrange_in_order(shell, EARLY_WEEKS[week])
		run_week(shell, week == 2)
		check_eq(_session(shell).settled_outlook().standing(), [WeekOutlook.Standing.SAFE, WeekOutlook.Standing.LAST_CHANCE, WeekOutlook.Standing.BANKRUPT][week], "第 %d 週的處境" % (week + 1))
		next_week(shell)
	_finish(shell, "暫時落幕的星途", true)
	print_log("第 3 週破產")


func test_bankruptcy_in_the_last_week() -> void:
	var shell: AppShell = await title()
	await sign_from_title(shell, "mu")
	for week: int in 4:
		# 第 3 週負債之後沒有錢排課，只能休息。
		arrange(shell, NINE_LESSONS if week < 3 else {})
		run_week(shell, week == 3)
		next_week(shell)
	_finish(shell, "暫時落幕的星途", true)
	check_eq(_session(shell).state.week, 4, "第 4 週")
	print_log("第 4 週破產")


## 每週十堂課而沒有打工：第 3 週的錢只夠九堂，最後一堂改成休息。預覽與週報都說明，接著第 4 週破產。
func test_running_out_of_money_in_the_third_week() -> void:
	var lessons: Dictionary = NINE_LESSONS.duplicate()
	lessons["speech_basics"] = [1]
	# 由後往前排：先排的在一週的後面，前面的課排入之後才會輪到它沒有錢。
	var backwards: Dictionary = {}
	for slot: int in range(WeekPlan.SLOT_COUNT - 1, -1, -1):
		for id: String in lessons:
			if slot in lessons[id]:
				backwards[slot] = id
	var shell: AppShell = await title()
	await sign_from_title(shell, "mu")
	for week: int in 4:
		arrange_in_order(shell, backwards if week < 3 else {})
		if week == 2:
			_tap(shell, "StartButton")
			check(_texts(shell.screen).replace("\u00a0", " ").contains("資金不足 1 格"), "預覽說明沒有錢上課")
			_tap(shell, "EditButton")
		run_week(shell, week == 3)
		if week == 2:
			check(_text(shell, "DaysFact").contains("1 格"), "週報說明停了一格")
			check_eq(_session(shell).settled_outlook().report.interrupted.map(func(entry: LedgerEntry) -> LedgerEntry.Reason: return entry.reason), [LedgerEntry.Reason.NO_CASH], "只有最後一堂")
		next_week(shell)
	_finish(shell, "暫時落幕的星途", true)
	print_log("資金不足")


# ---- 中斷與恢復

## 每週在預覽、週報與下一週的行程各突然關閉一次，由標題讀回接著玩。結果與沒有中斷時完全相同。
func test_a_month_with_interruptions_ends_the_same() -> void:
	for id: String in PLANS:
		var ends: Array = []
		for is_interrupted: bool in [false, true]:
			var shell: AppShell = await title()
			await sign_from_title(shell, id)
			for week: int in 4:
				arrange(shell, PLANS[id][week])
				if is_interrupted:
					_tap(shell, "StartButton")
					var seen: WeekPreview = _session(shell).preview_week()
					shell = await restart(shell)
					check_eq([shell.current_route(), _session(shell).state.week], [Routes.SCHEDULE, week + 1], "預覽時關閉，讀回同一份行程")
					check(_session(shell).preview_week() != null and _session(shell).preview_week().matches(seen), "預覽相同")
				run_week(shell)
				if is_interrupted:
					shell = await restart(shell)
					check_eq([shell.current_route(), _session(shell).state.ledger.size()], [Routes.REPORT, week + 1], "週報時關閉，不會再結算")
				next_week(shell)
				if is_interrupted:
					shell = await restart(shell)
					# 空的行程讀回時由工作室開始。
					check_eq(shell.current_route(), Routes.ENDING if week == 3 else Routes.OFFICE, "下一週開始時關閉")
					if week < 3:
						_tap(shell, "ScheduleButton")
			# 整份存檔的內容，除了存檔時間以外都相同，包含主亂數。
			ends.append(JSON.stringify(SaveCodec.encode(_session(shell), 0, "")))
			tear_down()
			await tree.process_frame
		check(ends[1] == ends[0], "%s：中斷與否的結果相同" % id)


# ---- 大字、瀏海與鍵盤

func test_a_month_with_large_text_and_a_notch() -> void:
	var shell: AppShell = await title()
	SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)
	_viewport.size = Vector2i(1113, 626)
	await sign_from_title(shell, "yuan")
	for week: int in 4:
		arrange(shell, PLANS["yuan"][week])
		_tap(shell, "StartButton")
		await tree.process_frame
		await tree.process_frame
		check_eq((shell.screen.safe_area as Control).size, Vector2(1113, 626), "第 %d 週：預覽沒有撐開" % (week + 1))
		_tap(shell, "EditButton")
		run_week(shell)
		await tree.process_frame
		await tree.process_frame
		check_eq((shell.screen.safe_area as Control).size, Vector2(1113, 626), "第 %d 週：週報沒有撐開" % (week + 1))
		next_week(shell)
	_finish(shell, "星途的第一步")


## 簽約之後只用方向鍵與確認鍵，不點任何按鈕：每週排一格打工，走到首月結束。
func test_a_month_with_only_the_keyboard() -> void:
	var shell: AppShell = await title()
	await sign_from_title(shell, "mu")
	await tree.process_frame
	await tree.process_frame
	for week: int in 4:
		for step: String in [_slot(week), _card("shift"), "ConfirmButton", "StartButton", "RunButton", "NextButton"]:
			await _press_with_keys(shell, step)
	_finish(shell, "星途的第一步")
	check_eq([_session(shell).state.ledger.size(), _session(shell).state.cash], [4, 28000 + 4 * _session(shell).state.ledger[1][0].income], "四週都執行了")


## 由目前的焦點以方向鍵走到按鈕，再按確認鍵。
func _press_with_keys(shell: AppShell, path: String) -> void:
	await tree.process_frame
	await tree.process_frame
	var target: Control = _node(shell, path)
	var start: Control = _viewport.gui_get_focus_owner()
	check(target != null and start != null, "%s：有預設焦點" % path)
	if target == null or start == null:
		return
	var came: Dictionary = {start: []}
	var queue: Array[Control] = [start]
	for from: Control in queue:
		if from == target:
			break
		for step: Array in [[SIDE_LEFT, KEY_LEFT], [SIDE_TOP, KEY_UP], [SIDE_RIGHT, KEY_RIGHT], [SIDE_BOTTOM, KEY_DOWN]]:
			var next: Control = from.find_valid_focus_neighbor(step[0])
			if next and not came.has(next):
				came[next] = came[from] + [step[1]]
				queue.append(next)
	check(came.has(target), "%s：方向鍵走得到" % path)
	for key: Key in came.get(target, []) + [KEY_ENTER]:
		if key == KEY_ENTER:
			check(_viewport.gui_get_focus_owner() == target, "%s：焦點在按鈕上" % path)
		for pressed: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = key
			event.pressed = pressed
			_viewport.push_input(event)


# ---- 測試專用的存檔：正式的開局玩不到這些情況

func _load_bytes(bytes: PackedByteArray) -> AppShell:
	var shell: AppShell = await title()
	_gallery.store.delete(AUTO)
	var file: FileAccess = FileAccess.open(_gallery.store.path(ONE), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	_tap(shell, "LoadButton")
	_tap(shell, "Tickets/Ticket%d" % ONE)
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeConfirmButton")
	return shell


func _start_with(cash: int, final_week: int, grace: int, plan: Dictionary = {}) -> PackedByteArray:
	var rules: Catalog = ContentLoader.load_catalog().catalog
	rules.starting_cash = cash
	rules.final_week = final_week
	rules.debt_grace_weeks = grace
	var session: GameSession = GameSession.new_game(rules, 42)
	Scout.sign(session, "mu", 60)
	session.state.plan.slots.assign(plan)
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, SaveCodec.encode(session, 1000, "0.0.1"))


## 測試資料：已經不存在的活動與超過上限的打工。逐格修正之後才能預覽與執行。
func test_an_old_illegal_week_is_fixed_and_run() -> void:
	var plan: Dictionary[int, String] = {0: "shift", 1: "shift", 2: "shift", 3: "shift", 4: "shift", 5: "shift", 6: "shift", 20: "removed_course"}
	var shell: AppShell = await _load_bytes(_start_with(60000, 4, 1, plan))
	check_eq(shell.current_route(), Routes.SCHEDULE, "讀回行程")
	check((_node(shell, "StartButton") as Button).disabled and _text(shell, "CashLabel") == PreviewWords.ILLEGAL, "不能預覽")
	_choose(shell, 20, "vocal")
	check((_node(shell, "StartButton") as Button).disabled, "還有一格")
	_choose(shell, 6, "rest")
	run_week(shell)
	check_eq(_session(shell).state.ledger[1].filter(func(entry: LedgerEntry) -> bool: return entry.action_id == "shift").size(), 6, "六格打工")
	next_week(shell)


## 測試資料：最後一週不是第 4 週、寬限不同與第 1 週就破產的局。週次與文字都依這一局的前提。
func test_other_premises_are_respected() -> void:
	# [開局現金, 最後一週, 寬限, 依序每週的提示]
	for sample: Array in [
		[60000, 2, 1, ["", "最後一週"]], [60000, 6, 1, ["", "", "", "", "", "最後一週"]], [5000, 4, 0, ["公司將會破產"]], [5000, 4, 1, ["下週若仍有負債", "公司將會破產"]], [5000, 9, 2, ["記得安排收入", "下週若仍有負債", "公司將會破產"]],
	]:
		var shell: AppShell = await _load_bytes(_start_with(sample[0], sample[1], sample[2]))
		if shell.current_route() == Routes.OFFICE:
			_tap(shell, "ScheduleButton")
		for week: int in sample[3].size():
			var expected: String = sample[3][week]
			_tap(shell, "StartButton")
			var words: String = _text(shell, "ForecastLabel").replace("\n", "")
			check((words.is_empty() if expected.is_empty() else words.contains(expected)), "%s 第 %d 週：%s" % [sample, week + 1, words])
			check_eq(_texts(shell.screen).contains("下週"), not _session(shell).preview_week().outlook.is_final, "最後一週不提下週")
			_tap(shell, "EditButton")
			run_week(shell, _session(shell).preview_week().outlook.is_bankrupt)
			next_week(shell)
		check_eq(shell.current_route(), Routes.ENDING, "%s：結束" % [sample])
		tear_down()
		await tree.process_frame


## 凍結的第 10 版與第 11 版存檔：讀取、執行接下來的一週並保存，結果與預覽相同。
func test_older_and_current_saves_can_be_run() -> void:
	for name: String in ["schema_10_planning_mu.json", "schema_10_planning_yuan.json", "schema_10_signed_mu.json", "schema_10_from_9_overfull_mu.json", "schema_11_frame_planning_week_5.json", "schema_11_from_10_planning_mu.json", "schema_11_from_10_debt_mu.json"]:
		var shell: AppShell = await _load_bytes(FileAccess.get_file_as_bytes("res://tests/fixtures/saves/" + name))
		if shell.current_route() == Routes.REPORT:
			next_week(shell)
		if shell.current_route() == Routes.OFFICE:
			_tap(shell, "ScheduleButton")
		check_eq(shell.current_route(), Routes.SCHEDULE, "%s：行程" % name)
		if shell.current_route() != Routes.SCHEDULE:
			continue
		run_week_from_save(shell, name)
		tear_down()
		await tree.process_frame


func run_week_from_save(shell: AppShell, name: String) -> void:
	var session: GameSession = _session(shell)
	var pages: int = session.state.ledger.size()
	_tap(shell, "StartButton")
	var preview: WeekPreview = session.preview_week()
	_tap(shell, "RunButton")
	if preview.outlook.is_bankrupt:
		_tap(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), session.state.ledger.size()], [Routes.REPORT, pages + 1], "%s：執行" % name)
	compare(preview.outlook, session.settled_outlook(), name)
	check_eq([_stored().state.phase, _stored().state.cash], [GameState.Phase.REPORT, session.state.cash], "%s：已保存" % name)
