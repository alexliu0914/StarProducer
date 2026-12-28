extends TestCase
## 指令檢查：階段、舊週、重複提交、排程限制與預覽不改狀態。


func _new_game() -> GameSession:
	return Baseline.new_game(ContentLoader.load_catalog().catalog, 42)


func _session() -> GameSession:
	var session: GameSession = _new_game()
	Scout.sign(session, "mu")
	return session


func test_must_sign_before_planning() -> void:
	var session: GameSession = _new_game()
	check_eq(session.set_slot(0, "shift"), GameSession.Outcome.WRONG_PHASE, "簽約前不可排程")
	check_eq(Scout.sign(session, "nobody"), GameSession.Outcome.UNKNOWN_ARTIST, "不存在的藝人")
	check_eq(Scout.sign(session, "yuan"), GameSession.Outcome.OK, "簽約")
	check_eq(Scout.sign(session, "mu"), GameSession.Outcome.WRONG_PHASE, "只能先簽一位")
	check_eq(StateAccess.artist(session.state).id, "yuan", "保留第一位")
	check_eq(StateAccess.artist(session.state).abilities, {"sing": 180, "act": 320, "dance": 170, "charm": 290, "speech": 290, "create": 215} as Dictionary[String, int], "初始能力")


func test_schedule_rejects_seventh_shift() -> void:
	var session: GameSession = _session()
	for slot: int in 6:
		check_eq(session.set_slot(slot, "shift"), GameSession.Outcome.OK, "前 6 格")
	check_eq(session.set_slot(6, "shift"), GameSession.Outcome.WEEKLY_LIMIT, "第 7 格")
	check_eq(session.set_slot(0, "shift"), GameSession.Outcome.OK, "重填同一格不算超額")
	check_eq(session.set_slot(0, "rest"), GameSession.Outcome.OK, "改為休息")
	check_eq(session.set_slot(6, "shift"), GameSession.Outcome.OK, "空出後可再排")


func test_schedule_rejects_invalid_slots_and_actions() -> void:
	var session: GameSession = _session()
	for slot: int in [-1, 21]:
		check_eq(session.set_slot(slot, "shift"), GameSession.Outcome.SLOT_OUT_OF_RANGE, "第 %d 格" % slot)
		check_eq(session.set_slot(slot, "rest"), GameSession.Outcome.SLOT_OUT_OF_RANGE, "清空第 %d 格" % slot)
	check_eq(session.set_slot(0, "fly"), GameSession.Outcome.UNKNOWN_ACTION, "不存在的動作")
	check_eq(session.set_slot(0, "joint"), GameSession.Outcome.EVENT_ONLY, "合演只能由事件安排")
	check(session.state.plan.slots.is_empty(), "被拒的指令不留下排程")


func test_commit_revalidates_the_plan() -> void:
	var session: GameSession = _session()
	var plan: WeekPlan = WeekPlan.new(1)
	for slot: int in 7:
		plan.slots[slot] = "shift"
	check_eq(session.commit_week(plan), GameSession.Outcome.WEEKLY_LIMIT, "提交時再次檢查")
	check(session.preview(plan) == null, "不合法的計畫沒有預覽")
	check_eq(StateAccess.cash(session.state), 60000, "現金不變")


func test_state_keeps_the_plan_that_was_executed() -> void:
	var session: GameSession = _session()
	session.set_slot(0, "shift")
	var other: WeekPlan = WeekPlan.new(1)
	other.slots[0] = "vocal"
	check_eq(session.commit_week(other), GameSession.Outcome.OK, "提交另一份計畫")
	check_eq(session.state.plan.slots, {0: "vocal"} as Dictionary[int, String], "保留實際執行的計畫")


func test_duplicate_and_stale_commits_are_rejected() -> void:
	var session: GameSession = _session()
	session.set_slot(0, "rehearse")
	var first_plan: WeekPlan = session.state.plan
	check_eq(session.commit_week(first_plan), GameSession.Outcome.OK, "第一次提交")
	check_eq(session.commit_week(first_plan), GameSession.Outcome.WRONG_PHASE, "重複點擊")
	check_eq(StateAccess.cash(session.state), 52000, "只扣一次租金")
	check_eq(session.close_report(), GameSession.Outcome.OK, "關閉週報")
	check_eq(session.close_report(), GameSession.Outcome.WRONG_PHASE, "重複關閉週報")
	check_eq(session.state.week, 2, "只前進一週")
	check_eq(session.commit_week(first_plan), GameSession.Outcome.STALE_WEEK, "舊週計畫")
	check_eq(StateAccess.cash(session.state), 52000, "舊指令沒有效果")
	check(session.state.plan.slots.is_empty(), "新的一週從空白計畫開始")


func test_preview_matches_commit_without_changing_state() -> void:
	var session: GameSession = _session()
	session.set_slot(0, "shift")
	session.set_slot(1, "vocal")
	var rng_before: Dictionary[String, String] = session.rng.to_save()
	var preview: WeekReport = session.preview(session.state.plan)
	session.preview(session.state.plan)
	var artist: ArtistState = StateAccess.artist(session.state)
	check_eq([StateAccess.cash(session.state), session.state.week, session.state.phase, session.state.ledger.size()],
		[60000, 1, GameState.Phase.PLANNING, 0], "預覽後的正式狀態")
	check_eq([artist.abilities["sing"], artist.fatigue], [320, 0], "預覽後的藝人")
	check_eq(session.rng.to_save(), rng_before, "預覽不推進亂數")

	session.commit_week(session.state.plan)
	check_eq(preview.cash_end, 52500, "預估餘額")
	check_eq(StateAccess.cash(session.state), preview.cash_end, "實際結果與預估一致")


func test_report_exists_only_for_settled_weeks() -> void:
	var session: GameSession = _session()
	check(session.report(1) == null, "尚未執行")
	session.commit_week(session.state.plan)
	session.close_report()
	check_eq(session.report(1).rent, 8000, "可回看第 1 週")
	check(session.report(2) == null, "第 2 週尚未執行")


func test_finished_game_accepts_no_commands() -> void:
	var session: GameSession = _session()
	while session.state.phase != GameState.Phase.FINISHED:
		session.commit_week(session.state.plan)
		session.close_report()
	check_eq(session.commit_week(session.state.plan), GameSession.Outcome.WRONG_PHASE, "結束後不可執行")
	check_eq(session.set_slot(0, "shift"), GameSession.Outcome.WRONG_PHASE, "結束後不可排程")
	check_eq(session.close_report(), GameSession.Outcome.WRONG_PHASE, "結束後不可前進")


func test_editing_a_report_never_reaches_the_ledger_or_other_reports() -> void:
	var session: GameSession = _session()
	StateAccess.artist(session.state).fatigue = 80
	session.set_slot(0, "shift")
	session.set_slot(2, "vocal")
	session.commit_week(session.state.plan)
	check(session.state.ledger[1].is_read_only(), "帳本頁寫入後唯讀")
	var kept: WeekReport = session.report(1)
	var edited: WeekReport = session.report(1)
	check_eq(edited.interrupted.size(), 1, "有一格被迫休息")
	for list: Array[LedgerEntry] in [edited.entries, edited.interrupted]:
		for entry: LedgerEntry in list:
			_scramble(entry)
		list.clear()
	edited.ability_gains.clear()

	var expected: Array[int] = [60000, 60000, 58500]
	for slot: int in expected.size():
		check_eq(session.state.ledger[1][slot].cash_after, expected[slot], "正式帳本第 %d 格" % slot)
		check_eq(kept.entries[slot].cash_after, expected[slot], "先前取得的週報第 %d 格" % slot)
		check_eq(session.report(1).entries[slot].cash_after, expected[slot], "重新取得的週報第 %d 格" % slot)
	check_eq(session.state.ledger[1][0].reason, LedgerEntry.Reason.EXHAUSTED, "正式帳本的原因")
	check_eq(kept.interrupted[0].planned_id, "shift", "先前週報的中斷紀錄")
	check_eq(session.report(1).interrupted.size(), 1, "重新取得的中斷紀錄")
	check_eq(session.report(1).ability_gains, {"sing": 12} as Dictionary[String, int], "重新取得的成長")


func test_report_copies_every_field_of_the_ledger() -> void:
	var session: GameSession = _session()
	# 歌藝成長 120%，由 395 跨過 400，因此有零頭與跨過的階段。
	StateAccess.traits(session.state, "mu").cores = ["born_voice", "writing_spark"]
	StateAccess.artist(session.state).abilities["sing"] = 395
	session.set_slot(1, "shift")
	session.set_slot(2, "vocal")
	session.commit_week(session.state.plan)
	var blank: LedgerEntry = LedgerEntry.new()
	var untested: Array[String] = _entry_fields()
	var entries: Array[LedgerEntry] = session.report(1).entries
	check_eq(entries.size(), 22, "21 格加租金")
	for index: int in entries.size():
		for field: String in _entry_fields():
			var original: Variant = session.state.ledger[1][index].get(field)
			check_eq(entries[index].get(field), original, "第 %d 筆 %s" % [index, field])
			if original != blank.get(field):
				untested.erase(field)
	check_eq(untested, [] as Array[String], "每個欄位都有非預設值的樣本")
	var crossed: Array[Vector2i] = session.state.ledger[1][2].crossed.duplicate()
	for entry: LedgerEntry in session.report(1).entries:
		_scramble(entry)
	check_eq([session.state.ledger[1][2].crossed, session.report(1).entries[2].crossed], [crossed, crossed], "修改週報不影響帳本中跨過的階段")


func test_editing_a_preview_never_reaches_later_results() -> void:
	var session: GameSession = _session()
	session.set_slot(0, "shift")
	session.commit_week(session.state.plan)
	session.close_report()
	session.set_slot(0, "shift")
	var preview: WeekReport = session.preview(session.state.plan)
	for entry: LedgerEntry in preview.entries:
		_scramble(entry)
	check_eq(session.preview(session.state.plan).cash_end, 48000, "再次預覽")
	session.commit_week(session.state.plan)
	check_eq(session.report(2).cash_end, 48000, "正式結果")
	check_eq(session.report(1).cash_end, 54000, "上週週報")


## 改掉紀錄的每一個欄位，新增欄位時也會自動涵蓋。
func _scramble(entry: LedgerEntry) -> void:
	for field: String in _entry_fields():
		if entry.get(field) is Array:
			# 直接改內容，才能發現和帳本共用同一個清單。
			(entry.get(field) as Array).append(Vector2i(1, 1))
		else:
			entry.set(field, "x" if entry.get(field) is String else -999)


func _entry_fields() -> Array[String]:
	var names: Array[String] = []
	for field: Dictionary in LedgerEntry.new().get_property_list():
		if field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(field["name"])
	return names
