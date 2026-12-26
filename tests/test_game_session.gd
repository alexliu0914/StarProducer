extends TestCase
## 指令檢查：階段、舊週、重複提交、排程限制與預覽不改狀態。


func _new_game() -> GameSession:
	return GameSession.new_game(ContentLoader.load_catalog().catalog, 42)


func _session() -> GameSession:
	var session: GameSession = _new_game()
	session.sign_artist("mu")
	return session


func test_must_sign_before_planning() -> void:
	var session: GameSession = _new_game()
	check_eq(session.set_slot(0, "shift"), GameSession.Outcome.WRONG_PHASE, "簽約前不可排程")
	check_eq(session.sign_artist("nobody"), GameSession.Outcome.UNKNOWN_ARTIST, "不存在的藝人")
	check_eq(session.sign_artist("yuan"), GameSession.Outcome.OK, "簽約")
	check_eq(session.sign_artist("mu"), GameSession.Outcome.WRONG_PHASE, "只能先簽一位")
	check_eq(session.state.artist.id, "yuan", "保留第一位")
	check_eq(session.state.artist.abilities, {"sing": 180, "act": 320} as Dictionary[String, int], "初始能力")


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
	check_eq(session.state.cash, 60000, "現金不變")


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
	check_eq(session.state.cash, 52000, "只扣一次租金")
	check_eq(session.close_report(), GameSession.Outcome.OK, "關閉週報")
	check_eq(session.close_report(), GameSession.Outcome.WRONG_PHASE, "重複關閉週報")
	check_eq(session.state.week, 2, "只前進一週")
	check_eq(session.commit_week(first_plan), GameSession.Outcome.STALE_WEEK, "舊週計畫")
	check_eq(session.state.cash, 52000, "舊指令沒有效果")
	check(session.state.plan.slots.is_empty(), "新的一週從空白計畫開始")


func test_preview_matches_commit_without_changing_state() -> void:
	var session: GameSession = _session()
	session.set_slot(0, "shift")
	session.set_slot(1, "vocal")
	var rng_before: Dictionary[String, String] = session.rng.to_save()
	var preview: WeekReport = session.preview(session.state.plan)
	session.preview(session.state.plan)
	var artist: ArtistState = session.state.artist
	check_eq([session.state.cash, session.state.week, session.state.phase, session.state.ledger.size()],
		[60000, 1, GameState.Phase.PLANNING, 0], "預覽後的正式狀態")
	check_eq([artist.abilities["sing"], artist.fatigue], [320, 0], "預覽後的藝人")
	check_eq(session.rng.to_save(), rng_before, "預覽不推進亂數")

	session.commit_week(session.state.plan)
	check_eq(preview.cash_end, 52500, "預估餘額")
	check_eq(session.state.cash, preview.cash_end, "實際結果與預估一致")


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
