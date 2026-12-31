extends ScheduleCase
## 沒有成長的原因與資金風險的說明。除非另外註明，每個情況都由正式規則一週一週玩出來，不直接改數值。


func _week(shell: AppShell, week: Dictionary) -> void:
	for id: String in week:
		for slot: int in week[id]:
			check_eq(_session(shell).set_slot(slot, id), GameSession.Outcome.OK, "%s 第 %d 格" % [id, slot])


func _finish_week(shell: AppShell) -> void:
	_session(shell).commit_week(_session(shell).current_plan())
	_session(shell).close_report()


func _reopen(shell: AppShell) -> void:
	shell.open(Routes.SCHEDULE, {}, true)


func _outlook(shell: AppShell) -> WeekOutlook:
	return _session(shell).outlook(_session(shell).current_plan())


## 週末連上六堂課，下週以疲勞 90 開始。
func _tired_start() -> AppShell:
	var shell: AppShell = await _signed()
	_week(shell, {"vocal": [15], "drama": [16], "posture": [17], "rhythm_basics": [18], "speech_basics": [19], "idea_sparks": [20]})
	_finish_week(shell)
	check_eq(_session(shell).active_fatigue(), 90, "疲勞帶到下週")
	return shell


## 完全不打工，連上三週課，第 4 週以負債開始。
func _broke_start(artist_id: String = "mu") -> AppShell:
	var shell: AppShell = await _signed(artist_id)
	for week: int in 3:
		_week(shell, {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]})
		_finish_week(shell)
	check(_session(shell).state.cash < 0 and _session(shell).state.phase == GameState.Phase.PLANNING, "負債而還沒破產")
	return shell


# ---- 沒有成長的原因

func test_no_course_at_all() -> void:
	var shell: AppShell = await _board()
	check(_text(shell, "GrowthLabel").contains("這週沒有安排課程"), "全部休息：%s" % _text(shell, "GrowthLabel"))
	_choose(shell, 0, "shift")
	check(_text(shell, "GrowthLabel").contains("這週沒有安排課程"), "只有打工：%s" % _text(shell, "GrowthLabel"))


func test_every_course_stopped_by_fatigue() -> void:
	var shell: AppShell = await _tired_start()
	_week(shell, {"vocal": [0]})
	_reopen(shell)
	check_eq(_outlook(shell).report.interrupted.size(), 1, "正式規則：改成休息")
	var shown: String = _text(shell, "GrowthLabel")
	check(not shown.contains("沒有安排") and shown.contains("1 堂") and shown.contains("太累"), "有排課，因為太累而停：%s" % shown)


## 只看課程停掉的原因，打工停掉不混在一起說。
func test_stopped_shifts_do_not_change_the_reason() -> void:
	var shell: AppShell = await _tired_start()
	_session(shell).state.cash = 100
	_week(shell, {"shift": [0], "drama": [6]})
	_reopen(shell)
	check_eq(_outlook(shell).report.interrupted.map(func(entry: LedgerEntry) -> LedgerEntry.Reason: return entry.reason), [LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH], "打工太累，課程沒錢")
	check(_text(shell, "GrowthLabel").contains("1 堂") and _text(shell, "GrowthLabel").contains("資金不足"), "%s" % _text(shell, "GrowthLabel"))


func test_every_course_stopped_by_money() -> void:
	for id: String in ["mu", "yuan"]:
		var shell: AppShell = await _broke_start(id)
		_week(shell, {"vocal": [3], "drama": [6]})
		_reopen(shell)
		check_eq(_outlook(shell).report.interrupted.map(func(entry: LedgerEntry) -> LedgerEntry.Reason: return entry.reason), [LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.NO_CASH], "正式規則：沒錢")
		var shown: String = _text(shell, "GrowthLabel")
		check(not shown.contains("沒有安排") and shown.contains("2 堂") and shown.contains("資金不足"), "%s：%s" % [id, shown])
		tear_down()
		await tree.process_frame


## 停課的原因不只一種時不挑其中一個說。
func test_courses_stopped_for_different_reasons() -> void:
	var shell: AppShell = await _tired_start()
	_session(shell).state.cash = 100
	_week(shell, {"vocal": [0], "drama": [6]})
	_reopen(shell)
	check_eq(_outlook(shell).report.interrupted.size(), 2, "兩種原因")
	var shown: String = _text(shell, "GrowthLabel")
	check(shown.contains("2 堂") and shown.contains("休息") and not shown.contains("太累") and not shown.contains("資金"), "%s" % shown)


## 能力 850 以上又疲勞時，一堂基礎課不足 1 點。首月達不到，因此直接設定能力。
func test_lessons_that_only_accumulate() -> void:
	var shell: AppShell = await _signed()
	_session(shell).state.artist.abilities["sing"] = 870
	_session(shell).state.candidates["mu"].potential.caps["sing"] = 1000
	_session(shell).state.artist.fatigue = 60
	_week(shell, {"vocal": [0]})
	_reopen(shell)
	check_eq([_outlook(shell).report.interrupted.size(), _outlook(shell).report.ability_gains["sing"]], [0, 0], "正式規則：有上課，成長不足 1 點")
	var shown: String = _text(shell, "GrowthLabel")
	check(not shown.contains("沒有安排") and shown.contains("不足 1 點") and shown.contains("會累積"), "會累積：%s" % shown)
	# 另一堂還沒解鎖而停掉，只說實際上了幾堂。
	_week(shell, {"scene_acting": [3]})
	_reopen(shell)
	check(_text(shell, "GrowthLabel").contains("上了 1 堂"), "排 2 堂上 1 堂：%s" % _text(shell, "GrowthLabel"))
	_session(shell).state.week = 4
	_session(shell).state.plan = WeekPlan.new(4)
	_week(shell, {"vocal": [0]})
	_reopen(shell)
	shown = _text(shell, "GrowthLabel")
	check(_outlook(shell).is_final and shown.contains("不足 1 點") and not shown.contains("會累積"), "最後一週沒有之後：%s" % shown)


func test_some_courses_stop_and_others_grow() -> void:
	var shell: AppShell = await _board()
	_week(shell, {"vocal": [0, 1, 2, 3], "drama": [6]})
	_reopen(shell)
	var report: WeekReport = _outlook(shell).report
	check_eq(report.interrupted.size(), 1, "第 4 堂停掉")
	var shown: String = _text(shell, "GrowthLabel")
	for ability: String in ["sing", "act"]:
		check(shown.contains("%s +%d" % [Abilities.NAMES[ability], report.ability_gains[ability]]), "照常顯示成長：%s" % shown)
	check(_text(shell, "MessageLabel").contains("上滿"), "停掉的另外說明")


# ---- 資金風險

func _note_for(shell: AppShell, slot: int, id: String) -> String:
	_tap(shell, _slot(slot))
	_tap(shell, _card(id))
	return _text(shell, "NoteLabel")


## 第 3 週，一格打工剛好撐住。沒有它就會負債。
func _on_the_edge() -> AppShell:
	var shell: AppShell = await _signed()
	for week: int in 2:
		_week(shell, {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]})
		_finish_week(shell)
	_week(shell, {"shift": [6]})
	_reopen(shell)
	check(not _outlook(shell).is_in_debt() and _outlook(shell).report.cash_end < 3500, "剛好不負債：%d" % _outlook(shell).report.cash_end)
	return shell


func test_resting_instead_of_working_can_cause_debt() -> void:
	var shell: AppShell = await _on_the_edge()
	var after: WeekPlan = _session(shell).current_plan()
	after.slots.erase(6)
	var debt: int = -_session(shell).outlook(after).report.cash_end
	check(debt > 0, "正式規則：少一格打工就負債")
	var note: String = _note_for(shell, 6, "rest")
	check_eq(note, "改成休息後，這週結算會欠 %s 元" % UiTokens.money(debt), "確認之前就說明")
	check(not (_node(shell, "ConfirmButton") as Button).disabled, "規則允許的負債不禁止")
	check_eq(_plan(shell).size(), 1, "還沒確認就不改變")
	_tap(shell, _card("vocal"))
	check(_text(shell, "NoteLabel").contains("欠"), "換成別的活動也會說明：%s" % _text(shell, "NoteLabel"))


func test_resting_instead_of_working_can_cause_bankruptcy() -> void:
	var shell: AppShell = await _broke_start()
	var needed: Array = [0, 3, 6, 9, 12, 15].slice(0, ceili((8000 - _session(shell).state.cash) / 3500.0))
	_week(shell, {"shift": needed})
	_reopen(shell)
	check(not _outlook(shell).is_bankrupt and not _outlook(shell).is_in_debt(), "打工剛好救回公司")
	check(_note_for(shell, needed[-1], "rest").contains("公司會破產"), "少一格就破產：%s" % _text(shell, "NoteLabel"))
	_tap(shell, _card("drama"))
	check(_text(shell, "NoteLabel").contains("公司會破產") or (_node(shell, "ConfirmButton") as Button).disabled, "換成課程：%s" % _text(shell, "NoteLabel"))


func test_only_changes_for_the_worse_are_warned() -> void:
	var shell: AppShell = await _on_the_edge()
	_choose(shell, 6, "rest")
	check(_outlook(shell).is_in_debt(), "已經負債")
	var owed: int = -_outlook(shell).report.cash_end
	check(not _note_for(shell, 12, "shift").contains("欠"), "打工是改善：%s" % _text(shell, "NoteLabel"))
	await _back(shell)
	check(not _note_for(shell, 12, "rest").contains("欠"), "沒有改變行程：%s" % _text(shell, "NoteLabel"))
	await _back(shell)
	var note: String = _note_for(shell, 12, "vocal")
	check(note.contains("欠款增加到 %s 元" % UiTokens.money(owed + 1500)), "更糟：%s" % note)
	_tap(shell, "ConfirmButton")
	check(not _note_for(shell, 12, "drama").contains("欠"), "費用相同的課沒有變糟：%s" % _text(shell, "NoteLabel"))
	_tap(shell, _card("rest"))
	check(not _text(shell, "NoteLabel").contains("欠"), "取消課程是改善：%s" % _text(shell, "NoteLabel"))


func test_filling_reports_the_money_at_once() -> void:
	for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1113, 626)]:
		var shell: AppShell = await _on_the_edge()
		_viewport.size = canvas
		_reopen(shell)
		await tree.process_frame
		var width: float = (_node(shell, "Rows") as Control).size.x
		_fill_with(shell, "rest")
		_tap(shell, _slot(6))
		check(_text(shell, "MessageLabel").contains("欠") and not shell.screen.modal.is_open(), "%s：立即說明，不跳視窗：%s" % [canvas, _text(shell, "MessageLabel")])
		check(_text(shell, "CashLabel").contains("欠錢"), "預估同時更新")
		await tree.process_frame
		await tree.process_frame
		check_eq((_node(shell, "Rows") as Control).size.x, width, "%s：訊息不撐開版面" % canvas)
		tear_down()
		await tree.process_frame


## 最長的回覆：欠款增加，而且後面有格子停掉。寬鬆的版面兩件都說，大字模式只說資金。
func test_the_longest_reply_fits() -> void:
	for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1113, 626)]:
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0) if canvas.y < 700 else Vector4.ZERO
		var shell: AppShell = await _signed()
		_viewport.size = canvas
		_session(shell).state.cash = 3000
		_session(shell).state.artist.fatigue = 56
		_week(shell, {"drama": [1], "shift": [2, 3]})
		shell.context.service._saved_progress = GameService._progress_of(_session(shell))
		_reopen(shell)
		await tree.process_frame
		var width: float = (_node(shell, "Rows") as Control).size.x
		_fill_with(shell, "vocal")
		_tap(shell, _slot(0))
		var shown: String = _text(shell, "MessageLabel")
		check(shown.contains("欠"), "資金：%s" % shown)
		check_eq(shown.contains("會改成休息"), canvas.y >= 700, "其他格子：%s" % shown)
		await tree.process_frame
		await tree.process_frame
		check_eq((_node(shell, "Rows") as Control).size.x, width, "%s：%s" % [canvas, shown])
		tear_down()
		await tree.process_frame


## 填入後才切換大字模式，回覆要跟著換成短句。這一局連上兩週課，第 3 週填入後欠錢，而且停掉不只一格。
func test_the_reply_follows_the_text_size() -> void:
	var shell: AppShell = await _signed()
	for week: int in 2:
		_week(shell, {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]})
		_finish_week(shell)
	_week(shell, {"shift": [1, 2, 16], "vocal": [3], "drama": [5], "rhythm_basics": [10], "posture": [11], "speech_basics": [12]})
	_reopen(shell)
	await tree.process_frame
	_fill_with(shell, "vocal")
	_tap(shell, _slot(0))
	var trial: SlotTrial = (shell.screen as ScheduleScreen)._filled
	check(trial.risk() != SlotTrial.Risk.NONE and trial.disrupted.size() > 1, "資金變糟，又停掉 %d 格" % trial.disrupted.size())
	for layout: Array in [[Vector2i(1280, 720), 0], [Vector2i(1113, 626), 56], [Vector2i(1280, 720), 0]]:
		SafeFrame.simulated_insets = Vector4(layout[1], 0, layout[1], 0)
		_viewport.size = layout[0]
		(shell.screen as ScheduleScreen).safe_area.refresh()
		await tree.process_frame
		await tree.process_frame
		var rows: Rect2 = (_node(shell, "Rows") as Control).get_global_rect()
		check_eq([rows.position.x, rows.size.x], [40.0 + layout[1], layout[0].x - 80.0 - layout[1] * 2], "%s：%s" % [layout[0], _text(shell, "MessageLabel")])
		check(_text(shell, "MessageLabel").contains("欠"), "資金最重要，一定要說")
