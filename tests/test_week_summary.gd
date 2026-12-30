extends SaveTestCase
## 週報與預覽的彙總：標題情境、成長、沒有成長的原因、停課分組，以及負債的處境。

const H = WeekSummary.Headline
const N = WeekSummary.NoGrowth
const R = LedgerEntry.Reason
const S = WeekOutlook.Standing

var _content: ContentLoader = ContentLoader.load_all()


func _plan(session: GameSession, slots: Dictionary) -> WeekPlan:
	var plan: WeekPlan = WeekPlan.new(session.state.week)
	plan.slots.assign(slots)
	return plan


## 江沐禾，指定能力。沒有指定的維持基準：歌藝 320、演技 180。
func _with(abilities: Dictionary = {}, fatigue: int = 0, content: Catalog = catalog()) -> GameSession:
	var session: GameSession = new_session(content)
	for ability: String in abilities:
		session.state.artist.abilities[ability] = abilities[ability]
		session.state.candidates["mu"].potential.caps[ability] = 1000
	session.state.artist.fatigue = fatigue
	return session


## 預覽的彙總。同時確認結算之後得到相同的結果。
func _summary(session: GameSession, slots: Dictionary) -> WeekSummary:
	var plan: WeekPlan = _plan(session, slots)
	var expected: WeekSummary = session.summary_of(session.preview(plan))
	check_eq(session.commit_week(plan), GameSession.Outcome.OK, "行程可以執行")
	check(dump(session.summary_of(session.report(session.state.week))) == dump(expected), "預覽與結算後相同")
	return expected


func _names(summary: WeekSummary) -> Array:
	return summary.highlights.map(func(growth: AbilityGrowth) -> String: return growth.ability)


func _stops(summary: WeekSummary) -> Array:
	return summary.stops.map(func(stop: WeekSummary.Stop) -> Array: return [stop.reason, stop.slots, stop.lessons, stop.abilities])


# ---- 標題：成長

func test_the_most_improved_ability_leads() -> void:
	var summary: WeekSummary = _summary(_with({"sing": 320, "act": 310}), {0: "vocal", 3: "vocal", 6: "drama"})
	check_eq([summary.headline, _names(summary), summary.no_growth], [H.IMPROVED, ["sing"], N.NONE], "上兩堂的歌藝")
	check_eq([summary.highlights[0].before, summary.highlights[0].after, summary.highlights[0].gain()], [320, 344, 24], "前後數值")
	check_eq([summary.planned_lessons, summary.held_lessons, summary.shifts, summary.is_blank], [3, 3, 0, false], "堂數")


func test_equal_growth_lists_every_ability_in_a_fixed_order() -> void:
	# 先上演技。順序只看能力的固定順序，與上課的先後無關。
	var summary: WeekSummary = _summary(_with({"sing": 320, "act": 310, "dance": 500}), {0: "drama", 3: "vocal", 6: "rhythm_basics"})
	check_eq([summary.headline, _names(summary)], [H.IMPROVED, ["sing", "act"]], "並列的都列出，較少的不列")
	check_eq(summary.highlights.map(func(growth: AbilityGrowth) -> int: return growth.gain()), [12, 12], "成長相同")


func test_a_promotion_beats_a_larger_improvement() -> void:
	var summary: WeekSummary = _summary(_with({"sing": 310, "act": 395}), {0: "vocal", 3: "vocal", 6: "vocal", 9: "drama"})
	check_eq([summary.headline, _names(summary)], [H.PROMOTED, ["act"]], "演技升級，優先於進步較多的歌藝")
	check_eq([summary.highlights[0].grade_before, summary.highlights[0].grade_after], ["C", "B"], "等級")


func test_several_promotions_are_ordered() -> void:
	var higher: WeekSummary = _summary(_with({"sing": 195, "act": 395}), {0: "vocal", 3: "vocal", 6: "drama"})
	check_eq([higher.headline, _names(higher)], [H.PROMOTED, ["act", "sing"]], "升上的等級較高的在前，即使進步較少")
	var larger: WeekSummary = _summary(_with({"sing": 299, "act": 295}), {0: "vocal", 3: "drama", 6: "drama"})
	check_eq(_names(larger), ["act", "sing"], "等級相同時，進步較多的在前")
	var fixed: WeekSummary = _summary(_with({"act": 295, "sing": 295}), {0: "drama", 3: "vocal"})
	check_eq(_names(fixed), ["sing", "act"], "都相同時依能力的固定順序")


func test_growth_below_one_point() -> void:
	var tiny: Dictionary = {"sing": 870}
	var summary: WeekSummary = _summary(_with(tiny, 60), {0: "vocal"})
	check_eq([summary.headline, _names(summary), summary.no_growth], [H.ACCUMULATED, [], N.TOO_SMALL], "有上課，不足 1 點")
	check_eq([summary.planned_lessons, summary.held_lessons], [1, 1], "堂數")
	var working: WeekSummary = _summary(_with(tiny, 60), {0: "vocal", 9: "shift", 12: "shift"})
	check_eq([working.headline, working.shifts], [H.ACCUMULATED, 2], "同時有打工時，仍然先說上課")
	var mixed: WeekSummary = _summary(_with({"sing": 870, "act": 100}, 60), {0: "vocal", 3: "scene_acting"})
	check_eq([mixed.headline, mixed.no_growth, mixed.planned_lessons, mixed.held_lessons], [H.ACCUMULATED, N.TOO_SMALL, 2, 1], "另有一堂停掉時，上過的那堂仍然算數")


# ---- 標題：沒有成長

func test_every_lesson_stopped_by_fatigue() -> void:
	var summary: WeekSummary = _summary(_with({}, 100), {0: "vocal", 1: "shift"})
	check_eq([summary.headline, summary.no_growth, _names(summary)], [H.ALL_STOPPED, N.ALL_STOPPED, []], "太累")
	check_eq(_stops(summary), [[R.EXHAUSTED, [0, 1], 1, ["sing"]]], "課程與打工同一個原因，分開計算堂數")
	check_eq([summary.planned_lessons, summary.held_lessons, summary.shifts, summary.is_blank], [1, 0, 0, false], "沒有上到課，也沒有收入")


func test_every_lesson_stopped_by_money() -> void:
	var summary: WeekSummary = _summary(_with({}, 0, catalog(100)), {0: "vocal", 3: "drama"})
	check_eq([summary.headline, summary.no_growth], [H.ALL_STOPPED, N.ALL_STOPPED], "沒錢")
	check_eq(_stops(summary), [[R.NO_CASH, [0, 3], 2, ["sing", "act"]]], "分組")
	var mixed: WeekSummary = _summary(_with({}, 0, catalog(100)), {0: "drama", 3: "vocal", 6: "drama"})
	check_eq(_stops(mixed), [[R.NO_CASH, [0, 3, 6], 3, ["sing", "act"]]], "能力依固定順序，不重複")
	var working: WeekSummary = _summary(_with({}, 0, catalog(100)), {0: "vocal", 9: "shift"})
	check_eq([working.headline, working.shifts], [H.ALL_STOPPED, 1], "有打工收入時，仍然先說課程全部停掉")


func test_fatigue_and_money_together() -> void:
	var session: GameSession = _with({}, 90, catalog(100))
	var summary: WeekSummary = _summary(session, {0: "vocal", 3: "drama", 6: "posture"})
	check_eq(summary.headline, H.ALL_STOPPED, "兩種原因同時發生")
	check_eq(_stops(summary), [[R.NO_CASH, [3, 6], 2, ["act", "charm"]], [R.EXHAUSTED, [0], 1, ["sing"]]], "格數多的在前")
	var even: WeekSummary = _summary(_with({}, 90, catalog(100)), {0: "vocal", 3: "drama"})
	check_eq(even.stops.map(func(stop: WeekSummary.Stop) -> int: return stop.reason), [R.EXHAUSTED, R.NO_CASH], "格數相同時，先發生的在前")


func test_working_and_resting() -> void:
	var working: WeekSummary = _summary(_with(), {0: "shift"})
	check_eq([working.headline, working.no_growth, working.shifts, working.is_blank], [H.WORKED, N.NO_LESSONS, 1, false], "沒有排課而有打工收入")
	var blank: WeekSummary = _summary(_with(), {})
	check_eq([blank.headline, blank.no_growth, blank.shifts, blank.is_blank], [H.RESTED, N.NO_LESSONS, 0, true], "完全沒有安排")
	check(blank.stops.is_empty() and blank.highlights.is_empty(), "沒有其他內容")
	var refused: WeekSummary = _summary(_with({}, 100), {0: "shift"})
	check_eq([refused.headline, refused.is_blank, _stops(refused)], [H.RESTED, false, [[R.EXHAUSTED, [0], 0, []]]], "排了打工但全部停掉，沒有收入")


func test_some_lessons_stop_while_others_grow() -> void:
	var summary: WeekSummary = _summary(_with({"act": 310}), {0: "vocal", 1: "vocal", 2: "vocal", 6: "vocal", 9: "scene_acting"})
	check_eq([summary.headline, _names(summary), summary.no_growth], [H.IMPROVED, ["sing"], N.NONE], "照常說成長")
	check_eq(_stops(summary), [[R.WEEKLY_LIMIT, [6], 1, ["sing"]], [R.LOCKED, [9], 1, ["act"]]], "超額與門檻分開")
	check_eq([summary.planned_lessons, summary.held_lessons], [5, 3], "排 5 堂上 3 堂")


## 首月不會自然遇到已經沒有成長空間，因此直接設定上限。
func test_no_room_left_to_grow() -> void:
	var session: GameSession = _with()
	session.state.candidates["mu"].potential.caps["sing"] = 320
	var summary: WeekSummary = _summary(session, {3: "vocal"})
	check_eq([summary.headline, _stops(summary)], [H.ALL_STOPPED, [[R.CAPPED, [3], 1, ["sing"]]]], "到頂")


# ---- 負債與結束

func test_every_standing_with_different_premises() -> void:
	# [寬限, 最後一週, 已經連續負債幾週, 現金, 週次] → [處境, 下週負債就會破產]
	for sample: Array in [
		[1, 4, 0, 60000, 1, S.SAFE, false],
		[1, 4, 0, 0, 1, S.LAST_CHANCE, true],
		[1, 4, 1, 0, 2, S.BANKRUPT, false],
		[1, 4, 1, 60000, 2, S.SAFE, false],
		[3, 8, 0, 0, 1, S.IN_DEBT, false],
		[3, 8, 1, 0, 2, S.IN_DEBT, false],
		[3, 8, 2, 0, 3, S.LAST_CHANCE, true],
		[3, 8, 3, 0, 4, S.BANKRUPT, false],
		[0, 4, 0, 60000, 1, S.SAFE, true],
		[0, 4, 0, 0, 1, S.BANKRUPT, false],
		[1, 4, 0, 60000, 4, S.ENDED, false],
		[1, 4, 0, 0, 4, S.ENDED_IN_DEBT, false],
		[1, 4, 1, 0, 4, S.BANKRUPT, false],
	]:
		# 目前的資料刻意與這一局不同，判斷只能使用這一局的前提。
		var rules: Catalog = catalog(60000, sample[1])
		rules.debt_grace_weeks = sample[0]
		var session: GameSession = new_session(rules)
		session.catalog.debt_grace_weeks = 9
		session.catalog.final_week = 99
		session.state.week = sample[4]
		session.state.plan = WeekPlan.new(sample[4])
		session.state.debt_weeks = sample[2]
		session.state.cash = sample[3]
		var expected: WeekOutlook = session.outlook(session.current_plan())
		check_eq([expected.standing(), expected.is_next_debt_fatal], [sample[5], sample[6]], "%s" % [sample])
		session.commit_week(session.current_plan())
		check_eq([session.settled_outlook().standing(), session.settled_outlook().is_next_debt_fatal], [sample[5], sample[6]], "結算後 %s" % [sample])


## 預告「下週再負債就會破產」之後，下一週真的負債時一定破產，沒有預告時一定不會。以正式規則一路玩到結束。
func test_the_fatal_warning_always_comes_true() -> void:
	var seen: Dictionary[bool, int] = {}
	for grace: int in [0, 1, 2, 3]:
		var rules: Catalog = catalog(20000, 9)
		rules.debt_grace_weeks = grace
		var session: GameSession = new_session(rules)
		while session.state.phase == GameState.Phase.PLANNING:
			session.commit_week(session.current_plan())
			var warned: bool = session.settled_outlook().is_next_debt_fatal
			session.close_report()
			if session.state.phase != GameState.Phase.PLANNING:
				break
			var next: WeekOutlook = session.outlook(session.current_plan())
			if next.is_in_debt():
				check_eq(next.is_bankrupt, warned, "寬限 %d 第 %d 週" % [grace, session.state.week])
				seen[warned] = seen.get(warned, 0) + 1
	check(seen.has(true) and seen.has(false), "兩種都有測到：%s" % seen)


## 正面的標題與破產、結束同時成立，兩者互不取代。
func test_good_news_never_hides_the_ending() -> void:
	var session: GameSession = _with({"sing": 395})
	session.state.debt_weeks = 1
	session.state.cash = 2000
	var plan: WeekPlan = _plan(session, {0: "vocal"})
	check_eq([session.summary_of(session.preview(plan)).headline, session.outlook(plan).standing()], [H.PROMOTED, S.BANKRUPT], "升級而破產")
	var last: GameSession = _with({"sing": 395}, 0, catalog(60000, 1))
	plan = _plan(last, {0: "vocal"})
	check_eq([last.summary_of(last.preview(plan)).headline, last.outlook(plan).standing()], [H.PROMOTED, S.ENDED], "升級而結束")


# ---- 契約

func test_an_unusable_plan_has_no_summary() -> void:
	var session: GameSession = _with()
	for slots: Dictionary in [{0: "joint"}, {0: "gone"}, {0: "shift", 1: "shift", 2: "shift", 3: "shift", 4: "shift", 5: "shift", 6: "shift"}]:
		check(session.summary_of(session.preview(_plan(session, slots))) == null, "%s" % [slots])
	check(session.summary_of(session.report(1)) == null, "還沒結算")


## 同一份輸入永遠得到相同的結果，不改變狀態、不使用亂數、不觸發存檔，回傳的內容也影響不到正式資料。
func test_the_summary_is_a_pure_question() -> void:
	var samples: Dictionary[String, GameSession] = sample_sessions()
	var asked: int = 0
	for label: String in samples:
		var session: GameSession = samples[label]
		var emitted: Array[int] = [0]
		session.progressed.connect(func() -> void: emitted[0] += 1)
		session.explored.connect(func() -> void: emitted[0] += 1)
		for report: WeekReport in [session.preview(session.current_plan()) if session.state.artist else null, session.report(session.state.week)]:
			if report == null:
				continue
			asked += 1
			var saved: String = JSON.stringify(SaveCodec.encode(session, 0, ""))
			var rules: Variant = dump(session.catalog)
			var given: Variant = dump(report)
			var first: WeekSummary = session.summary_of(report)
			var expected: Variant = dump(first)
			for stop: WeekSummary.Stop in first.stops:
				stop.slots.clear()
				stop.abilities.clear()
			for growth: AbilityGrowth in first.highlights:
				growth.after = 0
				growth.unlocked.clear()
			first.stops.clear()
			first.highlights.clear()
			check(dump(session.summary_of(report)) == expected, "%s：再問一次相同" % label)
			check(dump(report) == given and dump(session.catalog) == rules, "%s：週報與規則不變" % label)
			check(JSON.stringify(SaveCodec.encode(session, 0, "")) == saved and emitted[0] == 0, "%s：狀態與亂數不變，沒有觸發存檔" % label)
	check(asked > 5, "有問到：%d" % asked)


## 隨機的行程：預覽與結算相同，而且標題與帳本相符。六種情境都要遇到。
func test_random_weeks_agree_with_the_ledger() -> void:
	var courses: Array = catalog().courses.all.map(func(course: Courses.Course) -> String: return course.id)
	var seen: Dictionary[int, int] = {}
	for sample: int in 60:
		var session: GameSession = GameSession.new_game(catalog([60000, 9000, 1000][sample % 3], 6), sample + 1)
		Scout.sign(session, ["mu", "yuan"][sample % 2], 50)
		session.state.artist.fatigue = [0, 60, 100][sample % 3]
		if sample % 5 == 0:
			for ability: String in Abilities.IDS:
				session.state.artist.abilities[ability] = 955
				session.state.candidates[session.state.artist.id].potential.caps[ability] = 1000
		var rng: SeededRng = SeededRng.new(sample)
		while session.state.phase == GameState.Phase.PLANNING:
			var slots: Dictionary = {}
			var lessons: int = [0, 1, 4, 10][rng.roll(0, 3)]
			for count: int in lessons:
				slots[rng.roll(0, 20)] = courses[rng.roll(0, courses.size() - 1)]
			for count: int in rng.roll(0, 3):
				slots[rng.roll(0, 20)] = "shift"
			var summary: WeekSummary = _summary(session, slots)
			seen[summary.headline] = seen.get(summary.headline, 0) + 1
			var report: WeekReport = session.report(session.state.week)
			var grown: int = report.ability_gains.values().max() if report.ability_gains else 0
			check_eq(summary.headline in [H.PROMOTED, H.IMPROVED], grown > 0, "有沒有成長")
			check_eq(summary.no_growth == N.NONE, grown > 0, "沒有成長的原因")
			check_eq(summary.highlights.is_empty(), grown == 0, "標題的能力")
			check_eq(summary.headline == H.ACCUMULATED, grown == 0 and summary.held_lessons > 0, "上了課而不足 1 點")
			check_eq(summary.headline == H.ALL_STOPPED, summary.planned_lessons > 0 and summary.held_lessons == 0, "全部停掉")
			if summary.headline == H.IMPROVED:
				check(summary.highlights.all(func(growth: AbilityGrowth) -> bool: return growth.gain() == grown), "進步最多")
			check_eq(summary.headline == H.WORKED, slots.values().all(func(id: String) -> bool: return id == "shift") and report.income > 0, "打工")
			var stopped: Array = []
			for stop: WeekSummary.Stop in summary.stops:
				stopped.append_array(stop.slots)
			stopped.sort()
			check_eq(stopped, report.interrupted.map(func(entry: LedgerEntry) -> int: return entry.slot), "每一個停掉的格子剛好在一組")
			check_eq(summary.planned_lessons - summary.held_lessons, summary.stops.reduce(func(sum: int, stop: WeekSummary.Stop) -> int: return sum + stop.lessons, 0), "停掉的堂數")
			session.close_report()
	for kind: int in H.values():
		check(seen.has(kind), "有測到 %s：%s" % [H.find_key(kind), seen])


## 由第 10 版升級與第 11 版的存檔，讀出來的週報與結束的進度都問得到，再存再讀也相同。
func test_saved_games_of_both_versions() -> void:
	var counted: Dictionary[String, int] = {}
	for file: String in DirAccess.get_files_at("res://tests/fixtures/saves"):
		if not (file.begins_with("schema_10_") or file.begins_with("schema_11_")):
			continue
		write_bytes(store.path(ONE), FileAccess.get_file_as_bytes("res://tests/fixtures/saves/" + file))
		var session: GameSession = store.load_slot(ONE, _content.catalog).session
		if session == null or session.state.ledger.is_empty():
			continue
		for week: int in session.state.ledger:
			var summary: WeekSummary = session.summary_of(session.report(week))
			var gains: Array = session.report(week).ability_gains.values()
			check_eq(summary.headline in [H.PROMOTED, H.IMPROVED], not gains.is_empty() and gains.max() > 0, "%s 第 %d 週" % [file, week])
			counted[file.left(9)] = counted.get(file.left(9), 0) + 1
		var settled: WeekOutlook = session.settled_outlook()
		if settled == null:
			continue
		check_eq(settled.standing() == S.BANKRUPT, session.is_bankrupt(), "%s：破產" % file)
		if session.state.phase == GameState.Phase.FINISHED:
			check(settled.standing() in [S.BANKRUPT, S.ENDED, S.ENDED_IN_DEBT], "%s：已經結束" % file)
			check(not settled.is_next_debt_fatal, "%s：沒有下一週" % file)
		check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "%s：存檔" % file)
		var again: GameSession = store.load_slot(TWO, _content.catalog).session
		check(dump(again.summary_of(again.report(again.state.week))) == dump(session.summary_of(session.report(session.state.week))), "%s：再讀一次相同" % file)
		check(dump(again.settled_outlook()) == dump(settled), "%s：處境相同" % file)
	check(counted.get("schema_10", 0) > 20 and counted.get("schema_11", 0) > 5, "兩個版本都有測到：%s" % counted)
