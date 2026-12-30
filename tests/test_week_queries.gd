extends SaveTestCase
## 每週行程、預覽與週報的唯讀查詢。查詢不可改變遊戲，回傳的內容也不可通往正式資料。

const OK_OUTCOME: GameSession.Outcome = GameSession.Outcome.OK
const LIMIT: GameSession.Outcome = GameSession.Outcome.WEEKLY_LIMIT
const COURSE_IDS: Array[String] = ["vocal", "drama", "rhythm_basics", "posture", "speech_basics", "idea_sparks", "pop_singing", "drama_master"]

var _content: ContentLoader = ContentLoader.load_all()


func _plan(session: GameSession, slots: Dictionary) -> WeekPlan:
	var plan: WeekPlan = WeekPlan.new(session.state.week)
	for slot: int in slots:
		plan.slots[slot] = slots[slot]
	return plan


## 合法的隨機行程，涵蓋太累、超額、門檻不足與資金不足。
func _random_plan(session: GameSession, rng: SeededRng) -> WeekPlan:
	var plan: WeekPlan = WeekPlan.new(session.state.week)
	var shifts: int = 0
	for slot: int in WeekPlan.SLOT_COUNT:
		var roll: int = rng.roll(1, 10)
		if roll <= 5:
			plan.slots[slot] = COURSE_IDS[rng.roll(0, COURSE_IDS.size() - 1)]
		elif roll <= 8 and shifts < 6:
			shifts += 1
			plan.slots[slot] = "shift"
	return plan


## 執行每一個查詢，回傳全部結果。
func _ask_everything(session: GameSession, plan: WeekPlan) -> Array:
	var results: Array = [session.active_artist_id(), session.active_fatigue(), session.current_plan(), session.plan_problems(plan), session.plan_counts(plan),
		session.outlook(plan), session.settled_outlook(), session.preview(plan), session.weekly_lessons(plan)]
	for slot: int in [0, 7, 20]:
		results.append(session.activities_at(plan, slot))
		results.append(session.courses_at(plan, slot))
	for report: WeekReport in [session.preview(plan), session.report(session.state.week)]:
		if report:
			results.append(session.growth_of(report))
			results.append(session.summary_of(report))
			for entry: LedgerEntry in report.interrupted:
				results.append(session.explain_interruption(report, entry.slot))
	results.append(session.discoveries(session.state.week))
	return results


func _planned_courses(session: GameSession) -> WeekPlan:
	return _plan(session, {0: "vocal", 1: "vocal", 2: "vocal", 3: "vocal", 4: "drama", 5: "posture", 6: "shift", 7: "pop_singing", 8: "shift"})


func test_queries_never_change_the_game() -> void:
	var samples: Dictionary[String, GameSession] = sample_sessions()
	for label: String in samples:
		var session: GameSession = samples[label]
		session.use_story(_content.story)
		var emitted: Array[int] = [0]
		session.progressed.connect(func() -> void: emitted[0] += 1)
		session.explored.connect(func() -> void: emitted[0] += 1)
		var saved: String = JSON.stringify(SaveCodec.encode(session, 0, ""))
		var before: Dictionary = dump_session(session)
		var rules: Variant = dump(session.catalog.actions)
		for plan: WeekPlan in [session.current_plan(), _planned_courses(session), _plan(session, {0: "joint", 30: "shift"})]:
			_ask_everything(session, plan)
		_content.story.can_replay_signing(session)
		check(JSON.stringify(SaveCodec.encode(session, 0, "")) == saved, "%s：存檔內容不變" % label)
		check(dump_session(session) == before, "%s：狀態與主亂數不變" % label)
		check(dump(session.catalog.actions) == rules, "%s：規則資料不變" % label)
		check_eq(emitted[0], 0, "%s：不發出任何會觸發存檔的訊號" % label)


## 修改每一個回傳物件的每一個欄位，正式資料與下一次的查詢都不受影響。
func test_changing_a_result_never_reaches_the_game() -> void:
	var session: GameSession = new_session()
	session.state.artist.abilities["sing"] = 390
	var plan: WeekPlan = _planned_courses(session)
	for slot: int in plan.slots:
		session.set_slot(slot, plan.slots[slot])
	for stage: String in ["排程", "週報"]:
		if stage == "週報":
			check_eq(session.commit_week(session.current_plan()), OK_OUTCOME, "結算")
		var before: Dictionary = dump_session(session)
		var rules: Array = [dump(session.catalog.actions), dump(session.catalog.courses), dump(session.catalog.traits)]
		var expected: Variant = dump(_ask_everything(session, plan))
		for result: Variant in _ask_everything(session, plan):
			_spoil(result)
		check(dump_session(session) == before, "%s：正式狀態不變" % stage)
		check([dump(session.catalog.actions), dump(session.catalog.courses), dump(session.catalog.traits)] == rules, "%s：規則資料不變" % stage)
		check(dump(_ask_everything(session, plan)) == expected, "%s：再次查詢的結果不變" % stage)


## 上面的局沒有發現任何天賦，因此另外找有發現的局。
func test_changing_a_discovery_never_reaches_the_rules() -> void:
	var found: int = 0
	for sample: int in 40:
		var session: GameSession = GameSession.new_game(catalog(), sample + 1)
		Scout.sign(session, ["mu", "yuan"][sample % 2], 60)
		while session.state.phase == GameState.Phase.PLANNING and session.state.week <= 4:
			session.commit_week(_plan(session, {0: "speech_basics", 3: "rhythm_basics", 6: "posture", 9: "vocal", 12: "drama", 15: "idea_sparks", 18: "speech_basics"}))
			var week: int = session.state.week
			var rules: Variant = dump(session.catalog.traits)
			var expected: Variant = dump(session.discoveries(week))
			found += session.discoveries(week).size()
			_spoil(session.discoveries(week))
			check(dump(session.catalog.traits) == rules and dump(session.discoveries(week)) == expected, "種子 %d 第 %d 週" % [sample + 1, week])
			session.close_report()
	check(found > 5, "有測到發現：%d 項" % found)


func _spoil(value: Variant) -> void:
	if value is Array:
		for item: Variant in value:
			_spoil(item)
		if not (value as Array).is_read_only():
			(value as Array).clear()
	elif value is Dictionary:
		(value as Dictionary).clear()
	elif value is Object:
		for field: Dictionary in (value as Object).get_property_list():
			if not field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				continue
			var name: String = field["name"]
			_spoil((value as Object).get(name))
			match field["type"]:
				TYPE_INT:
					(value as Object).set(name, 2)
				TYPE_STRING:
					(value as Object).set(name, "spoiled")
				TYPE_BOOL:
					(value as Object).set(name, not (value as Object).get(name))


func test_the_active_artist() -> void:
	var session: GameSession = Baseline.new_game(catalog(), 42)
	check_eq([session.active_artist_id(), session.active_fatigue()], ["", 0], "簽約前沒有藝人")
	for id: String in ["mu", "yuan"]:
		var signed: GameSession = new_session(catalog(), id)
		check_eq([signed.active_artist_id(), signed.active_fatigue()], [id, 0], "剛簽約")
		signed.state.artist.fatigue = 37
		check_eq(signed.active_fatigue(), 37, "目前疲勞")


func test_the_current_plan_is_a_copy_and_only_exists_while_planning() -> void:
	var session: GameSession = session_at(2)
	fill_week(session)
	var plan: WeekPlan = session.current_plan()
	check_eq([plan.week, plan.slots], [2, session.state.plan.slots], "內容相同")
	plan.slots[20] = "shift"
	check(not session.state.plan.slots.has(20), "修改副本不影響行程")
	session.commit_week(session.current_plan())
	check_eq([session.current_plan().week, session.current_plan().slots.size()], [2, 0], "不在排程階段時是這一週的空行程")


func _problems(session: GameSession, plan: WeekPlan) -> Array:
	return session.plan_problems(plan).map(func(problem: PlanProblem) -> Array: return [problem.slot, problem.action_id, problem.reason])


func test_every_problem_in_a_plan_is_listed() -> void:
	var content: Catalog = catalog()
	content.actions["drama"].course.is_open = false
	var session: GameSession = new_session(content)
	var plan: WeekPlan = _plan(session, {9: "drama", 5: "joint", 2: "nothing", 0: "vocal", 1: "drama"})
	check_eq(_problems(session, plan), [[1, "drama", GameSession.Outcome.NOT_OPEN], [2, "nothing", GameSession.Outcome.UNKNOWN_ACTION], [5, "joint", GameSession.Outcome.EVENT_ONLY],
		[9, "drama", GameSession.Outcome.NOT_OPEN]], "依格子先後，每一格各自的原因")
	check_eq(session.check_plan(plan), GameSession.Outcome.NOT_OPEN, "能不能結算的原因就是第一個問題")
	plan = _plan(session, {20: "shift", 3: "shift", 0: "shift", 6: "shift", 9: "shift", 12: "shift", 15: "shift", 18: "shift"})
	check_eq(_problems(session, plan), [[18, "shift", LIMIT], [20, "shift", LIMIT]], "依先後第 7 格起才超過，與填入的順序無關")
	var full: WeekPlan = WeekPlan.new(1)
	for slot: int in WeekPlan.SLOT_COUNT:
		full.slots[slot] = "vocal" if slot % 2 else "rehearse"
	check_eq(_problems(session, full), [], "上限為 0 代表不限次數，超額的課也不是問題")
	check_eq(session.check_plan(full), OK_OUTCOME, "可以結算")


func test_a_plan_that_cannot_be_used_at_all_is_not_a_slot_problem() -> void:
	var session: GameSession = new_session()
	var stale: WeekPlan = WeekPlan.new(2)
	stale.slots[0] = "joint"
	check_eq([_problems(session, stale), session.check_plan(stale)], [[], GameSession.Outcome.STALE_WEEK], "別的週次")
	var outside: WeekPlan = _plan(session, {0: "joint", 21: "shift"})
	check_eq([_problems(session, outside), session.check_plan(outside)], [[], GameSession.Outcome.SLOT_OUT_OF_RANGE], "格子超出範圍")


## 能不能結算只有一個來源。隨機的行程，兩種問法永遠一致。
func test_problems_and_the_check_always_agree() -> void:
	var content: Catalog = catalog()
	content.actions["drama"].course.is_open = false
	var session: GameSession = new_session(content)
	var rng: SeededRng = SeededRng.new(7)
	var ids: Array[String] = ["shift", "shift", "vocal", "drama", "joint", "nothing", "rehearse", "rest"]
	var illegal: int = 0
	for sample: int in 300:
		var plan: WeekPlan = WeekPlan.new(1)
		for filled: int in rng.roll(0, 9):
			plan.slots[rng.roll(0, 20)] = ids[rng.roll(0, ids.size() - 1 if sample % 2 else 2)]
		var problems: Array[PlanProblem] = session.plan_problems(plan)
		check_eq(session.check_plan(plan), problems[0].reason if not problems.is_empty() else OK_OUTCOME, "第 %d 份" % sample)
		illegal += int(not problems.is_empty())
	check(illegal > 50 and illegal < 250, "合法與不合法都有測到：%d" % illegal)


func test_plan_counts_show_what_the_week_is_made_of() -> void:
	var session: GameSession = new_session()
	check_eq(session.plan_counts(session.current_plan()), {"rest": 21} as Dictionary[String, int], "空白的一週就是休息")
	var plan: WeekPlan = _plan(session, {0: "shift", 1: "vocal", 2: "rest", 3: "shift", 4: "drama", 5: "rehearse", 6: "vocal"})
	var counts: Dictionary[String, int] = session.plan_counts(plan)
	check_eq(counts, {"course": 3, "shift": 2, "rehearse": 1, "rest": 15} as Dictionary[String, int], "課程合併計算，主動休息與空格相同")
	check_eq([counts.keys()[0], counts.keys()[-1]], ["course", "rest"], "課程在最前，休息在最後")
	check(not session.catalog.actions.has(Catalog.Action.COURSE), "課程的代號不可與行程的 ID 相同")
	plan.slots[7] = "nothing"
	check_eq(session.plan_counts(plan)["nothing"], 1, "已不存在的行程也要數到，加總才會是 21")


func test_activities_and_their_names_come_from_data() -> void:
	var session: GameSession = new_session()
	var offers: Array[ActivityOffer] = session.activities_at(session.current_plan(), 0)
	check_eq(offers.map(func(offer: ActivityOffer) -> String: return offer.id), ["rest", "shift"], "不列出課程、事件專用與暫時不開放的排練")
	check_eq(offers.map(func(offer: ActivityOffer) -> String: return offer.name), ["休息", "打工"], "名稱")
	check_eq([session.catalog.name_of("rehearse"), session.catalog.name_of("vocal"), session.catalog.name_of("nothing")], ["排練", "基礎發聲", ""], "任何行程都查得到名稱，不存在時為空")
	# P4-D3：只隱藏入口。規則、既有行程與結算都照舊。
	check_eq(session.set_slot(3, "rehearse"), OK_OUTCOME, "排練仍然是合法的行程")
	check(session.preview(session.current_plan()).entries[3].action_id == "rehearse", "照常執行")


func test_what_an_activity_would_do_in_this_slot() -> void:
	var session: GameSession = new_session()
	Scout.sign(session, "mu")
	session.state.artist.contract.company_share = 60
	var plan: WeekPlan = _plan(session, {0: "vocal", 1: "drama"})
	var shift: ActivityOffer = session.activities_at(plan, 2)[1]
	check_eq([shift.income, shift.cost, shift.fatigue_before, shift.fatigue_after, shift.used, shift.weekly_limit], [3000, 0, 30, 42, 0, 6], "依這一格之前的行程計算")
	check(shift.can_plan() and shift.reason == LedgerEntry.Reason.PLANNED and shift.explain() == "", "可以排")
	var rest: ActivityOffer = session.activities_at(plan, 2)[0]
	check_eq([rest.fatigue_before, rest.fatigue_after, rest.income], [30, 10, 0], "休息")


func test_the_seventh_shift_is_explained_differently_from_a_full_course() -> void:
	var session: GameSession = new_session()
	var plan: WeekPlan = _plan(session, {0: "shift", 3: "shift", 6: "shift", 9: "shift", 12: "shift", 15: "shift"})
	var extra: ActivityOffer = session.activities_at(plan, 18)[1]
	check_eq([extra.outcome, extra.used], [LIMIT, 6], "第 7 格不能排")
	check(not extra.can_plan() and extra.explain() == "打工一週最多 6 格", "說明：%s" % extra.explain())
	check_eq([extra.income, extra.fatigue_before, extra.fatigue_after], [0, 0, 0], "不能排的不提供試算")
	var same: ActivityOffer = session.activities_at(plan, 3)[1]
	check_eq([same.outcome, same.used], [OK_OUTCOME, 5], "已經是打工的那一格不把自己算進去")


func test_an_exhausted_artist_cannot_work_either() -> void:
	var session: GameSession = new_session()
	session.state.artist.fatigue = 85
	var shift: ActivityOffer = session.activities_at(session.current_plan(), 0)[1]
	check(shift.can_plan() and shift.reason == LedgerEntry.Reason.EXHAUSTED, "排得進去，但會改成休息")
	check_eq([shift.explain(), shift.income, shift.fatigue_after], ["太累了，需要先休息", 0, 65], "說明與結果")


func test_activities_are_empty_when_the_plan_is_unusable() -> void:
	var session: GameSession = new_session()
	# 行程有不符合限制的格子時仍然有選項，玩家才能逐格修正（SAVE-005C）。整份行程不能使用時才是空的。
	var offers: Array[ActivityOffer] = session.activities_at(_plan(session, {0: "joint"}), 1)
	check(offers.any(func(offer: ActivityOffer) -> bool: return offer.id == Catalog.REST and offer.can_plan()), "行程有問題時仍然可以選休息")
	check(session.activities_at(WeekPlan.new(session.state.week + 1), 1).is_empty(), "別週的行程")
	check(session.activities_at(_plan(session, {21: "shift"}), 1).is_empty(), "格子超出範圍的行程")
	check(session.activities_at(session.current_plan(), 21).is_empty(), "沒有這一格")
	check(Baseline.new_game(catalog(), 42).activities_at(WeekPlan.new(1), 0).is_empty(), "還沒簽約")


## 預覽與實際結算完全相同，並正確預告破產與最後一週。
func test_the_outlook_matches_what_really_happens() -> void:
	var seen: Dictionary[String, int] = {}
	for cash: int in [3000, 20000, 60000]:
		for sample: int in 12:
			var session: GameSession = GameSession.new_game(catalog(cash), sample + 1)
			Scout.sign(session, ["mu", "yuan"][sample % 2], 50)
			var rng: SeededRng = SeededRng.new(sample + cash)
			while session.state.phase == GameState.Phase.PLANNING:
				var plan: WeekPlan = _random_plan(session, rng)
				var expected: WeekOutlook = session.outlook(plan)
				check(session.settled_outlook() == null, "排程時還沒有結算的結果")
				check(dump(expected.report) == dump(session.preview(plan)), "與預覽是同一份")
				session.commit_week(plan)
				var actual: WeekOutlook = session.settled_outlook()
				check(dump(actual) == dump(expected), "預覽與結算相同")
				check_eq([actual.is_in_debt(), actual.is_bankrupt], [session.state.cash < 0, session.is_bankrupt()], "負債與破產")
				check_eq(actual.report.fatigue_end, session.active_fatigue(), "結束時的疲勞")
				var week: int = session.state.week
				session.close_report()
				check_eq(session.state.phase == GameState.Phase.FINISHED, actual.is_final, "第 %d 週之後會不會結束" % week)
				var kind: String = "破產" if actual.is_bankrupt else ("最後一週負債" if actual.is_final and actual.is_in_debt() else ("負債" if actual.is_in_debt() else "正常"))
				seen[kind] = seen.get(kind, 0) + 1
			check(dump(session.settled_outlook().report) == dump(session.report(session.state.week)), "結束之後仍查得到最後一週")
	for kind: String in ["破產", "最後一週負債", "負債", "正常"]:
		check(seen.has(kind), "有測到「%s」：%s" % [kind, seen])
	check(new_session().outlook(WeekPlan.new(9)) == null, "行程不能使用時沒有結果")


func test_fatigue_in_the_report_ignores_the_rent_row() -> void:
	var session: GameSession = new_session()
	session.state.artist.fatigue = 10
	var plan: WeekPlan = _plan(session, {0: "vocal", 1: "drama", 2: "posture", 3: "speech_basics", 18: "vocal", 19: "drama", 20: "posture"})
	var report: WeekReport = session.preview(plan)
	check_eq([report.fatigue_start, report.fatigue_peak, report.fatigue_end], [10, 70, 45], "開始、最高與結束")
	check_eq(report.slowed.map(func(entry: LedgerEntry) -> int: return entry.slot), [3], "第 4 堂開始前疲勞 55，成長減少")
	session.commit_week(plan)
	session.close_report()
	check_eq(session.outlook(session.current_plan()).report.fatigue_start, 45, "原樣帶到下一週")
	var rested: GameSession = new_session()
	rested.state.artist.fatigue = 90
	check_eq(rested.preview(rested.current_plan()).fatigue_peak, 90, "一開始就是最高時，也要算進去")


## 疲勞剛好等於門檻時，成長就已經減少。
func test_a_lesson_exactly_at_the_tired_threshold_is_slowed() -> void:
	for sample: Array in [[49, 0], [50, 1]]:
		var session: GameSession = new_session()
		session.state.artist.fatigue = sample[0]
		check_eq(session.preview(_plan(session, {0: "vocal"})).slowed.size(), sample[1], "疲勞 %d" % sample[0])


## 預覽、週報與選課時的說明是同一句話。
func test_interruptions_are_explained_the_same_everywhere() -> void:
	var reasons: Dictionary[LedgerEntry.Reason, int] = {}
	for sample: int in 40:
		var session: GameSession = GameSession.new_game(catalog([60000, 4000][sample % 2]), sample + 1)
		Scout.sign(session, ["mu", "yuan"][sample % 2], 50)
		var rng: SeededRng = SeededRng.new(sample)
		for week: int in 3:
			if session.state.phase != GameState.Phase.PLANNING:
				break
			var plan: WeekPlan = _random_plan(session, rng)
			var preview: WeekReport = session.preview(plan)
			var words: Dictionary[int, String] = {}
			for entry: LedgerEntry in preview.interrupted:
				words[entry.slot] = session.explain_interruption(preview, entry.slot)
				reasons[entry.reason] = reasons.get(entry.reason, 0) + 1
				check(not words[entry.slot].is_empty(), "一定有說明")
				for offer: CourseOffer in session.courses_at(plan, entry.slot):
					if offer.course.id == entry.planned_id:
						check_eq(words[entry.slot], offer.explain(), "與選課時相同")
			session.commit_week(plan)
			var report: WeekReport = session.report(session.state.week)
			for slot: int in words:
				check_eq(session.explain_interruption(report, slot), words[slot], "週報與預覽相同")
			for entry: LedgerEntry in report.entries:
				if entry.slot != LedgerEntry.NO_SLOT and entry.reason == LedgerEntry.Reason.PLANNED:
					check_eq(session.explain_interruption(report, entry.slot), "", "照常執行的格子沒有說明")
			session.close_report()
	for reason: LedgerEntry.Reason in [LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.WEEKLY_LIMIT]:
		check(reasons.has(reason), "有測到 %s" % LedgerEntry.Reason.find_key(reason))


## 帳本裡沒上成的課不記錄能力，直接顯示會變成「目前 0」。
func test_a_locked_course_is_explained_with_the_ability_at_that_moment() -> void:
	var session: GameSession = new_session()
	var plan: WeekPlan = _plan(session, {0: "pop_singing", 1: "vocal", 2: "pop_singing", 3: "drama_master"})
	session.commit_week(plan)
	var report: WeekReport = session.report(1)
	check_eq([0, 2, 3].map(func(slot: int) -> String: return session.explain_interruption(report, slot)),
		["歌藝需要 400，目前 320", "歌藝需要 400，目前 332", "演技需要 600，目前 180"], "第一週：開局的能力與同一週稍早的成長")
	session.close_report()
	session.commit_week(_plan(session, {0: "pop_singing"}))
	check_eq(session.explain_interruption(session.report(2), 0), "歌藝需要 400，目前 332", "第二週：由上一週的帳本接續")
	check_eq(session.explain_interruption(session.report(1), 0), "歌藝需要 400，目前 320", "重看第一週時仍是當時的能力")
	session.state.candidates["mu"].potential.caps["sing"] = 332
	session.close_report()
	var capped: WeekReport = session.preview(_plan(session, {0: "vocal"}))
	check_eq(session.explain_interruption(capped, 0), "歌藝已經沒有成長空間", "首月不會自然出現，以指定的上限測試")


func test_locked_courses_say_how_much_is_missing() -> void:
	var session: GameSession = new_session()
	var plan: WeekPlan = _plan(session, {0: "vocal", 1: "vocal", 2: "vocal"})
	var missing: Dictionary[String, int] = {}
	for offer: CourseOffer in session.courses_at(plan, 3):
		missing[offer.course.id] = offer.missing()
	check_eq([missing["vocal"], missing["pop_singing"], missing["vocal_master"], missing["scene_acting"]], [0, 44, 244, 220], "已經上滿時，仍然看得出門檻還差多少")
	check_eq(missing.size(), 18, "18 門課全部可見")


func _growth(session: GameSession, report: WeekReport) -> Array:
	return session.growth_of(report).map(func(growth: AbilityGrowth) -> Array:
		return [growth.ability, growth.before, growth.after, growth.grade_before, growth.grade_after, growth.unlocked.map(func(course: Courses.Course) -> String: return course.id)])


func test_growth_shows_promotions_and_newly_unlocked_courses() -> void:
	var session: GameSession = new_session()
	session.state.artist.abilities["sing"] = 390
	var plan: WeekPlan = _plan(session, {0: "vocal", 1: "drama", 3: "vocal", 6: "shift"})
	var expected: Array = [["sing", 390, 410, "C", "B", ["pop_singing"]], ["act", 180, 194, "E", "E", []]]
	check_eq(_growth(session, session.preview(plan)), expected, "預覽")
	session.commit_week(plan)
	check_eq(_growth(session, session.report(1)), expected, "週報")
	var sing: AbilityGrowth = session.growth_of(session.report(1))[0]
	check_eq([sing.gain(), sing.is_promoted()], [20, true], "增加與升級")
	session.close_report()
	session.commit_week(_plan(session, {0: "vocal"}))
	check_eq(_growth(session, session.report(2))[0][5], [], "已經解鎖的不再提醒")
	session.close_report()
	session.commit_week(session.current_plan())
	check_eq(_growth(session, session.report(3)), [], "整週休息時沒有成長")


func test_exact_thresholds_and_closed_courses_when_unlocking() -> void:
	for sample: Array in [[384, 396, false], [388, 400, true], [400, 409, false]]:
		var session: GameSession = new_session()
		session.state.artist.abilities["sing"] = sample[0]
		var growth: AbilityGrowth = session.growth_of(session.preview(_plan(session, {0: "vocal"})))[0]
		check_eq([growth.after, not growth.unlocked.is_empty()], [sample[1], sample[2]], "由 %d 開始" % sample[0])
	var content: Catalog = catalog()
	content.actions["pop_singing"].course.is_open = false
	var closed: GameSession = new_session(content)
	closed.state.artist.abilities["sing"] = 390
	check(closed.growth_of(closed.preview(_plan(closed, {0: "vocal"})))[0].unlocked.is_empty(), "還沒開放的課不說已解鎖")


## 由帳本推算的發現，與結算當下真正發現的相同，讀檔之後也一樣。
func test_discoveries_match_what_was_learned_that_week() -> void:
	var found: int = 0
	for sample: int in 40:
		var artist_id: String = ["mu", "yuan"][sample % 2]
		var session: GameSession = GameSession.new_game(catalog(), sample + 1)
		Scout.sign(session, artist_id, 60)
		var expected: Dictionary[int, Array] = {}
		var rng: SeededRng = SeededRng.new(sample)
		while session.state.phase == GameState.Phase.PLANNING:
			var known: Array = session.state.candidates[artist_id].known_traits.keys()
			var week: int = session.state.week
			session.commit_week(_random_plan(session, rng))
			expected[week] = session.state.candidates[artist_id].known_traits.keys().filter(func(id: String) -> bool: return not id in known)
			session.close_report()
		var loaded: GameSession = SaveCodec.decode(body_of(session), session.catalog).session
		for week: int in expected:
			for game: GameSession in [session, loaded]:
				check_eq(game.discoveries(week).map(func(item: Traits.Trait) -> String: return item.id), expected[week], "種子 %d 第 %d 週" % [sample + 1, week])
			found += expected[week].size()
	check(found > 10, "有測到發現：%d 項" % found)
	check(new_session().discoveries(1).is_empty(), "還沒結算")
	check(Baseline.new_game(catalog(), 42).discoveries(1).is_empty(), "還沒簽約")


## 第 10 版的凍結樣本，經正式的步驟升級成目前的格式。
func _upgraded(file: String) -> Dictionary:
	return SaveMigrations.new().upgrade(SaveEnvelope.unpack(FileAccess.get_file_as_bytes(file), SaveMigrations.CURRENT_SCHEMA).body, 10)


## 由舊版升級的進度接著玩。第 6 版以前的天賦是升級時才補上的，無法確定是哪一週發現，因此不回答，不可猜錯。
func test_discoveries_in_upgraded_saves_are_right_or_silent() -> void:
	var found: int = 0
	var silent: int = 0
	for file: String in DirAccess.get_files_at("res://tests/fixtures/saves"):
		if not file.begins_with("schema_10_") or not file.ends_with(".json"):
			continue
		var session: GameSession = SaveCodec.decode(_upgraded("res://tests/fixtures/saves/" + file), catalog()).session
		if session.state.artist == null:
			continue
		var known_traits: Dictionary = session.state.candidates[session.active_artist_id()].known_traits
		while session.state.phase != GameState.Phase.FINISHED:
			if session.state.phase == GameState.Phase.PLANNING:
				var known: Array = known_traits.keys()
				session.commit_week(_plan(session, {0: "speech_basics", 3: "rhythm_basics", 6: "posture", 9: "vocal", 12: "drama", 15: "idea_sparks", 18: "speech_basics"}))
				known_traits = session.state.candidates[session.active_artist_id()].known_traits
				var expected: Array = known_traits.keys().filter(func(id: String) -> bool: return not id in known)
				if session.state.candidates[session.active_artist_id()].traits.generation == 0:
					silent += expected.size()
					expected = []
				check_eq(session.discoveries(session.state.week).map(func(item: Traits.Trait) -> String: return item.id), expected, "%s 第 %d 週" % [file, session.state.week])
				found += expected.size()
			session.close_report()
	check(found > 5 and silent > 5, "兩種都有測到：%d、%d 項" % [found, silent])


## 第 7 版以前的帳本沒有記錄疲勞倍率，但有記錄疲勞，不可說成沒有受到影響。
func test_slowed_lessons_in_an_old_ledger() -> void:
	var body: Dictionary = _upgraded("res://tests/fixtures/saves/schema_10_from_7_report.json")
	var report: WeekReport = SaveCodec.decode(body, catalog()).session.report(1)
	check_eq(report.slowed.size(), report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat != "" and entry.fatigue_before >= 50).size(), "成長減半的課")
	check_eq(report.slowed.size(), 10, "這份存檔有 10 堂")


## 日後調整天賦資料時，推算的結果可能與當時不同。不論如何都不可說出玩家還不知道的天賦。
func test_discoveries_never_leak_an_unknown_trait() -> void:
	for sample: int in 20:
		var session: GameSession = GameSession.new_game(catalog(), sample + 1)
		Scout.sign(session, "mu", 60)
		session.commit_week(_plan(session, {0: "vocal"}))
		for item: Traits.Trait in session.catalog.traits.all.values():
			item.lessons = 1
		check(session.discoveries(1).is_empty(), "種子 %d" % (sample + 1))


## 簽約的劇情被中斷後可以重看，只在第 1 週還沒結算時提供。重看不改變任何內容。
func test_an_interrupted_signing_story_can_be_replayed() -> void:
	for id: String in ["mu", "yuan"]:
		var story: Story = _content.story
		var session: GameSession = new_session(catalog(), id)
		session.use_story(story)
		check(not story.can_replay_signing(Baseline.new_game(catalog(), 42)), "還沒簽約")
		check(story.can_replay_signing(session), "一句都還沒看")
		var player: StoryPlayer = StoryPlayer.new(session, story.scene_for(session, id, Story.SIGNED).id)
		player.advance()
		check(story.can_replay_signing(session), "看到一半")
		var again: StoryPlayer = StoryPlayer.new(session, story.scene_for(session, id, Story.SIGNED).id)
		var lines: int = 0
		while again.step:
			lines += 1
			check(story.can_replay_signing(session) or again.step.next == "", "還沒看完之前都可以重看")
			again.advance()
		check(lines > 2, "由開頭重播")
		check(not story.can_replay_signing(session), "看完之後不再提供")
		var before: String = JSON.stringify(SaveCodec.encode(session, 0, ""))
		Scout.play(story, session, id, Story.SIGNED)
		check(JSON.stringify(SaveCodec.encode(session, 0, "")) == before, "重看不重複任何效果")
		var later: GameSession = new_session(catalog(), id)
		later.commit_week(later.current_plan())
		check(not story.can_replay_signing(later), "第一週結算之後不再提供")
		later.close_report()
		check_eq(later.state.phase, GameState.Phase.PLANNING, "第 2 週的排程")
		check(not story.can_replay_signing(later), "第 2 週也不再提供")
