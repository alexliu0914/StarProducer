extends TestCase
## 規則樣例。預期數字依 docs/02-Rules.md 手算，不從程式取得。

const MORNINGS: Array[int] = [0, 3, 6, 9, 12, 15]


func _catalog() -> Catalog:
	return ContentLoader.load_catalog().catalog


func _session(artist_id: String = "mu", catalog: Catalog = _catalog()) -> GameSession:
	var session: GameSession = Baseline.new_game(catalog, 42)
	check_eq(Scout.sign(session, artist_id), GameSession.Outcome.OK, "簽約")
	return session


func _plan(session: GameSession, slots: Dictionary[int, String]) -> void:
	for slot: int in slots:
		check_eq(session.set_slot(slot, slots[slot]), GameSession.Outcome.OK, "第 %d 格填入 %s" % [slot, slots[slot]])


## 執行目前的計畫並回傳週報。
func _settle(session: GameSession) -> WeekReport:
	check_eq(session.commit_week(session.state.plan), GameSession.Outcome.OK, "執行一週")
	return session.report(session.state.week)


func _shifts() -> Dictionary[int, String]:
	var slots: Dictionary[int, String] = {}
	for slot: int in MORNINGS:
		slots[slot] = "shift"
	return slots


func _sample_week(lesson: String) -> Dictionary[int, String]:
	var slots: Dictionary[int, String] = _shifts()
	slots.merge({1: lesson, 4: lesson, 7: "rehearse", 10: "rehearse"})
	return slots


## 執行單一格動作，回傳該格紀錄。
func _single(session: GameSession, action_id: String) -> LedgerEntry:
	_plan(session, {0: action_id})
	return _settle(session).entries[0]


func test_sample_month_for_both_routes() -> void:
	for route: Array in [["mu", "vocal", "sing"], ["yuan", "drama", "act"]]:
		var session: GameSession = _session(route[0])
		for week: int in range(1, 5):
			_plan(session, _sample_week(route[1]))
			var report: WeekReport = _settle(session)
			var artist: ArtistState = StateAccess.artist(session.state)
			check_eq(report.cash_end - report.cash_start, 1000, "%s 第 %d 週淨增" % [route[0], week])
			# 每堂 12 點。第 4 週第一堂由 392 開始，先升 8 點到 400，剩下 4 點以 75% 計算加 3，到 403。第二堂加 9。
			check_eq(artist.abilities[route[2]], [344, 368, 392, 412][week - 1], "%s 第 %d 週主能力" % [route[0], week])
			check_eq(artist.fatigue, 0, "週日結束疲勞")
			check_eq(session.close_report(), GameSession.Outcome.OK, "關閉週報")
		# 徵選收入於 P1.5 加入，完整樣例為 100000。
		check_eq(StateAccess.cash(session.state), 64000, "不含徵選的月底現金")
		check_eq(session.state.phase, GameState.Phase.FINISHED, "第 4 週後結束")
		check(not session.is_bankrupt(), "正常結束不是破產")


func test_rest_only_and_shift_only_months() -> void:
	var expected: Array[int] = [28000, 76000]
	var plans: Array[Dictionary] = [{}, _shifts()]
	for index: int in plans.size():
		var session: GameSession = _session()
		while session.state.phase != GameState.Phase.FINISHED:
			var slots: Dictionary[int, String] = {}
			slots.assign(plans[index])
			_plan(session, slots)
			_settle(session)
			session.close_report()
		check_eq(StateAccess.cash(session.state), expected[index], "月底現金")
		check_eq(session.state.week, 4, "停在第 4 週")


func test_training_gain_halves_at_fatigue_50() -> void:
	for sample: Array in [[49, 332, 64], [50, 326, 65]]:
		var session: GameSession = _session()
		StateAccess.artist(session.state).fatigue = sample[0]
		var entry: LedgerEntry = _single(session, "vocal")
		check_eq(entry.ability_before, 320, "訓練前歌藝")
		check_eq(entry.ability_after, sample[1], "疲勞 %d 訓練後歌藝" % sample[0])
		check_eq(entry.fatigue_after, sample[2], "訓練後疲勞")


func test_exhaustion_forces_free_rest_at_fatigue_80() -> void:
	var working: GameSession = _session()
	StateAccess.artist(working.state).fatigue = 79
	var worked: LedgerEntry = _single(working, "vocal")
	check_eq(worked.action_id, "vocal", "疲勞 79 可行動")
	check_eq(worked.expense, 1500, "疲勞 79 收費")

	var tired: GameSession = _session()
	StateAccess.artist(tired.state).fatigue = 80
	var rested: LedgerEntry = _single(tired, "vocal")
	check_eq(rested.action_id, "rest", "疲勞 80 強制休息")
	check_eq(rested.planned_id, "vocal", "保留原定動作")
	check_eq(rested.reason, LedgerEntry.Reason.EXHAUSTED, "原因")
	check_eq(rested.expense, 0, "不收費")
	check_eq(rested.fatigue_after, 60, "疲勞恢復")
	check_eq(StateAccess.artist(tired.state).abilities["sing"], 320, "能力不變")


func test_fatigue_stays_between_0_and_100() -> void:
	var session: GameSession = _session()
	StateAccess.artist(session.state).fatigue = 5
	check_eq(_settle(session).entries[0].fatigue_after, 0, "下限")
	var catalog: Catalog = _catalog()
	catalog.actions["shift"].fatigue = 40
	session = _session("mu", catalog)
	StateAccess.artist(session.state).fatigue = 79
	check_eq(_single(session, "shift").fatigue_after, 100, "上限")


func test_ability_stops_at_personal_cap() -> void:
	# 850 以上的效率為 10%，一堂只加 1.2。
	for sample: Array in [[899, 900, 1500], [900, 900, 0]]:
		var session: GameSession = _session()
		StateAccess.artist(session.state).abilities["sing"] = sample[0]
		var entry: LedgerEntry = _single(session, "vocal")
		check_eq([StateAccess.artist(session.state).abilities["sing"], entry.expense], [sample[1], sample[2]], "歌藝 %d 封頂，已經到達時不收費" % sample[0])


func test_unaffordable_lesson_becomes_free_rest() -> void:
	var poor: GameSession = _session()
	StateAccess.set_cash(poor.state, 1499)
	var entry: LedgerEntry = _single(poor, "vocal")
	check_eq(entry.action_id, "rest", "錢不足改休息")
	check_eq(entry.reason, LedgerEntry.Reason.NO_CASH, "原因")
	check_eq(entry.cash_after, 1499, "不可先扣款")

	var exact: GameSession = _session()
	StateAccess.set_cash(exact.state, 1500)
	check_eq(_single(exact, "vocal").cash_after, 0, "剛好足夠可上課")


func test_free_work_is_allowed_while_in_debt() -> void:
	var session: GameSession = _session()
	StateAccess.set_cash(session.state, -3000)
	check_eq(_single(session, "shift").cash_after, -1000, "負債仍可打工")


func test_company_share_rounds_down() -> void:
	var catalog: Catalog = _catalog()
	catalog.actions["shift"].gross = 5004
	var entry: LedgerEntry = _single(_session("mu", catalog), "shift")
	check_eq(entry.income, 2001, "公司 40% 向下取整")
	check_eq(entry.artist_income, 3003, "藝人得其餘")


func test_report_separates_income_cost_and_rent() -> void:
	var session: GameSession = _session()
	_plan(session, _sample_week("vocal"))
	var report: WeekReport = _settle(session)
	check_eq([report.cash_start, report.income, report.action_cost, report.rent, report.cash_end],
		[60000, 12000, 3000, 8000, 61000], "週報金額")
	check_eq(report.ability_gains, {"sing": 24} as Dictionary[String, int], "週報成長")
	check_eq(report.interrupted.size(), 0, "沒有被改成休息的格子")


func test_debt_gives_one_week_of_grace() -> void:
	var session: GameSession = _session()
	StateAccess.set_cash(session.state, 5000)
	_settle(session)
	session.close_report()
	check_eq(StateAccess.cash(session.state), -3000, "首次負債")
	check_eq(session.state.phase, GameState.Phase.PLANNING, "進入救援週")
	check_eq(session.state.week, 2, "前進到第 2 週")

	var recovered: GameSession = GameSession.new(session.catalog, session.state.copy(), session.rng)
	_plan(recovered, _shifts())
	_settle(recovered)
	recovered.close_report()
	check_eq(StateAccess.cash(recovered.state), 1000, "救援成功")
	check_eq(StateAccess.debt_weeks(recovered.state), 0, "負債週數歸零")

	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.FINISHED, "連續負債結束")
	check(session.is_bankrupt(), "結束原因為破產")


func test_zero_cash_is_not_debt() -> void:
	var session: GameSession = _session()
	StateAccess.set_cash(session.state, 8000)
	_settle(session)
	check_eq(StateAccess.cash(session.state), 0, "剛好付完租金")
	check_eq(StateAccess.debt_weeks(session.state), 0, "0 元不算負債")


func test_first_debt_in_final_week_is_a_normal_ending() -> void:
	var session: GameSession = _session()
	_advance_to(session, 4)
	StateAccess.set_cash(session.state, 5000)
	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.FINISHED, "第 4 週後結束")
	check_eq(StateAccess.cash(session.state), -3000, "期末現金")
	check_eq(StateAccess.debt_weeks(session.state), 1, "保留負債狀態供警告顯示")
	check(not session.is_bankrupt(), "首次負債不是破產")


func test_debt_in_weeks_3_and_4_is_bankruptcy() -> void:
	var session: GameSession = _session()
	_advance_to(session, 3)
	StateAccess.set_cash(session.state, 5000)
	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.PLANNING, "第 3 週負債後仍可經營")
	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.FINISHED, "第 4 週後結束")
	check(session.is_bankrupt(), "連續兩週負債為破產")


func test_longer_games_keep_the_grace_week_after_week_4() -> void:
	var catalog: Catalog = _catalog()
	catalog.final_week = 8
	var session: GameSession = _session("mu", catalog)
	_advance_to(session, 4)
	StateAccess.set_cash(session.state, 5000)
	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.PLANNING, "第 4 週首次負債仍進入救援期")
	check_eq(session.state.week, 5, "前進到第 5 週")
	_settle(session)
	session.close_report()
	check_eq(session.state.phase, GameState.Phase.FINISHED, "救援失敗即結束")
	check(session.is_bankrupt(), "結束原因為破產")


func test_every_kind_of_rest_uses_the_same_data_and_costs_nothing() -> void:
	# [說明, 排定動作（空字串代表留白）, 疲勞, 現金, 預期原因]
	var samples: Array[Array] = [
		["主動休息", "rest", 50, 60000, LedgerEntry.Reason.PLANNED],
		["空白行程", "", 50, 60000, LedgerEntry.Reason.PLANNED],
		["疲勞過高", "vocal", 85, 60000, LedgerEntry.Reason.EXHAUSTED],
		["資金不足", "vocal", 50, 1000, LedgerEntry.Reason.NO_CASH],
		["疲勞下限", "vocal", 5, 1000, LedgerEntry.Reason.NO_CASH],
	]
	for recovery: int in [20, 7]:
		for sample: Array in samples:
			var label: String = "%s，恢復 %d" % [sample[0], recovery]
			var catalog: Catalog = _catalog()
			if recovery == 20:
				check_eq(catalog.actions["rest"].fatigue, -20, "正式資料的休息效果")
			catalog.actions["rest"].fatigue = -recovery
			var session: GameSession = _session("mu", catalog)
			StateAccess.artist(session.state).fatigue = sample[2]
			StateAccess.set_cash(session.state, sample[3])
			if sample[1]:
				_plan(session, {0: sample[1]})
			var entry: LedgerEntry = _settle(session).entries[0]
			check_eq(entry.action_id, "rest", label)
			check_eq(entry.reason, sample[4], label + "的原因")
			check_eq(entry.fatigue_after, maxi(sample[2] - recovery, 0), label + "後疲勞")
			check_eq([entry.expense, entry.cash_after], [0, sample[3]], label + "不扣款")


## 以全休息推進到指定週次的排程階段。
func _advance_to(session: GameSession, week: int) -> void:
	while session.state.week < week:
		_settle(session)
		session.close_report()
