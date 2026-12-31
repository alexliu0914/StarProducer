extends ScheduleCase
## 週報、首月結束與破產的畫面：由讀檔進入、內容來自正式查詢、出口、返回鍵、連點，以及還沒保存時的處理。

const SAMPLES: String = "res://tests/fixtures/saves/"
const TWO: SaveStore.Slot = SaveStore.Slot.MANUAL_2
const PAGES: Array[String] = ["Abilities", "Money", "Fatigue", "Days"]
const GOOD: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "speech_basics": [1, 7, 13], "vocal": [4, 10, 16, 19], "idea_sparks": [18]}
const HARD: Dictionary[String, Array] = {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]}


## 只讓自動槽失敗，手動欄位照常。
class AutoFaults extends SaveFiles:
	var is_broken: bool = false
	var is_full: bool = false
	var breaks_everything: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if is_broken and (breaks_everything or path.contains("auto")) else super(path, bytes)

	func free_space(path: String) -> int:
		return 10 if is_full else super(path)


func _plan_week(shell: AppShell, week: Dictionary) -> void:
	for id: String in week:
		for slot: int in week[id]:
			check_eq(_session(shell).set_slot(slot, id), GameSession.Outcome.OK, "%s %d" % [id, slot])


func _commit(shell: AppShell) -> void:
	check_eq(_session(shell).commit_week(_session(shell).current_plan()), GameSession.Outcome.OK, "結算")


## 正式規則結算 weeks 週，停在最後一週的週報。
func _report(week: Dictionary = GOOD, weeks: int = 1, files: SaveFiles = null, artist_id: String = "mu") -> AppShell:
	var shell: AppShell = await _signed(artist_id, files)
	for count: int in weeks:
		if count > 0:
			_session(shell).close_report()
		_plan_week(shell, week)
		_commit(shell)
	shell.open(Routes.for_progress(_session(shell)), {}, true)
	return shell


func _load_sample(name: String) -> AppShell:
	var shell: AppShell = await _signed()
	_gallery.store.delete(AUTO)
	var file: FileAccess = FileAccess.open(_gallery.store.path(ONE), FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(SAMPLES + name))
	file.close()
	shell.open(Routes.SAVES, {}, true)
	(shell.screen.get_node("%%Tickets/Ticket%d" % ONE) as Button).pressed.emit()
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeConfirmButton")
	return shell


## 存到「貳」。畫廊準備的內容要先確認覆蓋。
func _save_to_two(shell: AppShell) -> void:
	(shell.screen.get_node("%%Tickets/Ticket%d" % TWO) as Button).pressed.emit()
	if _is_shown(shell, "NoticeConfirmButton"):
		_tap(shell, "NoticeConfirmButton")


func _is_shown(shell: AppShell, name: String) -> bool:
	var node: CanvasItem = shell.screen.get_node_or_null("%" + name)
	return node != null and node.is_visible_in_tree()


func _shown_texts(shell: AppShell) -> String:
	var parts: PackedStringArray = []
	for node: Node in shell.screen.find_children("*", "", true, false):
		if (node is Label or node is Button) and (node as Control).is_visible_in_tree():
			parts.append(node.get("text"))
	return "\n".join(parts)


# ---- 由進度決定畫面

func test_loading_opens_the_screen_of_the_phase() -> void:
	for sample: Array in [
		["schema_10_report_mu.json", Routes.REPORT], ["schema_11_frame_report_week_4.json", Routes.REPORT], ["schema_11_from_10_report_mu.json", Routes.REPORT],
		["schema_10_finished_mu.json", Routes.ENDING], ["schema_10_bankrupt_mu.json", Routes.ENDING], ["schema_10_bankrupt_early_mu.json", Routes.ENDING],
		["schema_11_frame_finished_week_6.json", Routes.ENDING], ["schema_11_frame_bankrupt_week_1.json", Routes.ENDING],
		["schema_10_planning_mu.json", Routes.SCHEDULE], ["schema_10_signed_mu.json", Routes.OFFICE], ["schema_10_scouting.json", Routes.OFFICE],
	]:
		var shell: AppShell = await _load_sample(sample[0])
		check_eq(shell.current_route(), sample[1], "%s" % sample[0])
		check(not _shown_texts(shell).contains("還沒有開放"), "%s：沒有死路" % sample[0])
		check(_gallery.store.load_slot(AUTO, shell.context.content.catalog).session == null, "%s：只是觀看，不寫入自動槽" % sample[0])
		if sample[1] in [Routes.REPORT, Routes.ENDING]:
			check(not _is_shown(shell, "UnsavedButton"), "%s：讀取的欄位裡有同一份，不說還沒保存" % sample[0])
		tear_down()
		await tree.process_frame


# ---- 週報的內容

func test_the_report_shows_the_official_result() -> void:
	var shell: AppShell = await _report()
	var session: GameSession = _session(shell)
	var report: WeekReport = session.settled_outlook().report
	var lead: AbilityGrowth = session.summary_of(report).highlights[0]
	var shown: String = _shown_texts(shell)
	check(_text(shell, "HeadlineLabel").contains("口才") and _text(shell, "HeadlineLabel").contains(lead.grade_after), "升級的能力：%s" % _text(shell, "HeadlineLabel"))
	for part: String in ["%d → %d" % [lead.before, lead.after], "+%d" % lead.gain(), "江沐禾", "第 1 週", "歌藝 +%d" % report.ability_gains["sing"]]:
		check(shown.contains(part), "第一層有「%s」" % part)
	for found: Traits.Trait in session.discoveries(1):
		check(shown.contains(found.name), "發現的天賦 %s" % found.name)
	check(_text(shell, "MoneyFact").contains(UiTokens.money(report.cash_end)) and _text(shell, "FatigueFact").contains(str(report.fatigue_end)) and _text(shell, "DaysFact").contains("1 格"), "三個重點直接寫出數字")
	_tap(shell, "AbilityFact")
	for growth: AbilityGrowth in session.growth_of(report):
		check(_shown_texts(shell).contains("%s %d → %d" % [Abilities.NAMES[growth.ability], growth.before, growth.after]), "%s 前後" % growth.ability)
	var radar: RadarChart = _node(shell, "Radar")
	check_eq(radar.series.map(func(each: RadarChart.Series) -> int: return each.values["speech"]), [lead.after, lead.before], "雷達圖：現在與上週")
	check_eq(radar.series[0].values, session.known_abilities("mu"), "六項都是現在的能力")
	await _back(shell)
	_tap(shell, "MoneyFact")
	for amount: int in [report.cash_start, report.income, report.action_cost, report.rent, report.cash_end]:
		check(_shown_texts(shell).contains(UiTokens.money(amount)), "收支 %d" % amount)
	await _back(shell)
	_tap(shell, "FatigueFact")
	check(_shown_texts(shell).contains(str(report.fatigue_peak)) and _shown_texts(shell).contains("下週"), "疲勞：最高與下週開始")
	await _back(shell)
	_tap(shell, "DaysFact")
	check(_shown_texts(shell).contains("這週上滿") and _shown_texts(shell).contains("× 基礎發聲") and _shown_texts(shell).contains("歌藝"), "停課的原因與格子：%s" % _shown_texts(shell))


## 切換重點與明細時，人物的位置、大小與表情都不動，也沒有換頁。
func test_the_person_never_moves_between_pages() -> void:
	for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1113, 626)]:
		var shell: AppShell = await _report()
		_viewport.size = canvas
		await tree.process_frame
		var person: CharacterView = _node(shell, "Character")
		var place: Array = [person.figure_rect(), person.expression, person.modulate, person.get_global_transform()]
		var screen: GameScreen = shell.screen
		for page: String in ["AbilityFact", "MoneyFact", "FatigueFact", "DaysFact"]:
			_tap(shell, page)
			check(not shell.transition.is_blocking(), "%s：不是換頁" % page)
			for frame: int in 3:
				check([person.figure_rect(), person.expression, person.modulate, person.get_global_transform()] == place, "%s：人物不動" % page)
				await tree.process_frame
			check(not _is_shown(shell, "Highlight"), "%s：換成明細" % page)
			_tap(shell, "HighlightButton")
			check(_is_shown(shell, "Highlight") and shell.screen == screen, "回到重點")
			await _until_ready(shell)
		tear_down()
		await tree.process_frame


## 每一種標題都有對應的說法，並列與多項升級也放得下。
func test_every_headline_has_words() -> void:
	# [標題, 行程, 能力, 疲勞, 現金, 應有的文字]
	for sample: Array in [
		[WeekSummary.Headline.PROMOTED, {"vocal": [0], "drama": [3]}, {"sing": 395, "act": 395}, 0, 60000, "歌藝與演技"],
		[WeekSummary.Headline.PROMOTED, {"vocal": [0], "drama": [3], "posture": [6]}, {"sing": 395, "act": 395, "charm": 395}, 0, 60000, "3 項能力"],
		[WeekSummary.Headline.IMPROVED, {"vocal": [0]}, {"sing": 320}, 0, 60000, "歌藝進步了"],
		[WeekSummary.Headline.IMPROVED, {"vocal": [0, 3], "drama": [6]}, {"sing": 320, "act": 320}, 0, 60000, "歌藝進步最多"],
		[WeekSummary.Headline.ACCUMULATED, {"vocal": [0]}, {"sing": 870}, 60, 60000, "不足 1 點"],
		[WeekSummary.Headline.ALL_STOPPED, {"vocal": [0]}, {}, 100, 60000, "都改成休息"],
		[WeekSummary.Headline.WORKED, {"shift": [0, 3]}, {}, 0, 60000, "2 格"],
		[WeekSummary.Headline.RESTED, {}, {}, 40, 60000, "40"],
		[WeekSummary.Headline.RESTED, {"shift": [0]}, {}, 100, 60000, "改成休息"],
	]:
		var shell: AppShell = await _signed()
		var state: GameState = _session(shell).state
		state.cash = sample[4]
		state.artist.fatigue = sample[3]
		for ability: String in sample[2]:
			state.artist.abilities[ability] = sample[2][ability]
			state.candidates["mu"].potential.caps[ability] = 1000
		_plan_week(shell, sample[1])
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		check_eq(_session(shell).summary_of(_session(shell).report(1)).headline, sample[0], "情境")
		check_eq(_text(shell, "HeadlineLabel").contains("好好休息"), _session(shell).summary_of(_session(shell).report(1)).is_blank, "沒有安排任何活動才說好好休息")
		check(not _text(shell, "HeadlineLabel").is_empty() and _shown_texts(shell).contains(sample[5]), "%s：%s" % [sample[5], _shown_texts(shell)])
		tear_down()
		await tree.process_frame


## 負債在每一頁都看得到，成長的標題蓋不掉它。
func test_debt_is_visible_on_every_page() -> void:
	var shell: AppShell = await _report(HARD, 3)
	var outlook: WeekOutlook = _session(shell).settled_outlook()
	check_eq([outlook.standing(), _session(shell).summary_of(outlook.report).headline], [WeekOutlook.Standing.LAST_CHANCE, WeekSummary.Headline.PROMOTED], "升級，但是欠錢")
	for page: String in ["", "AbilityFact", "MoneyFact", "FatigueFact", "DaysFact"]:
		if page:
			_tap(shell, page)
		check(_is_shown(shell, "StandingLabel") and _text(shell, "StandingLabel").contains(UiTokens.money(-outlook.report.cash_end)) and _text(shell, "StandingLabel").contains("下週"), "%s：%s" % [page, _text(shell, "StandingLabel")])
		if page:
			await _back(shell)
	tear_down()
	await tree.process_frame
	shell = await _report()
	check(not _is_shown(shell, "StandingLabel"), "沒有負債時不顯示")


## 寬限較長的局，不會說下週就破產。
func test_the_warning_uses_the_premises_of_the_game() -> void:
	for sample: Array in [[1, true], [3, false]]:
		var shell: AppShell = await _signed()
		var frame: GameFrame = _session(shell).state.frame
		_session(shell).state.frame = GameFrame.new(frame.starting_cash, 8, sample[0])
		_session(shell).state.cash = 100
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		check_eq(_text(shell, "StandingLabel").contains("破產"), sample[1], "寬限 %d：%s" % [sample[0], _text(shell, "StandingLabel")])
		tear_down()
		await tree.process_frame


# ---- 出口

func test_leaving_the_report_moves_exactly_one_week() -> void:
	var shell: AppShell = await _report()
	var cash: int = _session(shell).state.cash
	check(_text(shell, "NextButton").contains("第 2 週"), "下一步：%s" % _text(shell, "NextButton"))
	var button: Button = _node(shell, "NextButton")
	button.pressed.emit()
	button.pressed.emit()
	await ScreenGallery.settled(shell)
	check_eq([shell.current_route(), _session(shell).state.week, _session(shell).state.phase, _session(shell).state.cash], [Routes.SCHEDULE, 2, GameState.Phase.PLANNING, cash], "連點只前進一週")
	check_eq(_stored().state.week, 2, "已自動保存")
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "返回鍵回工作室，不會回到舊的週報")


## 週報階段已經由別處結束時，舊畫面上的按鈕不再有作用。
func test_an_old_report_cannot_move_the_game() -> void:
	var shell: AppShell = await _report()
	_session(shell).close_report()
	_tap(shell, "NextButton")
	await ScreenGallery.settled(shell)
	check_eq([shell.current_route(), _session(shell).state.week], [Routes.REPORT, 2], "沒有再前進，也沒有換頁")


func test_the_last_week_and_bankruptcy_go_to_the_ending() -> void:
	for sample: Array in [[GOOD, 4, WeekOutlook.Standing.ENDED, "結束"], [HARD, 4, WeekOutlook.Standing.BANKRUPT, "無法繼續經營"]]:
		var shell: AppShell = await _report(sample[0], sample[1])
		var outlook: WeekOutlook = _session(shell).settled_outlook()
		check_eq(outlook.standing(), sample[2], "處境")
		check(_is_shown(shell, "StandingLabel") and _text(shell, "StandingLabel").contains(sample[3]), "週報先說明：%s" % _text(shell, "StandingLabel"))
		_tap(shell, "FatigueFact")
		check(not _shown_texts(shell).contains("下週"), "疲勞也不說下週：%s" % _shown_texts(shell))
		_tap(shell, "HighlightButton")
		check(_text(shell, "NextButton").contains("結果") and not _shown_texts(shell).contains("第 5 週") and not _shown_texts(shell).contains("下週"), "沒有下一週：%s" % _shown_texts(shell))
		_tap(shell, "NextButton")
		await ScreenGallery.settled(shell)
		check_eq([shell.current_route(), _session(shell).state.phase], [Routes.ENDING, GameState.Phase.FINISHED], "結束畫面")
		check(_shown_texts(shell).contains("本局結束" if sample[2] == WeekOutlook.Standing.BANKRUPT else "首月體驗版結束") and _shown_texts(shell).contains(UiTokens.money(_session(shell).state.cash)), "結束的原因與資金：%s" % _shown_texts(shell))
		check_eq((_node(shell, "Radar") as RadarChart).series[0].values, _session(shell).known_abilities("mu"), "最後的能力")
		tear_down()
		await tree.process_frame


func test_ending_in_debt_is_neither_a_success_nor_a_bankruptcy() -> void:
	var shell: AppShell = await _signed()
	_session(shell).state.frame = GameFrame.new(60000, 1, 1)
	_session(shell).state.cash = 100
	_commit(shell)
	shell.open(Routes.REPORT, {}, true)
	_tap(shell, "NextButton")
	await ScreenGallery.settled(shell)
	check(_shown_texts(shell).contains("7,900") and _shown_texts(shell).contains("負債") and not _shown_texts(shell).contains("破產"), "%s" % _shown_texts(shell))


## 返回鍵只會回到重點，不能跳過週報。
func test_the_back_key_cannot_skip_the_report() -> void:
	var shell: AppShell = await _report()
	_tap(shell, "MoneyFact")
	await _back(shell)
	check(_is_shown(shell, "Highlight"), "先回到重點")
	for press: int in 3:
		await _back(shell)
		check_eq(shell.current_route(), Routes.REPORT, "沒有離開")
		if shell.current_route() != Routes.REPORT:
			return
		if shell.screen.modal.is_open():
			_tap(shell, "NoticeCloseButton")
	check_eq([shell.current_route(), _session(shell).state.phase], [Routes.REPORT, GameState.Phase.REPORT], "還在週報")


func test_looking_around_from_the_ending() -> void:
	var shell: AppShell = await _report(GOOD, 4)
	_tap(shell, "NextButton")
	await ScreenGallery.settled(shell)
	_tap(shell, "ArtistButton")
	check_eq(shell.current_route(), Routes.PROFILE, "看人物")
	await _back(shell)
	check_eq(shell.current_route(), Routes.ENDING, "回到結束畫面")
	_tap(shell, "SaveButton")
	check(shell.current_route() == Routes.SAVES and not _is_shown(shell, "LoadTab") and not _is_shown(shell, "DeleteTab"), "只能存檔")
	await _back(shell)
	check_eq(shell.current_route(), Routes.ENDING, "回到結束畫面")
	await _back(shell)
	check(shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("已自動保存"), "回標題前說明：%s" % _text(shell, "NoticeBody"))
	_tap(shell, "NoticeConfirmButton")
	check(shell.current_route() == Routes.TITLE and _session(shell) == null, "回到標題")
	_gallery.show("18-ending")
	_tap(shell, "TitleButton")
	check(shell.current_route() == Routes.ENDING and shell.screen.modal.is_open(), "按鈕也先確認")


# ---- 還沒保存

func test_an_unsaved_report_says_so_until_it_is_saved() -> void:
	var files: AutoFaults = AutoFaults.new()
	var shell: AppShell = await _signed("mu", files)
	_plan_week(shell, GOOD)
	shell.context.service.flush_progress()
	files.is_broken = true
	_commit(shell)
	var settled: String = JSON.stringify(SaveCodec.encode(_session(shell), 0, ""))
	shell.open(Routes.REPORT, {}, true)
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "不另外跳視窗")
	check(_is_shown(shell, "UnsavedButton") and _text(shell, "UnsavedButton").contains("還沒保存"), "固定顯示")
	_tap(shell, "MoneyFact")
	check(_is_shown(shell, "UnsavedButton"), "每一頁都看得到")
	_tap(shell, "UnsavedButton")
	check(_is_shown(shell, "ProblemLabel") and _is_shown(shell, "RetryButton") and _is_shown(shell, "ElsewhereButton") and _is_shown(shell, "LeaveButton"), "三個做法")
	_tap(shell, "RetryButton")
	check(_is_shown(shell, "ProblemLabel") and _text(shell, "ProblemTitle").contains("還沒保存"), "仍然失敗，不可說已保存")
	await _until_ready(shell)
	_tap(shell, "ElsewhereButton")
	check_eq([shell.current_route(), _is_shown(shell, "LoadTab"), _is_shown(shell, "DeleteTab")], [Routes.SAVES, false, false], "只有存檔")
	_save_to_two(shell)
	check(_text(shell, "NoticeTitle").contains("存好了"), "另存成功")
	_tap(shell, "NoticeCloseButton")
	await _back(shell)
	check(shell.current_route() == Routes.REPORT and not _is_shown(shell, "UnsavedButton"), "回到同一份週報，已經有一份")
	check(JSON.stringify(SaveCodec.encode(_session(shell), 0, "")) == settled, "沒有重新結算")
	check(JSON.stringify(SaveCodec.encode(_gallery.store.load_slot(TWO, shell.context.content.catalog).session, 0, "")) == settled, "另存的內容相同")
	check_eq(_stored().state.phase, GameState.Phase.PLANNING, "自動槽仍是結算前")
	files.is_broken = false
	_tap(shell, "NextButton")
	await ScreenGallery.settled(shell)
	check_eq([_stored().state.week, _stored().state.cash], [2, _session(shell).state.cash], "排除後自動槽補上")


func test_a_retry_that_works() -> void:
	var files: AutoFaults = AutoFaults.new()
	var shell: AppShell = await _signed("mu", files)
	files.is_broken = true
	_commit(shell)
	shell.open(Routes.REPORT, {}, true)
	_tap(shell, "UnsavedButton")
	files.is_broken = false
	await _until_ready(shell)
	_tap(shell, "RetryButton")
	check(not _is_shown(shell, "UnsavedButton") and _is_shown(shell, "Highlight"), "回到重點，不再說還沒保存")
	check_eq([_stored().state.phase, _session(shell).state.ledger.size()], [GameState.Phase.REPORT, 1], "自動槽是同一份週報")


## 依原因提供有用的做法，不請玩家去做一定會失敗的事。
func test_each_cause_offers_what_can_work() -> void:
	# [原因, 可以重試, 可以另存, 說明]
	for sample: Array in [
		[SaveResult.Cause.NO_SPACE, true, true, "空間"], [SaveResult.Cause.ORIGINAL, true, true, "舊"], [SaveResult.Cause.NOT_VERIFIED, true, true, "讀回"],
		[SaveResult.Cause.WRITE, true, true, "寫"], [SaveResult.Cause.UNREADABLE, true, true, "暫時"], [SaveResult.Cause.PROTECTED, false, true, "受保護"],
		[SaveResult.Cause.INVALID_STATE, false, false, "原有存檔沒有改變"],
	]:
		var files: AutoFaults = AutoFaults.new()
		var shell: AppShell = await _signed("mu", files)
		files.is_broken = true
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		shell.context.service.last_autosave = SaveResult.new(SaveResult.Status.IO_ERROR, "", sample[0])
		_tap(shell, "UnsavedButton")
		check_eq([_is_shown(shell, "RetryButton"), _is_shown(shell, "ElsewhereButton"), _is_shown(shell, "LeaveButton")], [sample[1], sample[2], true], "%s" % SaveResult.Cause.find_key(sample[0]))
		check(_text(shell, "ProblemLabel").contains(sample[3]), "%s" % _text(shell, "ProblemLabel"))
		tear_down()
		await tree.process_frame


## 全部欄位都寫不進去時，可以留著繼續看，也可以在確認之後離開。最後一週與破產也一樣。
func test_nothing_is_lost_silently_when_every_slot_fails() -> void:
	for weeks: int in [1, 4]:
		var files: AutoFaults = AutoFaults.new()
		files.breaks_everything = true
		var shell: AppShell = await _signed("mu", files)
		for count: int in weeks:
			if count > 0:
				_session(shell).close_report()
			_plan_week(shell, GOOD)
			if count == weeks - 1:
				files.is_broken = true
			_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		if weeks == 4:
			_tap(shell, "NextButton")
			await ScreenGallery.settled(shell)
			check_eq(shell.current_route(), Routes.ENDING, "結束畫面")
			check(_is_shown(shell, "UnsavedButton"), "結束畫面也固定顯示")
			await tree.process_frame
			check(not shell.screen.modal.is_open(), "不另外跳視窗")
			await _back(shell)
			check(shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("遺失"), "先確認：%s" % _text(shell, "NoticeBody"))
			_tap(shell, "NoticeCloseButton")
			check(_session(shell) != null and shell.current_route() == Routes.ENDING, "留下來")
		_tap(shell, "UnsavedButton")
		await _until_ready(shell)
		_tap(shell, "ElsewhereButton")
		_save_to_two(shell)
		check(_text(shell, "NoticeTitle").contains("沒有存檔"), "另存也失敗")
		_tap(shell, "NoticeCloseButton")
		await _back(shell)
		check(_is_shown(shell, "UnsavedButton"), "仍然顯示還沒保存")
		_tap(shell, "UnsavedButton")
		await _until_ready(shell)
		_tap(shell, "LeaveButton")
		check(shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("遺失"), "離開前確認：%s" % _text(shell, "NoticeBody"))
		check(_session(shell) != null, "還沒離開")
		_tap(shell, "NoticeConfirmButton")
		check_eq(shell.current_route(), Routes.TITLE, "確認後才離開")
		tear_down()
		await tree.process_frame


## 週報之外的自動存檔失敗仍照舊提醒。
func test_the_old_reminder_still_works_after_the_report() -> void:
	var files: AutoFaults = AutoFaults.new()
	var shell: AppShell = await _report(GOOD, 1, files)
	files.is_broken = true
	_tap(shell, "NextButton")
	await ScreenGallery.settled(shell)
	await tree.process_frame
	check(shell.current_route() == Routes.SCHEDULE and shell.screen.modal.is_open() and _text(shell, "NoticeTitle").contains("自動存檔失敗"), "下一週的行程提醒")


# ---- 關閉視窗

func test_closing_the_window_asks_when_something_would_be_lost() -> void:
	var files: AutoFaults = AutoFaults.new()
	files.breaks_everything = true
	var shell: AppShell = await _signed("mu", files)
	var quits: Array[int] = [0]
	shell.quit = func() -> void: quits[0] += 1
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq(quits[0], 1, "全部保存時直接關閉")
	files.is_broken = true
	_commit(shell)
	shell.open(Routes.REPORT, {}, true)
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(quits[0] == 1 and shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("遺失"), "先攔下並確認")
	_tap(shell, "NoticeCloseButton")
	check_eq(quits[0], 1, "留下來")
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_tap(shell, "NoticeConfirmButton")
	check_eq(quits[0], 2, "確認後關閉")
	files.is_broken = false
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq([quits[0], _stored().state.phase], [3, GameState.Phase.REPORT], "這次補存成功，不再詢問")


## 只存在手動欄位也算有一份，不攔下。沒有遊戲時也不攔。
func test_closing_the_window_without_risk() -> void:
	var files: AutoFaults = AutoFaults.new()
	var shell: AppShell = await _signed("mu", files)
	var quits: Array[int] = [0]
	shell.quit = func() -> void: quits[0] += 1
	files.is_broken = true
	_commit(shell)
	shell.context.service.save_game(ONE)
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq(quits[0], 1, "手動欄位有一份")
	shell.context.service.delete_save(ONE)
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(quits[0] == 1 and shell.screen.modal.is_open(), "唯一的一份被刪除之後要問")
	_tap(shell, "NoticeCloseButton")
	shell.open(Routes.TITLE, {}, true)
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq(quits[0], 2, "標題")


## 換場途中不能開視窗，等新畫面出現後再問。
func test_closing_the_window_during_a_transition() -> void:
	var files: AutoFaults = AutoFaults.new()
	files.breaks_everything = true
	var shell: AppShell = await _signed("mu", files)
	var quits: Array[int] = [0]
	shell.quit = func() -> void: quits[0] += 1
	files.is_broken = true
	_commit(shell)
	shell.context.motion.instant = false
	shell.open(Routes.REPORT, {}, true)
	check(shell._changing, "正在換場")
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq(quits[0], 0, "沒有直接關閉")
	await ScreenGallery.settled(shell)
	check(quits[0] == 0 and shell.current_route() == Routes.REPORT and shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("遺失"), "換場結束後詢問")


# ---- 正式文字（2026-12-30 核准）

func test_approved_headlines() -> void:
	for sample: Array in [[{"vocal": [0]}, 100, "這週的訓練未能如期進行"], [{"shift": [0]}, 0, "打工收入入帳了"], [{}, 0, "好好休息的一週"]]:
		var shell: AppShell = await _signed()
		_session(shell).state.artist.fatigue = sample[1]
		_plan_week(shell, sample[0])
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		check_eq(_text(shell, "HeadlineLabel"), sample[2], "標題")
		tear_down()
		await tree.process_frame


## 最後機會一定直接說出破產。大字模式放不下全文，使用意思相同的精簡版本。
func test_approved_debt_warnings() -> void:
	# [寬限, 已經連續負債幾週, 一般模式, 大字模式]
	for sample: Array in [
		[3, 0, "公司目前負債 7,900 元，記得安排收入。", "公司目前負債 7,900 元，記得安排收入。"],
		[1, 0, "公司已負債 7,900 元，下週結算時若仍有負債，公司將會破產。", "負債 7,900 元，下週若未還清就會破產。"],
		[1, 1, "公司負債 7,900 元，已無法繼續經營。", "公司負債 7,900 元，已無法繼續經營。"],
	]:
		var shell: AppShell = await _signed()
		_session(shell).state.frame = GameFrame.new(60000, 8, sample[0])
		_session(shell).state.debt_weeks = sample[1]
		_session(shell).state.cash = 100
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		check_eq(_text(shell, "StandingLabel").replace("\n", ""), sample[2], "一般模式")
		check(not _text(shell, "StandingLabel").contains("\n") or _text(shell, "StandingLabel").contains("，\n"), "只在逗號之後換行")
		_viewport.size = Vector2i(1113, 626)
		await tree.process_frame
		check_eq(_text(shell, "StandingLabel"), sample[3], "大字模式")
		tear_down()
		await tree.process_frame


func _end(week: Dictionary, cash: int, debt_weeks: int, artist_id: String = "mu") -> AppShell:
	var shell: AppShell = await _signed(artist_id)
	_session(shell).state.frame = GameFrame.new(60000, 1, 1)
	_session(shell).state.cash = cash
	_session(shell).state.debt_weeks = debt_weeks
	_plan_week(shell, week)
	_commit(shell)
	_session(shell).close_report()
	shell.open(Routes.ENDING, {}, true)
	return shell


## 畫面上的故事，去掉一段之內的換行。
func _story(shell: AppShell) -> String:
	return _text(shell, "StoryLabel").replace("\n", "").replace(EndingScreen.PARAGRAPH, "\n")


## 每一種螢幕都只在標點之後換行，不拆開詞語與金額，也不會多出自動換行。
func test_important_words_are_never_split() -> void:
	for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1113, 626)]:
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0) if canvas.y < 700 else Vector4.ZERO
		var shell: AppShell = await _signed()
		_viewport.size = canvas
		for sample: Array in [["18-ending", "StoryLabel"], ["18b-ending-debt", "StoryLabel"], ["18c-ending-bankrupt", "StoryLabel"], ["18h-ending-no-practice", "StoryLabel"], ["17s-report-crowded", "StandingLabel"], ["17w-report-in-debt", "StandingLabel"]]:
			_gallery.show(sample[0])
			await tree.process_frame
			await tree.process_frame
			var label: Label = _node(shell, sample[1])
			var lines: PackedStringArray = label.text.replace(EndingScreen.PARAGRAPH, "\n").split("\n")
			check_eq(label.get_line_count(), lines.size(), "%s %s：沒有另外自動換行 %s" % [canvas, sample[0], lines])
			for line: String in lines:
				check(line[-1] in PhraseWrap.BREAKS, "%s %s：「%s」在標點結束" % [canvas, sample[0], line])
		tear_down()
		await tree.process_frame


## 存檔失敗的說明也一樣，每一種原因都在句子結束的地方換行，不會只剩一個字或拆開「封存」。
func test_save_problems_are_never_split() -> void:
	check_eq(SaveWords.PROBLEMS[SaveResult.Cause.NO_SPACE], "儲存空間不足，請清出空間後再試。\n原有存檔保持不變。", "空間不足")
	check_eq(SaveWords.PROBLEMS[SaveResult.Cause.PROTECTED], "自動欄位已有受保護的存檔。\n請另存其他欄位，或前往存檔畫面封存。", "受保護")
	for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1113, 626)]:
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0) if canvas.y < 700 else Vector4.ZERO
		var shell: AppShell = await _signed()
		_viewport.size = canvas
		_gallery.show("17p-report-problem")
		var panel: UnsavedPanel = _node(shell, "UnsavedPanel")
		for cause: SaveResult.Cause in SaveWords.PROBLEMS:
			var result: SaveResult = SaveResult.new(SaveResult.Status.PROTECTED if cause == SaveResult.Cause.PROTECTED else SaveResult.Status.IO_ERROR)
			result.cause = cause
			panel.show_problem(result)
			await tree.process_frame
			await tree.process_frame
			var label: Label = _node(shell, "ProblemLabel")
			check_eq(label.get_line_count(), label.text.count("\n") + 1, "%s：沒有另外自動換行 %s" % [canvas, label.text])
			check_eq((shell.screen.safe_area as Control).size, Vector2(canvas), "%s：沒有撐開 %s" % [canvas, label.text])
		tear_down()
		await tree.process_frame


func test_approved_endings() -> void:
	# [行程, 現金, 負債週數, 藝人, 標記, 標題, 內容, 是否提示後續]
	for sample: Array in [
		[{"vocal": [0]}, 60000, 0, "mu", "首月體驗版結束", "星途的第一步", "從第一次見面到現在，你和江沐禾一起走過了第一個月。\n每一次練習、每一個決定，都讓夢想更靠近了一點。\n屬於你們的星途，才正要開始。", true],
		[{}, 1000, 0, "yuan", "首月體驗版結束", "夢想仍在繼續", "第一個月結束了，公司仍有7,000元的負債。\n經營的路比想像中艱難，但你和許知遠還是一起走到了這裡。\n下一步，得在夢想與現實之間找到平衡。", true],
		[{}, 1000, 1, "mu", "公司破產｜本局結束", "暫時落幕的星途", "公司的資金已經耗盡，這段經營旅程只能暫時畫下句點。\n和江沐禾一起努力的日子，依然值得記住。\n如果有機會重新開始，你會做出什麼不同的選擇呢？", false],
	]:
		var shell: AppShell = await _end(sample[0], sample[1], sample[2], sample[3])
		check_eq([_text(shell, "KindLabel"), _text(shell, "TitleLabel"), _story(shell)], [sample[4], sample[5], sample[6]], "正式文字")
		check_eq(_is_shown(shell, "NoticeTag"), sample[7], "後續內容製作中是獨立的提示")
		check(not _text(shell, "StoryLabel").contains("製作中"), "不寫在故事裡")
		tear_down()
		await tree.process_frame


## 整個月沒有真正上過課時，不可說「每一次練習」。排了課但全部停掉也一樣。
func test_the_ending_never_invents_practice() -> void:
	for sample: Array in [[{}, 0, false], [{"shift": [0]}, 0, false], [{"vocal": [0]}, 100, false], [{"vocal": [0]}, 0, true]]:
		var shell: AppShell = await _signed()
		_session(shell).state.frame = GameFrame.new(60000, 1, 1)
		_session(shell).state.artist.fatigue = sample[1]
		_plan_week(shell, sample[0])
		_commit(shell)
		_session(shell).close_report()
		shell.open(Routes.ENDING, {}, true)
		check_eq([_session(shell).has_trained(), _text(shell, "StoryLabel").contains("練習")], [sample[2], sample[2]], "%s" % [sample])
		check(_text(shell, "StoryLabel").contains("每一個決定") and _text(shell, "StoryLabel").contains("才正要開始"), "其他內容不變")
		tear_down()
		await tree.process_frame


## 大字模式的故事用滿寬度，不縮小字體，能力另外一頁。兩種模式都看得到雷達圖。
func test_the_ending_keeps_the_radar_and_the_font_size() -> void:
	var shell: AppShell = await _end({"vocal": [0]}, 60000, 0)
	var size: int = (_node(shell, "StoryLabel") as Label).get_theme_font_size("font_size")
	check(_is_shown(shell, "Radar") and not _is_shown(shell, "AbilityButton"), "一般模式並排")
	_viewport.size = Vector2i(1113, 626)
	await tree.process_frame
	check_eq((_node(shell, "StoryLabel") as Label).get_theme_font_size("font_size"), size, "字級相同")
	check(not _is_shown(shell, "Radar") and _is_shown(shell, "AbilityButton"), "大字模式另外一頁")
	_tap(shell, "AbilityButton")
	check(_is_shown(shell, "PageRadar") and (_node(shell, "PageRadar") as RadarChart).series[0].values == _session(shell).known_abilities("mu"), "最後的能力")
	await _back(shell)
	check(_is_shown(shell, "StoryLabel"), "回到結果")
	_tap(shell, "AbilityButton")
	_viewport.size = Vector2i(1280, 720)
	await tree.process_frame
	check(_is_shown(shell, "Radar") and _is_shown(shell, "StoryLabel"), "換回一般模式時不停在能力頁")


# ---- 架構

func test_the_screens_never_compute_rules() -> void:
	for path: String in ["screens/outcome_screen.gd", "screens/report_screen.gd", "screens/ending_screen.gd", "components/unsaved_panel.gd", "report_words.gd", "save_words.gd"]:
		check(FileAccess.file_exists("res://src/ui/" + path), "%s 存在" % path)
		var source: String = FileAccess.get_file_as_string("res://src/ui/" + path)
		for forbidden: String in ["state.plan", "state.artist", "commit_week", "set_slot", "starting_cash", "final_week", "debt_grace_weeks", "SeededRng", ".effect", "entry.rest", "entry.stage", "entry.gain", ".condition"]:
			check(not source.contains(forbidden), "%s 不應使用 %s" % [path, forbidden])


# ---- 審查找到的情況

## 每一頁都不可把版面撐開，否則切換時上方列與按鈕會跳動。一般模式與最擠的大字加瀏海都檢查。
func test_no_page_pushes_the_layout() -> void:
	for layout: Array in [[Vector2i(1280, 720), 0], [Vector2i(1113, 626), 56]]:
		SafeFrame.simulated_insets = Vector4(layout[1], 0, layout[1], 0)
		var shell: AppShell = await _signed()
		_viewport.size = layout[0]
		for name: String in ["17-report", "17f-report-debt", "17h-report-many", "17m-report-last", "17n-report-bankrupt", "17s-report-crowded", "17t-report-long-days", "17w-report-in-debt", "18-ending", "18b-ending-debt", "18c-ending-bankrupt", "18d-ending-unsaved", "18h-ending-no-practice"]:
			_gallery.show(name)
			if name == "17t-report-long-days":
				_tap(shell, "HighlightButton")
			var bar: Rect2
			for page: String in ["", "AbilityFact", "MoneyFact", "FatigueFact", "DaysFact", "UnsavedButton"]:
				if page:
					if not _is_shown(shell, page):
						continue
					_tap(shell, page)
				await tree.process_frame
				await tree.process_frame
				check_eq((shell.screen.safe_area as Control).size, Vector2(layout[0]), "%s %s %s：沒有撐開" % [layout[0], name, page])
				var now: Rect2 = (_node(shell, "TopBar") as Control).get_global_rect()
				check(not bar.has_area() or bar == now, "%s %s：上方列不動 %s → %s" % [name, page, bar, now])
				bar = now
				if page:
					_tap(shell, "HighlightButton")
		tear_down()
		await tree.process_frame


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


## 只用鍵盤也能看完每一頁：切換之後焦點一定在看得到的按鈕上。
func test_the_keyboard_never_loses_its_place() -> void:
	var shell: AppShell = await _signed()
	for name: String in ["17s-report-crowded", "18d-ending-unsaved", "17q-report-protected"]:
		_gallery.show(name)
		await tree.process_frame
		if name == "17q-report-protected":
			_tap(shell, "HighlightButton")
		for button: String in ["AbilityFact", "MoneyFact", "FatigueFact", "DaysFact", "UnsavedButton"]:
			if not _is_shown(shell, button):
				continue
			(_node(shell, button) as Button).grab_focus()
			_press_key(KEY_ENTER)
			await tree.process_frame
			var inside: Control = _viewport.gui_get_focus_owner()
			var wanted: String = "HighlightButton" if button != "UnsavedButton" else ("ElsewhereButton" if name == "17q-report-protected" else "RetryButton")
			check(inside == _node(shell, wanted) and not _is_shown(shell, "Highlight"), "%s %s：進入後焦點在 %s" % [name, button, wanted])
			(_node(shell, "HighlightButton") as Button).grab_focus()
			_press_key(KEY_ENTER)
			await tree.process_frame
			check(_viewport.gui_get_focus_owner() == _node(shell, button), "%s %s：回來時停在剛才那一個" % [name, button])


## 設定開著時關閉視窗，選「留下來」之後鍵盤仍可操作。
func test_staying_after_a_close_request_keeps_the_focus() -> void:
	var shell: AppShell = await _signed()
	_gallery.show("17o-report-unsaved")
	shell.context.service._saved_progress = 0
	(_node(shell, "NextButton") as Button).grab_focus()
	shell.context.service._store._files = _Refusing.new()
	shell.screen.modal.show_settings()
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_tap(shell, "NoticeCloseButton")
	check(_viewport.gui_get_focus_owner() == _node(shell, "NextButton"), "焦點回到原本的按鈕")


class _Refusing extends SaveFiles:
	func write(_path: String, _bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE


## 不經過按鈕而補存成功時，例如進入背景，畫面也要跟著改變。
func test_the_notice_disappears_when_something_else_saves() -> void:
	for is_open: bool in [false, true]:
		var files: AutoFaults = AutoFaults.new()
		var shell: AppShell = await _signed("mu", files)
		files.is_broken = true
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		if is_open:
			_tap(shell, "UnsavedButton")
		files.is_broken = false
		shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(not _is_shown(shell, "UnsavedButton") and _is_shown(shell, "Highlight") and not _is_shown(shell, "ProblemLabel"), "已保存")
		tear_down()
		await tree.process_frame


## 琥珀色的主要按鈕永遠只有一顆，而且是現在最該做的事。
func test_only_one_primary_button() -> void:
	var shell: AppShell = await _signed()
	for sample: Array in [["17-report", "NextButton"], ["17p-report-problem", "RetryButton"], ["17q-report-protected", "ElsewhereButton"], ["18-ending", "TitleButton"]]:
		_gallery.show(sample[0])
		var found: Array = shell.screen.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.is_visible_in_tree() and button.theme_type_variation == "PrimaryButton").map(func(button: Button) -> String: return button.name)
		check_eq(found, [sample[1]], "%s" % sample[0])


## 遊戲已經結束，不再播放「行程排好再跟我說」之類的日常對話。
func test_no_small_talk_after_the_end() -> void:
	var shell: AppShell = await _signed()
	_gallery.show("18c-ending-bankrupt")
	_tap(shell, "ArtistButton")
	check(shell.current_route() == Routes.PROFILE and not _shown_texts(shell).contains("聊一聊"), "只能看資料")
	check(_viewport.gui_get_focus_owner() != null, "仍有焦點")


## 最後一週沒有之後，累積不到下一週。
func test_the_last_week_has_nothing_to_carry_over() -> void:
	for final_week: int in [1, 4]:
		var shell: AppShell = await _signed()
		_session(shell).state.frame = GameFrame.new(60000, final_week, 1)
		_session(shell).state.artist.abilities["sing"] = 870
		_session(shell).state.candidates["mu"].potential.caps["sing"] = 1000
		_session(shell).state.artist.fatigue = 60
		_plan_week(shell, {"vocal": [0]})
		_commit(shell)
		shell.open(Routes.REPORT, {}, true)
		check(_shown_texts(shell).contains("不足 1 點"), "有上課")
		check_eq(_shown_texts(shell).contains("會累積"), final_week > 1, "最後一週是第 %d 週" % final_week)
		tear_down()
		await tree.process_frame


## 會失去一週的結果時，離開是危險的動作，焦點預設在留下來。已經保存時照一般的確認。
func test_leaving_is_dangerous_only_when_something_is_lost() -> void:
	var shell: AppShell = await _signed()
	for sample: Array in [["18-ending", false], ["18d-ending-unsaved", true]]:
		_gallery.show(sample[0])
		shell.context.service._saved_progress = GameService._progress_of(_session(shell))
		await _back(shell)
		check_eq([(_node(shell, "NoticeConfirmButton") as Button).theme_type_variation == "DangerButton", _viewport.gui_get_focus_owner() == _node(shell, "NoticeCloseButton")], [sample[1], sample[1]], "%s" % sample[0])
		_tap(shell, "NoticeCloseButton")


## 由受保護欄位的備份讀取時，那份備份還在，不可說會遺失，也不可說已經保存。
func test_a_report_from_a_backup() -> void:
	var shell: AppShell = await _report()
	shell.context.service.save_game(TWO)
	shell.context.service.save_game(TWO)
	var bytes: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA + 1, SaveCodec.encode(_session(shell), 1, "9"))
	var file: FileAccess = FileAccess.open(_gallery.store.path(TWO), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	var service: GameService = shell.context.service
	check_eq(service.load_confirmed_backup(TWO, service.inspect_backup(TWO).session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取備份")
	shell.open(Routes.for_progress(service.session), {}, true)
	check(shell.current_route() == Routes.REPORT and _is_shown(shell, "UnsavedButton"), "提醒另存")
	_tap(shell, "UnsavedButton")
	_tap(shell, "LeaveButton")
	check(_text(shell, "NoticeBody").contains("備份") and not _text(shell, "NoticeBody").contains("遺失"), "%s" % _text(shell, "NoticeBody"))


## 舊存檔可能只排了排練。沒有任何一格被改掉，不可說改成休息。
func test_a_week_of_rehearsals_is_not_called_stopped() -> void:
	var shell: AppShell = await _signed()
	_plan_week(shell, {"rehearse": [6, 9]})
	_commit(shell)
	shell.open(Routes.REPORT, {}, true)
	check(not _text(shell, "HeadlineLabel").contains("休息") and not _shown_texts(shell).contains("都改成休息"), "%s" % _shown_texts(shell))
