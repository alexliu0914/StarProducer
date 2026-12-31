class_name JourneyCase
extends ScheduleCase
## 由標題玩到首月結束的共用操作。全部按下畫面上看得到而且能按的按鈕，不改寫遊戲狀態。

const PLACES: Dictionary[String, String] = {"mu": "riverside", "yuan": "theatre"}

## 每週一筆的經營紀錄，測試結束時印出。
var log_lines: PackedStringArray = []


func tear_down() -> void:
	super()
	log_lines.clear()


## 同一個種子的能力與天賦都相同，因此可以重現。
func title(seed_value: int = 42) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	_gallery.shell.context.new_seed = func() -> int: return seed_value
	await tree.process_frame
	return _gallery.shell


## 突然被關閉：只留下磁碟上的檔案，重新開啟後由標題讀取「自動」。
func restart(shell: AppShell) -> AppShell:
	shell.queue_free()
	await tree.process_frame
	var next: AppShell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	next.context = UiContext.new(_gallery.store, SettingsStore.new(ScreenGallery.SETTINGS_PATH), ArtLibrary.new(), ReadLog.new(ScreenGallery.READ_LOG_PATH))
	next.quit = func() -> void: pass
	_viewport.add_child(next)
	next.context.motion.instant = true
	_gallery.shell = next
	_tap(next, "LoadButton")
	_tap(next, "Tickets/Ticket%d" % AUTO)
	if next.screen.modal.is_open():
		_tap(next, "NoticeConfirmButton")
	await tree.process_frame
	return next


# ---- 探索、談判與簽約

## 標題、開場、相遇、觀察、交談、試演、談判與簽約，回到工作室。raises 為反提案時提高幾次 5%。
func sign_from_title(shell: AppShell, id: String, raises: int = 0) -> void:
	_tap(shell, "StartButton")
	_tap(shell, "NoticeConfirmButton")
	for page: int in shell.context.world.prologue_pages.size():
		_tap(shell, "AdvanceButton")
	_travel(shell, id)
	_read(shell)
	_tap(shell, "ObserveButton")
	_read(shell)
	await _back(shell)
	_tap(shell, "EndDayButton")
	_tap(shell, "NoticeConfirmButton")
	_travel(shell, id)
	_tap(shell, "TalkButton")
	_read(shell)
	_tap(shell, "NextButton")
	_read(shell)
	check_eq(shell.current_route(), Routes.PROFILE, "試演後看人物資料")
	_tap(shell, "SignButton")
	_read(shell, ["plan", "contract"])
	check_eq(shell.current_route(), Routes.TALKS, "談判桌")
	if raises:
		for count: int in raises:
			_tap(shell, "MoreButton")
		_tap(shell, "CounterButton")
		_tap(shell, "NoticeConfirmButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.TALKS, "聽完回應後回到談判桌")
	_tap(shell, "AcceptButton")
	check_eq(shell.current_route(), Routes.CONTRACT, "正式合約")
	_tap(shell, "SignButton")
	_tap(shell, "NoticeConfirmButton")
	_read(shell)
	check_eq([shell.current_route(), _session(shell).is_signed(id)], [Routes.OFFICE, true], "簽約後回到工作室")
	log_lines.append("%s　公司分成 %d%%" % [_session(shell).catalog.artists[id].name, _session(shell).state.artist.contract.company_share])
	_tap(shell, "ScheduleButton")
	check_eq(shell.current_route(), Routes.SCHEDULE, "本週行程")


func _travel(shell: AppShell, id: String) -> void:
	if shell.current_route() == Routes.OFFICE:
		_tap(shell, "ExploreButton")
	_tap(shell, "Pins/Pin_%s" % PLACES[id])
	_tap(shell, "TravelButton")


func _read(shell: AppShell, picks: Array = []) -> void:
	for guard: int in 200:
		if shell.current_route() != Routes.DIALOGUE:
			return
		var choices: Node = shell.screen.get_node("%Choices")
		if not choices.visible:
			_tap(shell, "AdvanceButton")
			continue
		(shell.screen as DialogueScreen)._settle_until = 0
		_tap(shell, "Choices/%s" % ("Choice_" + picks.pop_front() if not picks.is_empty() else str(choices.get_child(0).name)))
	check(false, "對話沒有結束")


# ---- 經營

## 以連續填入排好這一週。空的行程就是全部休息。
func arrange(shell: AppShell, week: Dictionary) -> void:
	var is_first: bool = true
	for id: String in week:
		if is_first:
			_fill_with(shell, id)
			is_first = false
		else:
			_tap(shell, "ChangeButton")
			_tap(shell, _card(id))
			_tap(shell, "ConfirmButton")
		for slot: int in week[id]:
			_tap(shell, _slot(slot))
			check_eq(_plan(shell).get(slot, ""), id, "排入第 %d 格" % slot)
	if not is_first:
		_tap(shell, "StopButton")


## 一格一格選活動，依序排入。內容為格子對應活動。
func arrange_in_order(shell: AppShell, week: Dictionary) -> void:
	for slot: int in week:
		_choose(shell, slot, week[slot])
		check_eq(_plan(shell).get(slot, ""), week[slot], "排入第 %d 格" % slot)


## 預覽並執行，逐欄比對預覽與結果，停在週報。expects_confirm 為應該出現破產確認。
func run_week(shell: AppShell, expects_confirm: bool = false) -> void:
	var session: GameSession = _session(shell)
	var week: int = session.state.week
	_tap(shell, "StartButton")
	var preview: WeekPreview = session.preview_week()
	var shown: String = _texts(shell.screen)
	check(shown.contains("%s 元" % UiTokens.money(preview.outlook.report.cash_end)) and _text(shell, "RunButton") == "執行第 %d 週" % week, "第 %d 週：預覽" % week)
	_tap(shell, "RunButton")
	check_eq(shell.screen.modal.is_open(), expects_confirm, "第 %d 週：破產確認" % week)
	if expects_confirm:
		_tap(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), session.state.phase, session.state.ledger.size()], [Routes.REPORT, GameState.Phase.REPORT, week], "第 %d 週：週報" % week)
	compare(preview.outlook, session.settled_outlook(), "第 %d 週" % week)
	check(_text(shell, "MoneyFact").contains(UiTokens.money(preview.outlook.report.cash_end)), "第 %d 週：週報的資金和預覽相同" % week)
	check_eq(_text(shell, "NextButton"), "看結果" if preview.outlook.is_final else "安排第 %d 週" % (week + 1), "第 %d 週：下一步" % week)
	_record(session, preview.outlook)


## 兩份結果的每一筆紀錄、每一個總計與處境都相同。回傳比對了幾個欄位。
func compare(expected: WeekOutlook, actual: WeekOutlook, label: String) -> int:
	var count: int = 0
	check_eq(actual.report.entries.size(), expected.report.entries.size(), "%s：筆數" % label)
	for list: String in ["slowed", "interrupted"]:
		check_eq(actual.report.get(list).map(func(entry: LedgerEntry) -> int: return entry.slot), expected.report.get(list).map(func(entry: LedgerEntry) -> int: return entry.slot), "%s：%s" % [label, list])
	for pair: Array in [[expected.report, actual.report], [expected, actual]] + range(expected.report.entries.size()).map(func(index: int) -> Array: return [expected.report.entries[index], actual.report.entries[index]]):
		for property: Dictionary in (pair[0] as Object).get_property_list():
			var name: String = property["name"]
			if not property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE or name in ["report", "entries", "slowed", "interrupted"]:
				continue
			count += 1
			check_eq(pair[1].get(name), pair[0].get(name), "%s：%s" % [label, name])
	check_eq(actual.standing(), expected.standing(), "%s：處境" % label)
	return count


func _record(session: GameSession, outlook: WeekOutlook) -> void:
	var report: WeekReport = outlook.report
	var gains: Array = session.growth_of(report).map(func(each: AbilityGrowth) -> String: return "%s %d→%d%s" % [Abilities.NAMES[each.ability], each.before, each.after, "（%s 級）" % each.grade_after if each.is_promoted() else ""])
	var stops: Array = session.summary_of(report).stops.map(ReportWords.stop)
	log_lines.append("第 %d 週　資金 %s→%s（打工 %s、課程 %s、租金 %s）　疲勞 %d→最高 %d→%d　%s　停課 %s　%s" % [report.week, UiTokens.money(report.cash_start), UiTokens.money(report.cash_end), UiTokens.money(report.income),
		UiTokens.money(report.action_cost), UiTokens.money(report.rent), report.fatigue_start, report.fatigue_peak, report.fatigue_end, "、".join(gains) if gains else "沒有成長", "、".join(stops) if stops else "無", WeekOutlook.Standing.find_key(outlook.standing())])


## 由週報進入下一週的行程，或結束。
func next_week(shell: AppShell) -> void:
	var is_final: bool = _session(shell).settled_outlook().is_final
	_tap(shell, "NextButton")
	check_eq(shell.current_route(), Routes.ENDING if is_final else Routes.SCHEDULE, "週報之後")


func print_log(label: String) -> void:
	for line: String in log_lines:
		print("紀錄｜%s｜%s" % [label, line])
