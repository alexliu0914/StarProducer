extends TestCase
## 平衡模擬使用的四種候選規則。正式遊戲不使用，這裡確認模擬本身可信。

var _catalog: Catalog = ContentLoader.load_catalog().catalog


func _session(artist_id: String = "mu", value: int = 620) -> GameSession:
	var session: GameSession = Baseline.new_game(_catalog, 42)
	for id: String in Abilities.IDS:
		session.state.candidates[artist_id].potential.caps[id] = 1000
	Scout.sign(session, artist_id, 70)
	session.state.artist.abilities["sing"] = value
	session.state.cash = 1000000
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


## 不限制的方案與正式結算逐欄相同，因此模擬的對照組就是正式遊戲。
func test_the_control_group_is_the_official_game() -> void:
	var rng: SeededRng = SeededRng.new(5)
	var ids: Array = _catalog.courses.all.map(func(course: Courses.Course) -> String: return course.id) + ["shift", "rest", "rest", "vocal", "vocal"]
	for seed_value: int in range(1, 13):
		var official: GameSession = GameSession.new_game(_catalog, seed_value)
		Scout.sign(official, "mu" if seed_value % 2 else "yuan", 70)
		var trial: GameSession = GameSession.new(_catalog, official.state.copy(), official.rng)
		while official.state.phase != GameState.Phase.FINISHED:
			for slot: int in WeekPlan.SLOT_COUNT:
				var action: String = ids[rng.roll(0, ids.size() - 1)]
				official.set_slot(slot, action)
				trial.set_slot(slot, action)
			official.commit_week(official.state.plan)
			TrialRules.create("A").settle(_catalog, trial.state, trial.state.plan)
			check_eq(SaveCodec.encode(trial, 0, ""), SaveCodec.encode(official, 0, ""), "種子 %d 第 %d 週" % [seed_value, official.state.week])
			official.close_report()
			trial.close_report()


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
	crossing.state.artist.rests["sing"] = 0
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
	for setup: Callable in [func(state: GameState) -> void: state.cash = 0, func(state: GameState) -> void: state.artist.fatigue = 100, func(state: GameState) -> void: state.candidates["mu"].potential.caps["sing"] = 620]:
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
		check_eq(lab.catalog.final_week, 4, "正式週數")
	check_eq(ends[5], ends[0], "再次執行對照組")
	check(ends[0] > ends[2] and ends[2] > ends[3] and ends[3] > ends[1], "四週後：不限制、遞減、較強的遞減、每週 3 堂 %s" % [ends])
