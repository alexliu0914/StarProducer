extends TestCase
## 平衡模擬使用的候選規則。正式遊戲採用方案 B，這裡確認模擬本身可信，並且與正式結算一致。

var _catalog: Catalog = ContentLoader.load_catalog().catalog


func _session(artist_id: String = "mu", value: int = 620) -> GameSession:
	var session: GameSession = Baseline.new_game(_catalog, 42)
	for id: String in Abilities.IDS:
		StateAccess.potential(session.state, artist_id).caps[id] = 1000
	Scout.sign(session, artist_id, 70)
	StateAccess.artist(session.state).abilities["sing"] = value
	StateAccess.set_cash(session.state, 1000000)
	return session


func _settle(rule_id: String, session: GameSession, slots: Dictionary) -> Array:
	for slot: int in slots:
		check_eq(session.set_slot(slot, slots[slot]), GameSession.Outcome.OK, "排入")
	TrialRules.create(rule_id).settle(_catalog, session.state, session.state.plan)
	return session.state.ledger[session.state.week]


## 規格的倍率，第 7 堂以後與第 6 堂相同。
func test_percentages_match_the_proposal() -> void:
	for sample: Array in [["A", [100, 100, 100, 100, 100, 100, 100]], ["B", [100, 100, 100, 0, 0, 0, 0]], ["C", [100, 100, 100, 50, 25, 10, 10]], ["D", [100, 100, 75, 35, 15, 5, 5]], ["E", [100, 100, 100, 0, 0, 0, 0]]]:
		check_eq(range(1, 8).map(TrialRules.create(sample[0]).percent_of), sample[1], sample[0])


## 採用的方案 B 與正式結算逐週比較：當時的模擬和正式規則是兩份獨立的程式，除了停課的紀錄方式，每個數字都必須相同。
## 不限制的方案則與解除每週上限的正式結算完全相同。
func test_the_official_rules_match_the_adopted_option() -> void:
	var stopped: int = 0
	for rule_id: String in ["B", "A"]:
		_catalog.courses.weekly_limit = 3 if rule_id == "B" else WeekPlan.SLOT_COUNT
		var rng: SeededRng = SeededRng.new(5)
		var ids: Array = _catalog.courses.all.map(func(course: Courses.Course) -> String: return course.id) + ["shift", "rest", "rest"] + ["vocal", "vocal", "vocal", "drama", "drama", "drama"]
		for seed_value: int in range(1, 25):
			var official: GameSession = GameSession.new_game(_catalog, seed_value)
			Scout.sign(official, "mu" if seed_value % 2 else "yuan", 70)
			var trial: GameSession = GameSession.new(_catalog, official.state.copy(), official.rng)
			while official.state.phase != GameState.Phase.FINISHED:
				for slot: int in WeekPlan.SLOT_COUNT:
					var action: String = ids[rng.roll(0, ids.size() - 1)]
					official.set_slot(slot, action)
					trial.set_slot(slot, action)
				official.commit_week(official.state.plan)
				TrialRules.create(rule_id).settle(_catalog, trial.state, trial.state.plan)
				stopped += official.report(official.state.week).interrupted.filter(func(entry: LedgerEntry) -> bool: return entry.reason == LedgerEntry.Reason.WEEKLY_LIMIT).size()
				check_eq(_numbers(trial), _numbers(official), "%s 種子 %d 第 %d 週" % [rule_id, seed_value, official.state.week])
				official.close_report()
				trial.close_report()
	check(stopped > 40, "樣本包含足夠的超額課程，實際 %d" % stopped)


## 不含原因與排定的動作：當時的模擬把超額的課直接記成主動休息。
func _numbers(session: GameSession) -> Array:
	return [StateAccess.cash(session.state), StateAccess.debt_weeks(session.state), StateAccess.artist(session.state).abilities, StateAccess.artist(session.state).rests, StateAccess.artist(session.state).fatigue,
		StateAccess.knowledge(session.state, StateAccess.artist(session.state).id).known_traits.keys(), StateAccess.knowledge(session.state, StateAccess.artist(session.state).id).trait_progress,
		session.state.ledger[session.state.week].map(func(entry: LedgerEntry) -> Array: return [entry.action_id, entry.expense, entry.income, entry.cash_after, entry.stat, entry.ability_after, entry.rest, entry.effect, entry.fatigue_after])]


## 次數由不同等級共用，換課程 ID 不能繞過限制，不同能力互不影響。
func test_levels_share_the_count_but_abilities_do_not() -> void:
	var entries: Array = _settle("B", _session(), {0: "vocal", 1: "pop_singing", 3: "vocal_master", 4: "vocal", 5: "drama", 6: "pop_singing", 7: "drama"})
	check_eq([0, 1, 3, 4, 5, 6, 7].map(func(slot: int) -> String: return entries[slot].stat), ["sing", "sing", "sing", "", "act", "", "act"], "歌藝三堂後停止，演技照常")
	check_eq([entries[4].expense, entries[4].action_id, entries[4].fatigue_after < entries[4].fatigue_before], [0, "rest", true], "免費休息")


## 遞減只影響成長，不影響費用與疲勞。跨過能力階段時仍然精確。
func test_repeated_lessons_shrink_exactly() -> void:
	for rule_id: String in ["C", "D"]:
		var session: GameSession = _session("mu", 500)
		# 每堂之後休息，因此疲勞不影響成長。
		var slots: Dictionary = {}
		for order: int in 6:
			slots[order * 3] = "vocal"
		var entries: Array = _settle(rule_id, session, slots)
		var exact: int = 500 * 1000000
		for order: int in 6:
			var entry: LedgerEntry = entries[order * 3]
			exact += 12 * 75 * TrialRules.create(rule_id).percent_of(order + 1) * 100
			check_eq([entry.ability_after * 1000000 + entry.rest, entry.expense, entry.condition], [exact, 1500, 100], "%s 第 %d 堂" % [rule_id, order + 1])
	var crossing: GameSession = _session("mu", 399)
	StateAccess.artist(crossing.state).rests["sing"] = 0
	var entries: Array = _settle("C", crossing, {0: "drama", 1: "rest", 2: "vocal"})
	check_eq(entries[2].ability_after * 1000000 + entries[2].rest, 408250000, "第一堂不遞減：1 + 11 × 75%")


## 改成休息的課不消耗次數。每週重新計算。
func test_only_real_lessons_are_counted() -> void:
	var session: GameSession = _session("mu", 390)
	# 門檻不足的兩堂不計算，之後三堂都有完整的成長。
	var entries: Array = _settle("D", session, {0: "vocal_master", 1: "vocal_master", 3: "vocal", 6: "vocal", 9: "vocal"})
	check_eq([entries[0].reason, entries[1].reason], [LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.LOCKED], "門檻不足")
	var second: int = (entries[6].ability_after - entries[6].ability_before) * 1000000 + entries[6].rest - entries[3].rest
	check_eq(second, 12 * 75 * 10000, "第二堂真正的課仍是 100%")
	session.close_report()
	entries = _settle("D", session, {0: "vocal"})
	check_eq((entries[0].ability_after - entries[0].ability_before) * 1000000 + entries[0].rest - session.state.ledger[1][9].rest, 12 * 75 * 10000, "下一週重新計算")
	for setup: Callable in [func(state: GameState) -> void: StateAccess.set_cash(state, 0), func(state: GameState) -> void: StateAccess.artist(state).fatigue = 100, func(state: GameState) -> void: StateAccess.potential(state, "mu").caps["sing"] = 620]:
		var stopped: GameSession = _session()
		setup.call(stopped.state)
		var rules: TrialRules = TrialRules.create("B")
		for slot: int in 4:
			stopped.set_slot(slot, "vocal")
		rules.settle(_catalog, stopped.state, stopped.state.plan)
		check(rules.stopped == 0 or stopped.state.ledger[1].filter(func(entry: LedgerEntry) -> bool: return entry.stat != "").size() == 3, "沒有真的上課就不會用完次數")


## 模擬結束後，正式資料必須還原。
func test_simulations_leave_the_catalog_untouched() -> void:
	var lab: TrainingLab = TrainingLab.new()
	var before: Array = lab.catalog.courses.stages.map(func(stage: Courses.Stage) -> int: return stage.percent)
	var setup: TrainingLab.Setup = TrainingLab.Setup.new()
	setup.artist = "mu"
	setup.targets = ["sing"]
	setup.weeks = 8
	setup.lessons = 6
	setup.traits = lab.kit("mu", ["fluent", "supple", "camera_shy"])
	var ends: Array[int] = []
	for rule_id: String in ["A", "B", "C", "D", "E", "A"]:
		ends.append(lab.run(setup, TrialRules.create(rule_id)).values[0]["sing"])
		check_eq(lab.catalog.courses.stages.map(func(stage: Courses.Stage) -> int: return stage.percent), before, "%s 之後的能力階段" % rule_id)
		check_eq([lab.catalog.final_week, lab.catalog.courses.weekly_limit], [4, 3], "正式週數與每週上限")
	check_eq(ends[5], ends[0], "再次執行對照組")
	check(ends[0] > ends[2] and ends[2] > ends[3] and ends[3] > ends[1], "四週後：不限制、遞減、較強的遞減、每週 3 堂 %s" % [ends])
