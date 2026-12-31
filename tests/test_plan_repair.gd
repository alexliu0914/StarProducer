extends SaveTestCase
## 尚未執行的行程不符合目前的排程限制時：存檔照常讀取、原樣保留，列出每一格的問題，可以逐格或一次修正，修正前不能結算。
## 已經結算的帳本仍然嚴格檢查。規格見 docs/SAVE-005-PLAN.md 的「舊行程與目前規則不相容」。

const OK: GameSession.Outcome = GameSession.Outcome.OK
const UNKNOWN: GameSession.Outcome = GameSession.Outcome.UNKNOWN_ACTION
const EVENT_ONLY: GameSession.Outcome = GameSession.Outcome.EVENT_ONLY
const NOT_OPEN: GameSession.Outcome = GameSession.Outcome.NOT_OPEN
const LIMIT: GameSession.Outcome = GameSession.Outcome.WEEKLY_LIMIT
const REJECTED: LoadResult.Status = LoadResult.Status.REJECTED
const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const SHIFTS: Array[int] = [0, 3, 6, 9, 12, 15]
const KINDS: Array[String] = ["第 10 版升級", "第 11 版"]

var _content: ContentLoader = ContentLoader.load_all()
var _results: Array[SaveResult] = []


class BreakableFiles extends SaveFiles:
	var is_broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


## 可以排入任何行程的資料，用來準備之後會變成不合法的行程。
func _permissive() -> Catalog:
	var content: Catalog = catalog()
	content.actions["joint"].event_only = false
	content.actions["shift"].weekly_limit = 0
	return content


## 調整後的資料。shift_limit 為打工的每週上限，closed 為關閉的課程，removed 為移除的行程。
func _rules(shift_limit: int = 6, closed: Array[String] = [], removed: Array[String] = []) -> Catalog:
	var content: Catalog = catalog()
	content.actions["shift"].weekly_limit = shift_limit
	for id: String in closed:
		content.actions[id].course.is_open = false
	for id: String in removed:
		content.actions.erase(id)
	return content


## 第 2 週、排好指定行程的遊戲。第 1 週只有打工與歌唱課，之後移除排練也不影響已經結算的帳本。
func _planned(slots: Dictionary[int, String]) -> GameSession:
	var session: GameSession = new_session(_permissive())
	for slot: int in SHIFTS:
		session.set_slot(slot, "shift")
	session.set_slot(1, "vocal")
	session.commit_week(session.current_plan())
	session.close_report()
	for slot: int in slots:
		check_eq(session.set_slot(slot, slots[slot]), OK, "準備：第 %d 格排入 %s" % [slot, slots[slot]])
	return session


## 六格打工、兩堂歌唱、兩格排練。
func _usual() -> Dictionary[int, String]:
	var slots: Dictionary[int, String] = {1: "vocal", 4: "vocal", 7: "rehearse", 10: "rehearse"}
	for slot: int in SHIFTS:
		slots[slot] = "shift"
	return slots


func _bytes(session: GameSession, kind: String) -> PackedByteArray:
	var body: Dictionary = SaveCodec.encode(session, 1000, "0.0.1")
	if kind == KINDS[0]:
		body.erase("frame")
		return SaveEnvelope.pack(OLDER_SCHEMA, body)
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)


## 存檔內容，行程換成沒有型別限制的字典，才能放進格式錯誤的值。讀取的檔案本來就沒有型別。
func _loose(session: GameSession) -> Dictionary:
	var body: Dictionary = SaveCodec.encode(session, 1000, "0.0.1")
	var plan: Dictionary = {}
	plan.merge(body["plan"])
	body["plan"] = plan
	return body


func _load(bytes: PackedByteArray, content: Catalog) -> LoadResult:
	write_bytes(store.path(ONE), bytes)
	return SaveStore.new(directory).load_slot(ONE, content)


## 在另一套資料下讀取。
func _reloaded(session: GameSession, content: Catalog, kind: String = KINDS[1]) -> GameSession:
	var found: LoadResult = _load(_bytes(session, kind), content)
	check_eq(found.status, LOADED, "%s 可以讀取：%s" % [kind, "；".join(found.errors)])
	return found.session


## 有問題的格子，每一項為 [格子, 行程, 原因]。
func _problems(session: GameSession) -> Array:
	return session.plan_problems(session.current_plan()).map(func(problem: PlanProblem) -> Array: return [problem.slot, problem.action_id, problem.reason])


func _slots_of(session: GameSession) -> Dictionary[int, String]:
	return session.current_plan().slots


## 修正行程不可改變的東西。
func _untouched(session: GameSession) -> Array:
	return [session.state.week, session.state.phase, session.state.cash, session.state.debt_weeks, dump(session.state.ledger), dump(session.state.artist),
		session.rng.to_save(), session.state.frame, dump(session.state.candidates)]


func test_lowered_shift_limit_loads_and_marks_the_extra_slots() -> void:
	var original: GameSession = _planned(_usual())
	for kind: String in KINDS:
		for case: Array in [[5, [15]], [3, [9, 12, 15]], [1, [3, 6, 9, 12, 15]]]:
			var session: GameSession = _reloaded(original, _rules(case[0]), kind)
			if session == null:
				continue
			var label: String = "%s 上限 %d" % [kind, case[0]]
			check_eq(_slots_of(session), _usual(), "%s：行程原樣保留" % label)
			check_eq(_problems(session), (case[1] as Array).map(func(slot: int) -> Array: return [slot, "shift", LIMIT]), "%s：依先後超過上限的格子" % label)
			check_eq(session.check_plan(session.current_plan()), LIMIT, "%s：不能結算" % label)
			check(session.state.frame.equals(GameFrame.new(60000, 4, 1)), "%s：前提不變" % label)
			check(dump(session.state.ledger) == dump(original.state.ledger), "%s：帳本不變" % label)


func test_one_slot_at_a_time_under_a_lowered_limit() -> void:
	var original: GameSession = _planned(_usual())
	# 清掉較早的一格，原本超過的最後一格自動變成合法。
	var session: GameSession = _reloaded(original, _rules(5))
	check_eq(session.set_slot(3, Catalog.REST), OK, "把第二格打工改成休息")
	check_eq(_problems(session), [], "沒有問題的格子了")
	check_eq(session.check_plan(session.current_plan()), OK, "可以結算")
	# 已經超過上限的行程不能再多排。
	session = _reloaded(original, _rules(5))
	var before: Dictionary[int, String] = _slots_of(session)
	check_eq(session.set_slot(2, "shift"), LIMIT, "不可再多排一格打工")
	check_eq(_slots_of(session), before, "行程不變")
	check_eq(session.set_slot(15, "drama"), OK, "把超過的那一格改成合法的課程")
	check_eq(_problems(session), [], "問題消失")
	# 修改與問題無關的格子。
	session = _reloaded(original, _rules(5))
	check_eq(session.set_slot(1, "drama"), OK, "把一堂課換成另一堂")
	check_eq(session.set_slot(20, "posture"), OK, "在空格排入合法的課程")
	check_eq(_problems(session), [[15, "shift", LIMIT]], "問題仍然是最後一格打工")
	check_eq(session.set_slot(15, "shift"), OK, "排入原本就在那一格的行程不算修改")
	check_eq(_problems(session), [[15, "shift", LIMIT]], "也不會因此變成合法")
	# 由較晚移到較早需要兩步。
	check_eq(session.set_slot(2, "shift"), LIMIT, "還超過上限時不能先排入")
	check_eq(session.set_slot(15, Catalog.REST), OK, "先清掉超過的那一格")
	check_eq(session.set_slot(2, "shift"), LIMIT, "剛好到上限時也不能再排")
	check_eq(session.set_slot(12, Catalog.REST), OK, "再清掉一格")
	check_eq(session.set_slot(2, "shift"), OK, "格數低於上限後才能排入")
	check_eq(_problems(session), [], "沒有問題")


func test_several_extra_slots_are_recounted_after_each_change() -> void:
	var session: GameSession = _reloaded(_planned(_usual()), _rules(3))
	check_eq(_problems(session).map(func(item: Array) -> int: return item[0]), [9, 12, 15], "三格超過")
	check_eq(session.set_slot(0, Catalog.REST), OK, "清掉最早的一格")
	check_eq(_problems(session).map(func(item: Array) -> int: return item[0]), [12, 15], "原本第四格變成第三格，不再有問題")
	check_eq(session.set_slot(15, Catalog.REST), OK, "清掉最後一格")
	check_eq(_problems(session).map(func(item: Array) -> int: return item[0]), [12], "剩一格")
	check_eq(session.commit_week(session.current_plan()), LIMIT, "還有問題時不能結算")
	check_eq(session.set_slot(6, Catalog.REST), OK, "再清一格")
	check_eq(_problems(session), [], "沒有問題")
	check_eq(session.commit_week(session.current_plan()), OK, "可以結算")


func test_removed_action_is_kept_and_can_only_be_cleared() -> void:
	var original: GameSession = _planned(_usual())
	for kind: String in KINDS:
		var session: GameSession = _reloaded(original, _rules(6, [], ["rehearse"]), kind)
		if session == null:
			continue
		check_eq(_slots_of(session), _usual(), "%s：已經不存在的行程保留原本的文字" % kind)
		check_eq(_problems(session), [[7, "rehearse", UNKNOWN], [10, "rehearse", UNKNOWN]], "%s：兩格未知的行程" % kind)
		check_eq(session.set_slot(2, "rehearse"), UNKNOWN, "%s：不可再排入不存在的行程" % kind)
		check_eq(session.set_slot(2, "nope"), UNKNOWN, "%s：不可排入從來不存在的行程" % kind)
		check_eq(session.set_slot(7, "rehearse"), OK, "%s：原本就在那一格不算修改" % kind)
		check_eq(session.set_slot(7, Catalog.REST), OK, "%s：改成休息" % kind)
		check_eq(_problems(session), [[10, "rehearse", UNKNOWN]], "%s：剩一格" % kind)
		check_eq(session.set_slot(7, "rehearse"), UNKNOWN, "%s：清掉之後就放不回去" % kind)
		check_eq(session.set_slot(10, "drama"), OK, "%s：改成合法的課程" % kind)
		check_eq(_problems(session), [], "%s：沒有問題" % kind)


func test_closed_courses_can_be_fixed_one_by_one() -> void:
	var session: GameSession = _reloaded(_planned(_usual()), _rules(6, ["vocal", "drama"]))
	check_eq(_problems(session), [[1, "vocal", NOT_OPEN], [4, "vocal", NOT_OPEN]], "兩格已關閉的課程")
	var before: Dictionary[int, String] = _slots_of(session)
	check_eq(session.set_slot(4, "drama"), NOT_OPEN, "不可改成另一門已關閉的課程")
	check_eq(session.set_slot(2, "vocal"), NOT_OPEN, "不可新排入已關閉的課程")
	# 打工已經 6 格、上限 6：不可用一個問題換另一個。
	check_eq(session.set_slot(1, "shift"), LIMIT, "不可把已關閉的課程改成第 7 格打工")
	check_eq(_slots_of(session), before, "被拒絕時行程不變")
	check_eq(session.set_slot(1, Catalog.REST), OK, "其中一格改成休息，另一格還有問題也接受")
	check_eq(_problems(session), [[4, "vocal", NOT_OPEN]], "剩下一格")
	check_eq(session.set_slot(4, "posture"), OK, "改成開放的課程")
	check_eq(_problems(session), [], "沒有問題")


func test_event_only_action_cannot_stay_or_be_added() -> void:
	var slots: Dictionary[int, String] = {2: "joint", 5: "vocal"}
	for kind: String in KINDS:
		var session: GameSession = _reloaded(_planned(slots), catalog(), kind)
		if session == null:
			continue
		check_eq(_problems(session), [[2, "joint", EVENT_ONLY]], "%s：事件專用的行程" % kind)
		check_eq(session.set_slot(8, "joint"), EVENT_ONLY, "%s：不可再排入" % kind)
		check_eq(session.set_slot(2, Catalog.REST), OK, "%s：改成休息" % kind)
		check_eq(_problems(session), [], "%s：沒有問題" % kind)


func test_three_kinds_of_problems_do_not_cancel_each_other() -> void:
	var slots: Dictionary[int, String] = _usual()
	slots[2] = "joint"
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	var all: Array = [[1, "vocal", NOT_OPEN], [2, "joint", EVENT_ONLY], [4, "vocal", NOT_OPEN], [7, "rehearse", UNKNOWN], [10, "rehearse", UNKNOWN], [15, "shift", LIMIT]]
	for kind: String in KINDS:
		var session: GameSession = _reloaded(_planned(slots), content, kind)
		if session == null:
			continue
		check_eq(_problems(session), all, "%s：依格子先後列出每一個問題" % kind)
		check_eq(session.check_plan(session.current_plan()), NOT_OPEN, "%s：check_plan 回傳第一個問題" % kind)
		# 每一種不合法的新行程，在每一格都被拒絕，行程不變。
		var before: Dictionary[int, String] = _slots_of(session)
		for slot: int in WeekPlan.SLOT_COUNT:
			for id: String in ["vocal", "joint", "rehearse", "nope", "shift"]:
				if before.get(slot, Catalog.REST) != id:
					check(session.set_slot(slot, id) != OK, "%s：第 %d 格不可排入 %s" % [kind, slot, id])
		check_eq(_slots_of(session), before, "%s：全部被拒絕後行程不變" % kind)
		# 只修正其中一個。
		check_eq(session.set_slot(7, Catalog.REST), OK, "%s：修正其中一格" % kind)
		check_eq(_problems(session), all.filter(func(item: Array) -> bool: return item[0] != 7), "%s：其他問題原樣留著" % kind)
		check_eq(session.set_slot(20, "drama"), OK, "%s：仍然可以安排合法的格子" % kind)
		check_eq(session.commit_week(session.current_plan()), NOT_OPEN, "%s：還有問題時不能結算" % kind)
		check(not session.state.ledger.has(2), "%s：沒有結算" % kind)


func test_actions_without_a_limit_never_exceed_it() -> void:
	var session: GameSession = session_at(2)
	check_eq([session.catalog.actions["rehearse"].weekly_limit, session.catalog.actions["vocal"].weekly_limit], [0, 0], "排練與課程不限次數")
	for slot: int in WeekPlan.SLOT_COUNT:
		check_eq(session.set_slot(slot, "rehearse"), OK, "第 %d 格排練" % slot)
	check_eq(_problems(session), [], "排滿 21 格也沒有問題")
	check_eq(session.repair_plan(), 0, "沒有東西要修正")
	check_eq(_slots_of(session).size(), 21, "行程不變")
	# 打工的上限改為 0 也一樣。
	var unlimited: GameSession = _reloaded(_planned(_usual()), _rules(0))
	check_eq(_problems(unlimited), [], "上限 0 代表不限次數")
	check_eq(unlimited.set_slot(2, "shift"), OK, "可以再排")


## 同一項能力超過每週堂數的課可以排、可以結算，超過的在執行時改為免費休息。這不是不合法的行程。
func test_lessons_beyond_the_weekly_count_are_still_legal() -> void:
	var session: GameSession = session_at(2)
	var limit: int = session.catalog.courses.weekly_limit
	for slot: int in limit + 2:
		check_eq(session.set_slot(slot, "vocal"), OK, "第 %d 堂歌唱可以排入" % (slot + 1))
	check_eq(_problems(session), [], "沒有不合法的格子")
	check_eq(session.repair_plan(), 0, "一次修正不會動它們")
	check_eq(_slots_of(session).size(), limit + 2, "行程不變")
	check_eq(session.weekly_lessons(session.current_plan())["sing"], Vector2i(limit + 2, limit), "排了與實際會上的堂數")
	check_eq(session.commit_week(session.current_plan()), OK, "可以結算")
	var entries: Array = session.report(2).entries.slice(0, limit + 2)
	check_eq(entries.map(func(entry: LedgerEntry) -> bool: return entry.stat == "sing"), range(limit + 2).map(func(index: int) -> bool: return index < limit), "超過的改成休息")
	check_eq(entries.slice(limit).map(func(entry: LedgerEntry) -> Array: return [entry.action_id, entry.expense]), [[Catalog.REST, 0], [Catalog.REST, 0]], "而且不收費")


func test_repair_clears_only_the_problem_slots() -> void:
	var slots: Dictionary[int, String] = {1: "vocal", 4: "drama", 2: "joint", 7: "rehearse"}
	for slot: int in [0, 3, 6, 9, 12, 15, 18, 19]:
		slots[slot] = "shift"
	for kind: String in KINDS:
		var session: GameSession = _reloaded(_planned(slots), _rules(5, ["drama"], ["rehearse"]), kind)
		if session == null:
			continue
		var untouched: Array = _untouched(session)
		check_eq(_problems(session).map(func(item: Array) -> int: return item[0]), [2, 4, 7, 15, 18, 19], "%s：六格有問題" % kind)
		check_eq(session.repair_plan(), 6, "%s：回傳修正的格數" % kind)
		var expected: Dictionary[int, String] = {1: "vocal"}
		for slot: int in [0, 3, 6, 9, 12]:
			expected[slot] = "shift"
		check_eq(_slots_of(session), expected, "%s：只有問題格子變成休息，前五格打工與課程不變，休息仍然是空格" % kind)
		check_eq(_problems(session), [], "%s：沒有問題" % kind)
		check_eq(_untouched(session), untouched, "%s：不扣款、不成長、不推進、不用亂數、不改帳本與前提" % kind)
		check_eq(session.repair_plan(), 0, "%s：再執行一次沒有變化" % kind)
		check_eq(_slots_of(session), expected, "%s：行程不變" % kind)
		# 修正後可以正常預覽與結算。
		var preview: WeekReport = session.preview(session.current_plan())
		check(preview != null, "%s：可以預覽" % kind)
		check_eq(session.commit_week(session.current_plan()), OK, "%s：可以結算" % kind)
		check(preview != null and dump(preview) == dump(session.report(2)), "%s：預覽與週報相同" % kind)


func test_repair_does_nothing_outside_planning() -> void:
	var scouting: GameSession = Baseline.new_game(catalog(), 42)
	var report: GameSession = session_at(2)
	fill_week(report)
	report.commit_week(report.current_plan())
	var finished: GameSession = session_at(4)
	finish(finished)
	# 已經執行的行程超過新的上限：它是歷史，不是可以修正的草稿。
	var old_report: GameSession = _planned(_usual())
	old_report.commit_week(old_report.current_plan())
	var lowered: GameSession = _reloaded(old_report, _rules(5))
	check_eq(SaveCodec.encode(lowered, 0, "")["plan"], SaveCodec.encode(old_report, 0, "")["plan"], "準備：週報階段的行程有六格打工")
	for session: GameSession in [scouting, report, finished, lowered]:
		var before: Variant = dump(session.state)
		check_eq(session.repair_plan(), 0, "不在排程階段時回傳 0")
		check_eq(session.set_slot(0, Catalog.REST), GameSession.Outcome.WRONG_PHASE, "也不能修改行程")
		check(dump(session.state) == before, "狀態完全不變")


func test_a_plan_with_problems_cannot_be_settled_or_previewed() -> void:
	var session: GameSession = _reloaded(_planned(_usual()), _rules(5, [], ["rehearse"]))
	var untouched: Array = _untouched(session)
	var plan: WeekPlan = session.current_plan()
	check_eq(session.commit_week(plan), UNKNOWN, "結算回傳第一個問題")
	check_eq(_untouched(session), untouched, "沒有結算，現金與帳本不變")
	check(session.preview(plan) == null and session.outlook(plan) == null, "沒有預覽與預告")
	check(session.weekly_lessons(plan).is_empty(), "沒有堂數的試算")
	check(session.settled_outlook() == null, "這週還沒結算")
	check_eq(session.state.phase, GameState.Phase.PLANNING, "仍在排程")


## 修正行程的功能碰不到已經結算的週次。
func test_settled_weeks_are_never_changed() -> void:
	var session: GameSession = _reloaded(_planned(_usual()), _rules(5, ["vocal"], ["rehearse"]))
	var ledger: Variant = dump(session.state.ledger)
	var cash: int = session.state.cash
	session.set_slot(1, Catalog.REST)
	session.set_slot(0, "drama")
	session.set_slot(2, "nope")
	session.repair_plan()
	check(dump(session.state.ledger) == ledger and session.state.cash == cash, "第 1 週的帳本與現金不變")
	check_eq(session.report(1).entries.size(), 22, "第 1 週的週報仍然完整")
	check_eq(session.commit_week(session.current_plan()), OK, "結算第 2 週")
	check(dump(session.state.ledger[1]) == (ledger as Dictionary)[1], "第 1 週仍然不變")
	check_eq(session.set_slot(0, "shift"), GameSession.Outcome.WRONG_PHASE, "週報階段不能修改行程")
	check_eq(session.repair_plan(), 0, "也不能修正")


func test_history_is_still_checked_strictly() -> void:
	# 已經執行的行程不存在：整份拒絕。
	var report: GameSession = _planned(_usual())
	check_eq(report.commit_week(report.current_plan()), OK, "準備：結算")
	for kind: String in KINDS:
		check_eq(_load(_bytes(report, kind), _rules(6, [], ["rehearse"])).session, null, "%s：帳本用過的行程不存在時不可讀取" % kind)
		check(_load(_bytes(report, kind), _permissive()).session != null, "%s：對照，資料沒變時可以讀取" % kind)
	# 更早的週次也一樣。
	var later: GameSession = session_at(3)
	check_eq(_load(_bytes(later, KINDS[1]), _rules(6, [], ["rehearse"])).status, REJECTED, "先前的帳本用過不存在的行程")
	# 週報與結束階段的行程必須與帳本相同。
	var body: Dictionary = SaveCodec.encode(report, 1000, "0.0.1")
	body = _loose(report)
	body["plan"]["20"] = "vocal"
	check_eq(_load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body), _permissive()).status, REJECTED, "週報階段的行程與帳本不同")
	# 探索階段不可有行程。
	body = SaveCodec.encode(Baseline.new_game(catalog(), 42), 1000, "0.0.1")
	body["plan"] = {"0": "nope"}
	check_eq(_load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body), catalog()).status, REJECTED, "探索階段不可有行程")


func test_malformed_plans_are_still_rejected() -> void:
	var original: GameSession = _planned(_usual())
	var changes: Dictionary[String, Callable] = {
		"格子超出範圍": func(plan: Dictionary) -> void: plan["21"] = "shift",
		"格子是負數": func(plan: Dictionary) -> void: plan["-1"] = "shift",
		"格子不是數字": func(plan: Dictionary) -> void: plan["abc"] = "shift",
		"格子有多餘的零": func(plan: Dictionary) -> void: plan["01"] = "shift",
		"格子是小數": func(plan: Dictionary) -> void: plan["1.0"] = "shift",
		"行程是數字": func(plan: Dictionary) -> void: plan["2"] = 5,
		"行程是空的": func(plan: Dictionary) -> void: plan["2"] = "",
		"行程是 null": func(plan: Dictionary) -> void: plan["2"] = null,
		"行程是陣列": func(plan: Dictionary) -> void: plan["2"] = ["shift"],
		"行程過長": func(plan: Dictionary) -> void: plan["2"] = "x".repeat(65),
	}
	# 長度剛好在上限的 ID 可以讀取，成為未知的行程。
	var longest: Dictionary = _loose(original)
	longest["plan"]["2"] = "x".repeat(64)
	var kept: GameSession = _load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, longest), _permissive()).session
	check(kept != null and kept.current_plan().action_at(2) == "x".repeat(64), "64 個字元的 ID 原樣保留")
	for kind: String in KINDS:
		for name: String in changes:
			var body: Dictionary = _loose(original)
			changes[name].call(body["plan"])
			if kind == KINDS[0]:
				body.erase("frame")
			var schema: int = OLDER_SCHEMA if kind == KINDS[0] else SaveMigrations.CURRENT_SCHEMA
			check_eq(_load(SaveEnvelope.pack(schema, body), _permissive()).session, null, "%s %s：不可讀取" % [kind, name])
		for name: String in ["plan 不是物件", "沒有 plan"]:
			var body: Dictionary = SaveCodec.encode(original, 1000, "0.0.1")
			if name == "沒有 plan":
				body.erase("plan")
			else:
				body["plan"] = ["shift"]
			check_eq(_load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body), _permissive()).session, null, "%s：不可讀取" % name)
	# 金額、能力與前提的檢查沒有因為行程放行而放寬。
	for field: String in ["cash", "debt_weeks"]:
		var body: Dictionary = SaveCodec.encode(original, 1000, "0.0.1")
		body[field] = int(body[field]) + 1
		check_eq(_load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body), _rules(5)).status, REJECTED, "%s 被改過仍然拒絕" % field)
	var framed: Dictionary = SaveCodec.encode(original, 1000, "0.0.1")
	framed["frame"]["starting_cash"] = 70000
	check_eq(_load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, framed), _rules(5)).status, REJECTED, "前提被改過仍然拒絕")


func test_reading_does_not_change_the_plan_or_the_file() -> void:
	var original: GameSession = _planned(_usual())
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	for kind: String in KINDS:
		var bytes: PackedByteArray = _bytes(original, kind)
		var session: GameSession = _load(bytes, content).session
		check(session != null, "%s：可以讀取" % kind)
		if session == null:
			continue
		check(read_bytes(store.path(ONE)) == bytes, "%s：讀取不改寫檔案" % kind)
		check_eq(DirAccess.get_files_at(directory), PackedStringArray([SaveStore.FILE_NAMES[ONE]]), "%s：沒有多出檔案" % kind)
		# 不修改就存到另一個槽：行程原樣寫出。
		check_eq(store.save(TWO, session).status, SAVED, "%s：可以存到另一個槽" % kind)
		var written: Dictionary = SaveEnvelope.unpack(read_bytes(store.path(TWO)), SaveMigrations.CURRENT_SCHEMA).body
		check_eq(written["plan"], SaveCodec.encode(original, 0, "")["plan"], "%s：寫出的行程與原本逐格相同" % kind)
		check_same(SaveStore.new(directory).load_slot(TWO, content).session, session, "%s：再讀回來相同" % kind)
		store.delete(TWO)


## 每一個查詢在行程有已經不存在的行程時都不會出錯，而且選項與 set_slot 的結果一致，玩家不會卡住。
func test_queries_stay_usable_while_the_plan_has_problems() -> void:
	var slots: Dictionary[int, String] = _usual()
	slots[2] = "joint"
	var session: GameSession = _reloaded(_planned(slots), _rules(5, ["vocal"], ["rehearse"]))
	var plan: WeekPlan = session.current_plan()
	var state_before: Variant = dump(session.state)
	var rng_before: Dictionary = session.rng.to_save()
	var counts: Dictionary[String, int] = session.plan_counts(plan)
	check_eq(counts.values().reduce(func(total: int, count: int) -> int: return total + count, 0), 21, "活動分布加總是 21")
	check_eq([counts.get("rehearse"), counts.get("shift"), counts.get("joint")], [2, 6, 1], "不存在的行程照原本的 ID 列出")
	check_eq([session.catalog.name_of("rehearse"), session.catalog.ability_of("rehearse")], ["", ""], "查不到名稱與能力時為空字串")
	check(session.preview(plan) == null and session.outlook(plan) == null and session.weekly_lessons(plan).is_empty(), "不能結算的行程沒有試算")
	check_eq(session.explain_interruption(session.report(1), 0), "", "已結算的週報照常查詢")
	check(not SaveCodec.encode(session, 0, "").is_empty(), "可以寫出")
	for slot: int in WeekPlan.SLOT_COUNT:
		var activities: Array[ActivityOffer] = session.activities_at(plan, slot)
		var courses: Array[CourseOffer] = session.courses_at(plan, slot)
		check(not activities.is_empty() and not courses.is_empty(), "第 %d 格有活動與課程可以選，不會卡住" % slot)
		check(activities.any(func(offer: ActivityOffer) -> bool: return offer.id == Catalog.REST and offer.can_plan()), "第 %d 格一定可以改成休息" % slot)
		check(not courses.any(func(offer: CourseOffer) -> bool: return offer.course.id == "vocal"), "第 %d 格不列出已關閉的課程" % slot)
		# 選項說可以排，set_slot 就接受；說不行就拒絕。
		for offer: ActivityOffer in activities:
			var trial: GameSession = _reloaded(_planned(slots), _rules(5, ["vocal"], ["rehearse"]))
			var is_same: bool = plan.action_at(slot) == offer.id
			var accepted: bool = trial.set_slot(slot, offer.id) == OK
			check_eq(offer.can_plan(), accepted and not (is_same and _problems(trial).any(func(item: Array) -> bool: return item[0] == slot)), "第 %d 格的 %s：選項與 set_slot 一致" % [slot, offer.id])
			if accepted and not is_same:
				check(_problems(trial).all(func(item: Array) -> bool: return item in _problems(session)), "第 %d 格排入 %s 後沒有新的問題" % [slot, offer.id])
		if slot % 7 == 0:
			for offer: CourseOffer in courses:
				var trial: GameSession = _reloaded(_planned(slots), _rules(5, ["vocal"], ["rehearse"]))
				check_eq(trial.set_slot(slot, offer.course.id), OK, "第 %d 格列出的課程 %s 可以排入" % [slot, offer.course.id])
	check(dump(session.state) == state_before and session.rng.to_save() == rng_before, "查詢不改變狀態，不使用亂數")
	# 有問題的格子在試算時不執行，結果與一次修正之後相同。
	var repaired: GameSession = _reloaded(_planned(slots), _rules(5, ["vocal"], ["rehearse"]))
	repaired.repair_plan()
	check(dump(session.courses_at(plan, 20)) == dump(repaired.courses_at(repaired.current_plan(), 20)), "課程的試算等於修正之後的結果")
	# 行程本身不能使用時仍然是空的。
	var stale: WeekPlan = WeekPlan.new(session.state.week + 1)
	check(session.activities_at(stale, 0).is_empty() and session.courses_at(stale, 0).is_empty(), "別週的行程沒有選項")
	check(session.activities_at(plan, 21).is_empty() and session.courses_at(plan, -1).is_empty(), "沒有這一格")


## 隨機的行程與隨機的修改：被接受的修改之後，有問題的格子只會減少。能不能結算與有沒有問題永遠一致。
func test_accepted_changes_never_add_problems() -> void:
	var rng: SeededRng = SeededRng.new(20261230)
	var content: Catalog = _rules(4, ["vocal", "posture"], ["rehearse"])
	var ids: Array[String] = [Catalog.REST, "shift", "vocal", "drama", "posture", "rehearse", "joint", "nope", "speech_basics"]
	var accepted: int = 0
	var rejected: int = 0
	for round: int in 30:
		var slots: Dictionary[int, String] = {}
		for slot: int in WeekPlan.SLOT_COUNT:
			var id: String = ["shift", "shift", "vocal", "drama", "posture", "rehearse", "joint", Catalog.REST][rng.roll(0, 7)]
			if id != Catalog.REST:
				slots[slot] = id
		var session: GameSession = _reloaded(_planned(slots), content)
		if session == null:
			continue
		for step: int in 40:
			var before: Array = _problems(session)
			var plan_before: Dictionary[int, String] = _slots_of(session)
			var slot: int = rng.roll(0, WeekPlan.SLOT_COUNT - 1)
			var id: String = ids[rng.roll(0, ids.size() - 1)]
			var outcome: GameSession.Outcome = session.set_slot(slot, id)
			var after: Array = _problems(session)
			if outcome == OK:
				accepted += 1
				check(after.all(func(item: Array) -> bool: return item in before), "第 %d 回第 %d 步：第 %d 格排入 %s 後出現新的問題" % [round, step, slot, id])
				check_eq(session.current_plan().action_at(slot), id, "接受後這一格就是新的行程")
			else:
				rejected += 1
				check_eq(_slots_of(session), plan_before, "被拒絕時行程不變")
			check_eq(session.check_plan(session.current_plan()) == OK, after.is_empty(), "能不能結算與有沒有問題一致")
		var left: int = _problems(session).size()
		check_eq(session.repair_plan(), left, "一次修正的格數等於剩下的問題")
		check_eq(session.check_plan(session.current_plan()), OK, "修正後可以結算")
	check(accepted > 200 and rejected > 200, "兩種結果都有測到：接受 %d、拒絕 %d" % [accepted, rejected])


## 以下為行程有問題時的選項查詢：仍然回答，只在查詢用的副本上把有問題的格子當成休息。規格見 docs/P1.4B-QUERIES.md。

## 各種不合法的行程：[說明, 格子, 讀取時的資料, 有問題的格數]。
func _broken_plans() -> Array:
	var with_joint: Dictionary[int, String] = _usual()
	with_joint[2] = "joint"
	var one_removed: Dictionary[int, String] = {0: "shift", 1: "vocal", 7: "rehearse", 20: "drama"}
	return [
		["單一事件專用", with_joint, _rules(), 1],
		["單一不存在", one_removed, _rules(6, [], ["rehearse"]), 1],
		["多格不存在", _usual(), _rules(6, [], ["rehearse"]), 2],
		["超過每週上限", _usual(), _rules(3), 3],
		["多種同時存在", with_joint, _rules(5, ["vocal"], ["rehearse"]), 6],
	]


func _broken(item: Array) -> GameSession:
	return _reloaded(_planned(item[1]), item[2])


func _entry_at(report: WeekReport, slot: int) -> LedgerEntry:
	return report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.slot == slot)[0]


## 某一格的選項裡與結算有關的內容。used 是照原本的行程計算的，不在這裡。
func _trials(session: GameSession, plan: WeekPlan, slot: int) -> Array:
	var activities: Array = session.activities_at(plan, slot).map(func(offer: ActivityOffer) -> Array:
		return [offer.id, offer.outcome, offer.reason, offer.income, offer.cost, offer.fatigue_before, offer.fatigue_after])
	return [activities, dump(session.courses_at(plan, slot))]


## 查詢不改變傳入的行程、正式狀態與亂數，也不會讓問題消失；每一格都有選項，結果等於一次修正之後的試算。
func test_offers_treat_problem_slots_as_rest_only_in_a_copy() -> void:
	for item: Array in _broken_plans():
		var session: GameSession = _broken(item)
		var plan: WeekPlan = session.current_plan()
		var slots_before: Dictionary[int, String] = plan.slots.duplicate()
		var state_before: Variant = dump(session.state)
		var rng_before: Dictionary = session.rng.to_save()
		var problems_before: Array = _problems(session)
		check_eq(problems_before.size(), item[3], "%s：有問題的格數" % item[0])
		var repaired: GameSession = _broken(item)
		check_eq(repaired.repair_plan(), item[3], "%s：對照用的遊戲一次修正" % item[0])
		for slot: int in WeekPlan.SLOT_COUNT:
			var found: Array = _trials(session, plan, slot)
			check(not found[0].is_empty() and not found[1].is_empty(), "%s：第 %d 格有活動與課程" % [item[0], slot])
			check(found == _trials(repaired, repaired.current_plan(), slot), "%s：第 %d 格的試算等於修正之後" % [item[0], slot])
		check_eq(plan.slots, slots_before, "%s：傳入的行程不變" % item[0])
		check_eq(_slots_of(session), slots_before, "%s：正式行程不變" % item[0])
		check(dump(session.state) == state_before, "%s：正式狀態不變" % item[0])
		check_eq(session.rng.to_save(), rng_before, "%s：亂數不變" % item[0])
		check_eq(_problems(session), problems_before, "%s：問題仍然列出" % item[0])
		check_eq(session.plan_problems(plan).size(), item[3], "%s：傳入的行程仍然有問題" % item[0])


## 選項顯示的收入、費用、疲勞與成長，就是把這一格換成它之後正式試算的結果，目標格不會算兩次。
func test_offers_match_the_formal_preview_of_the_replaced_slot() -> void:
	for item: Array in _broken_plans():
		var session: GameSession = _broken(item)
		var plan: WeekPlan = session.current_plan()
		var repaired: GameSession = _broken(item)
		repaired.repair_plan()
		var checked: int = 0
		for slot: int in WeekPlan.SLOT_COUNT:
			for offer: ActivityOffer in session.activities_at(plan, slot):
				if not offer.can_plan():
					continue
				var replaced: WeekPlan = repaired.current_plan()
				replaced.slots.erase(slot)
				if offer.id != Catalog.REST:
					replaced.slots[slot] = offer.id
				var entry: LedgerEntry = _entry_at(session.preview(replaced), slot)
				check_eq([offer.reason, offer.income, offer.fatigue_before, offer.fatigue_after], [entry.reason, entry.income, entry.fatigue_before, entry.fatigue_after],
					"%s：第 %d 格的 %s 與正式試算相同" % [item[0], slot, offer.id])
				check_eq(entry.expense, offer.cost if entry.reason == LedgerEntry.Reason.PLANNED else 0, "%s：第 %d 格的 %s 費用只算一次" % [item[0], slot, offer.id])
				checked += 1
			for offer: CourseOffer in session.courses_at(plan, slot):
				var replaced: WeekPlan = repaired.current_plan()
				replaced.slots[slot] = offer.course.id
				var expected: WeekReport = session.preview(replaced)
				var entry: LedgerEntry = _entry_at(expected, slot)
				check_eq([offer.reason, offer.gain], [entry.reason, entry.ability_after - entry.ability_before], "%s：第 %d 格的課程 %s 與正式試算相同" % [item[0], slot, offer.course.id])
				var before: int = expected.entries.filter(func(other: LedgerEntry) -> bool:
					return other.slot != LedgerEntry.NO_SLOT and other.slot < slot and other.stat == offer.course.ability).size()
				check_eq(offer.taken, before, "%s：第 %d 格的 %s 只計算之前上過的堂數" % [item[0], slot, offer.course.id])
				checked += 1
		check(checked > 60, "%s：有實際比對（%d 項）" % [item[0], checked])


## 還有問題時不能正式試算與結算；逐格修正時每一步都重新判斷，順序不同結果相同，全部修正後試算與正式預覽一致。
func test_fixing_slot_by_slot_in_any_order_ends_the_same() -> void:
	for item: Array in _broken_plans():
		var finished: Array = []
		for order: String in ["由前往後", "由後往前", "隨機"]:
			var session: GameSession = _broken(item)
			var rng: SeededRng = SeededRng.new(item[3])
			var state_before: Array = _untouched(session)
			var steps: int = 0
			# 以原本的格數為上限：修正沒有進展時測試失敗，而不是一直執行下去。
			for step: int in item[3]:
				var left: Array = _problems(session)
				if left.is_empty():
					break
				var plan: WeekPlan = session.current_plan()
				check(session.preview(plan) == null and session.outlook(plan) == null, "%s %s：還有 %d 格時沒有正式試算" % [item[0], order, left.size()])
				check_eq(session.commit_week(plan), left[0][2], "%s %s：還有 %d 格時不能結算" % [item[0], order, left.size()])
				check_eq(_untouched(session), state_before, "%s %s：被拒絕的結算不改變狀態" % [item[0], order])
				var index: int = {"由前往後": 0, "由後往前": left.size() - 1, "隨機": rng.roll(0, left.size() - 1)}[order]
				var slot: int = left[index][0]
				check(session.activities_at(plan, slot).any(func(offer: ActivityOffer) -> bool: return offer.id == Catalog.REST and offer.can_plan()), "%s %s：第 %d 格可以選休息" % [item[0], order, slot])
				check_eq(session.set_slot(slot, Catalog.REST), OK, "%s %s：第 %d 格改成休息" % [item[0], order, slot])
				left.remove_at(index)
				check_eq(_problems(session), left, "%s %s：重新判斷後只少了剛修正的那一格" % [item[0], order])
				steps += 1
			check_eq([steps, _problems(session)], [item[3], []], "%s %s：一格一格修完" % [item[0], order])
			check_eq(_untouched(session), state_before, "%s %s：修正只改變行程" % [item[0], order])
			var plan: WeekPlan = session.current_plan()
			var expected: WeekReport = session.preview(plan)
			check(expected != null, "%s %s：修完後可以正式試算" % [item[0], order])
			for slot: int in WeekPlan.SLOT_COUNT:
				var entry: LedgerEntry = _entry_at(expected, slot)
				for offer: ActivityOffer in session.activities_at(plan, slot):
					if offer.id == plan.action_at(slot):
						check_eq([offer.outcome, offer.reason, offer.income, offer.fatigue_before, offer.fatigue_after], [OK, entry.reason, entry.income, entry.fatigue_before, entry.fatigue_after],
							"%s %s：第 %d 格目前的活動與正式預覽一致" % [item[0], order, slot])
				for offer: CourseOffer in session.courses_at(plan, slot):
					if offer.course.id == plan.action_at(slot):
						check_eq([offer.reason, offer.gain], [entry.reason, entry.ability_after - entry.ability_before], "%s %s：第 %d 格目前的課程與正式預覽一致" % [item[0], order, slot])
			finished.append([_slots_of(session), dump(expected)])
			check_eq(session.commit_week(plan), OK, "%s %s：修完後可以結算" % [item[0], order])
		var repaired: GameSession = _broken(item)
		repaired.repair_plan()
		check(finished.all(func(result: Array) -> bool: return result[0] == _slots_of(repaired) and result[1] == finished[0][1]), "%s：三種順序的行程與試算都相同，也等於一次修正" % item[0])


## 修正也可以是換成別的行程。換的先後不同，最後的行程與試算相同。
func test_replacing_problem_slots_in_either_order() -> void:
	var slots: Dictionary[int, String] = _usual()
	slots[2] = "joint"
	var item: Array = ["", slots, _rules(5, ["vocal"], ["rehearse"])]
	var fixes: Dictionary[int, String] = {1: "drama", 2: Catalog.REST, 4: "drama", 7: "posture", 10: Catalog.REST, 15: "drama"}
	var results: Array = []
	for is_reversed: bool in [false, true]:
		var session: GameSession = _broken(item)
		var order: Array = fixes.keys()
		if is_reversed:
			order.reverse()
		for slot: int in order:
			var before: Array = _problems(session)
			var plan: WeekPlan = session.current_plan()
			var id: String = fixes[slot]
			var is_offered: bool = session.activities_at(plan, slot).any(func(offer: ActivityOffer) -> bool: return offer.id == id and offer.can_plan()) \
				or session.courses_at(plan, slot).any(func(offer: CourseOffer) -> bool: return offer.course.id == id)
			check(is_offered, "第 %d 格還有其他問題時仍然列出 %s" % [slot, id])
			check_eq(session.set_slot(slot, id), OK, "第 %d 格換成 %s" % [slot, id])
			check_eq(_problems(session), before.filter(func(problem: Array) -> bool: return problem[0] != slot), "第 %d 格修正後其他問題照舊" % slot)
		check_eq(session.check_plan(session.current_plan()), OK, "全部換完後可以結算")
		results.append([_slots_of(session), dump(session.preview(session.current_plan()))])
	check(results[0] == results[1], "先後不同，結果相同")


## 畫面修改行程一律經過 SlotTrial。它與選項、set_slot 的判斷一致，還有其他問題時也能逐格修正，而且不改變任何狀態。
func test_slot_trial_agrees_with_offers_and_set_slot() -> void:
	for item: Array in _broken_plans():
		var session: GameSession = _broken(item)
		var plan: WeekPlan = session.current_plan()
		var state_before: Variant = dump(session.state)
		var rng_before: Dictionary = session.rng.to_save()
		var accepted: int = 0
		for slot: int in WeekPlan.SLOT_COUNT:
			for offer: ActivityOffer in session.activities_at(plan, slot):
				var trial: SlotTrial = SlotTrial.of(session, slot, offer.id)
				if trial.is_unchanged:
					continue
				var is_usable: bool = offer.can_plan() and offer.reason == LedgerEntry.Reason.PLANNED
				check_eq(trial.refusal.is_empty(), is_usable, "%s：第 %d 格的 %s，試排與選項一致（%s）" % [item[0], slot, offer.id, trial.refusal])
				check_eq(_broken(item).set_slot(slot, offer.id) == OK, offer.can_plan(), "%s：第 %d 格的 %s，set_slot 與選項一致" % [item[0], slot, offer.id])
				if is_usable:
					accepted += 1
					check_eq([trial.entry.income, trial.entry.fatigue_before, trial.entry.fatigue_after], [offer.income, offer.fatigue_before, offer.fatigue_after], "%s：第 %d 格的 %s，試排與選項的數字相同" % [item[0], slot, offer.id])
			for offer: CourseOffer in session.courses_at(plan, slot):
				var trial: SlotTrial = SlotTrial.of(session, slot, offer.course.id)
				if trial.is_unchanged:
					continue
				check_eq(trial.refusal.is_empty(), offer.can_join(), "%s：第 %d 格的課程 %s，試排與選項一致（%s）" % [item[0], slot, offer.course.id, trial.refusal])
				if offer.can_join():
					accepted += 1
					check_eq(trial.entry.ability_after - trial.entry.ability_before, offer.gain, "%s：第 %d 格的課程 %s，試排與選項的成長相同" % [item[0], slot, offer.course.id])
			for id: String in ["joint", "rehearse", "nope"]:
				if plan.action_at(slot) != id:
					check(not SlotTrial.of(session, slot, id).refusal.is_empty(), "%s：第 %d 格不能試排 %s" % [item[0], slot, id])
		check(accepted > 40, "%s：有可以排入的選項（%d 項）" % [item[0], accepted])
		check(dump(session.state) == state_before and session.rng.to_save() == rng_before, "%s：試排不改變狀態與亂數" % item[0])
		check_eq(_problems(session).size(), item[3], "%s：試排之後問題照舊" % item[0])


## 經過 SlotTrial 逐格修正：每一格都能改成休息，途中標示為估算，修完後與正式試算相同。
func test_slot_trial_fixes_one_slot_at_a_time() -> void:
	for item: Array in _broken_plans():
		var session: GameSession = _broken(item)
		for step: int in item[3]:
			var left: Array = _problems(session)
			var slot: int = left[left.size() - 1][0]
			var plan: WeekPlan = session.current_plan()
			check(session.outlook(plan) == null and session.commit_week(plan) != OK, "%s：還有 %d 格時正式試算與結算都不放行" % [item[0], left.size()])
			var same: SlotTrial = SlotTrial.of(session, slot, plan.action_at(slot))
			check(same.is_unchanged and same.refusal.is_empty() and same.outlook == null and same.entry == null, "%s：第 %d 格原本不能執行的活動沒有試算" % [item[0], slot])
			var repaired: GameSession = _reloaded(session, item[2])
			repaired.repair_plan()
			var estimated: WeekOutlook = session.estimate(plan)
			check(dump(estimated) == dump(repaired.outlook(repaired.current_plan())), "%s：估算等於把有問題的格子改成休息後的正式試算" % item[0])
			check_eq(_slots_of(session), plan.slots, "%s：估算不改變行程" % item[0])
			var trial: SlotTrial = SlotTrial.put(session, slot, Catalog.REST)
			check_eq(trial.refusal, "", "%s：第 %d 格可以改成休息，還有 %d 格有問題" % [item[0], slot, left.size()])
			check(dump(trial.current) == dump(estimated), "%s：修改前的處境也是估算" % item[0])
			check_eq(trial.is_estimate, left.size() > 1, "%s：還有其他問題時標示為估算" % item[0])
			check_eq(_problems(session), left.slice(0, -1), "%s：只少了剛修正的那一格" % item[0])
		var plan: WeekPlan = session.current_plan()
		check_eq(session.check_plan(plan), OK, "%s：修完後可以結算" % item[0])
		var trial: SlotTrial = SlotTrial.of(session, 20, "drama")
		var changed: WeekPlan = plan.copy()
		changed.slots[20] = "drama"
		check(dump(session.estimate(plan)) == dump(session.outlook(plan)) and session.estimate(WeekPlan.new(session.state.week + 1)) == null, "%s：沒有問題時估算就是正式試算，別週的行程沒有估算" % item[0])
		check(not trial.is_estimate and dump(trial.outlook) == dump(session.outlook(changed)) and dump(trial.current) == dump(session.outlook(plan)), "%s：修完後試排就是正式試算" % item[0])


## 以下為與簽約後保存的整合。

func _service(content: Catalog, files: SaveFiles = SaveFiles.new()) -> GameService:
	var service: GameService = GameService.new(content, SaveStore.new(directory, files), _content.story)
	service.autosaved.connect(func(result: SaveResult) -> void: _results.append(result))
	return service


func _restarted(content: Catalog) -> GameSession:
	return SaveStore.new(directory).load_slot(AUTO, content).session


func _originals() -> Array:
	return Array(DirAccess.get_files_at(directory)).filter(func(file: String) -> bool: return file.contains(".v10."))


func test_browsing_an_old_plan_saves_nothing() -> void:
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	for kind: String in KINDS:
		var bytes: PackedByteArray = _bytes(_planned(_usual()), kind)
		write_bytes(store.path(AUTO), bytes)
		var service: GameService = _service(content)
		check_eq(service.load_game(AUTO).status, LOADED, "%s：讀取" % kind)
		_results.clear()
		var session: GameSession = service.session
		var plan: WeekPlan = session.current_plan()
		session.plan_problems(plan)
		session.plan_counts(plan)
		session.activities_at(plan, 2)
		session.courses_at(plan, 2)
		session.preview(plan)
		session.commit_week(plan)
		session.set_slot(2, "nope")
		session.set_slot(7, "rehearse")
		service.autosave_risk(session)
		# 換頁與進入背景都是這個保存點。
		service.flush_progress()
		service.flush_progress()
		check_eq(_results.size(), 0, "%s：沒有觸發存檔" % kind)
		check(read_bytes(store.path(AUTO)) == bytes, "%s：原檔逐位元不變" % kind)
		check_eq(DirAccess.get_files_at(directory), PackedStringArray([SaveStore.FILE_NAMES[AUTO]]), "%s：沒有多出檔案" % kind)
		check_eq(_slots_of(session), _usual(), "%s：行程原樣保留" % kind)
		check(service.is_progress_saved(), "%s：畫面顯示已保存" % kind)
		# 重新啟動後問題仍然相同。
		check_eq(_problems(_restarted(content)), _problems(session), "%s：重新啟動後還是同樣的問題" % kind)
		service.close_game()
		store.delete(AUTO)


func test_partial_and_full_repairs_are_saved_as_drafts() -> void:
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	for kind: String in KINDS:
		var original: PackedByteArray = _bytes(_planned(_usual()), kind)
		write_bytes(store.path(AUTO), original)
		var service: GameService = _service(content)
		service.load_game(AUTO)
		_results.clear()
		# 只修正其中一個。
		check_eq(service.session.set_slot(7, Catalog.REST), OK, "%s：修正一格" % kind)
		check(service.has_unsaved_progress(), "%s：有尚未保存的修改" % kind)
		check(read_bytes(store.path(AUTO)) == original, "%s：到保存點之前原檔不變" % kind)
		service.flush_progress()
		check_eq(_results.map(func(result: SaveResult) -> SaveResult.Status: return result.status), [SAVED], "%s：保存點寫入" % kind)
		check_eq(SaveEnvelope.unpack(read_bytes(store.path(AUTO)), 1000).schema, SaveMigrations.CURRENT_SCHEMA, "%s：以第 11 版寫入" % kind)
		check_eq(_originals().map(func(file: String) -> bool: return read_bytes(directory.path_join(file)) == original), [true] if kind == KINDS[0] else [], "%s：第 10 版的原檔保留一份" % kind)
		var restarted: GameSession = _restarted(content)
		check_same(restarted, service.session, "%s：重新啟動後是修正到一半的行程" % kind)
		check_eq(_problems(restarted).map(func(item: Array) -> int: return item[0]), [1, 4, 10, 15], "%s：其餘的問題還在" % kind)
		# 全部修正。
		check_eq(service.session.repair_plan(), 4, "%s：一次修正其餘四格" % kind)
		check(service.has_unsaved_progress(), "%s：一次修正也算修改" % kind)
		service.flush_progress()
		check_eq(_results.size(), 2, "%s：再寫入一次" % kind)
		restarted = _restarted(content)
		check_same(restarted, service.session, "%s：重新啟動後是修正完的行程" % kind)
		check_eq(_problems(restarted), [], "%s：沒有問題" % kind)
		check_eq(service.session.commit_week(service.session.current_plan()), OK, "%s：可以結算" % kind)
		check_eq(_restarted(content).state.phase, GameState.Phase.REPORT, "%s：結算後自動存檔" % kind)
		service.close_game()
		for file: String in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(file))


func test_a_failed_save_keeps_the_repair_pending() -> void:
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	var original: PackedByteArray = _bytes(_planned(_usual()), KINDS[0])
	write_bytes(store.path(AUTO), original)
	var files: BreakableFiles = BreakableFiles.new()
	var service: GameService = _service(content, files)
	service.load_game(AUTO)
	_results.clear()
	service.session.repair_plan()
	files.is_broken = true
	service.flush_progress()
	check(_results.size() == 1 and _results[0].status != SAVED, "寫入失敗")
	check(read_bytes(store.path(AUTO)) == original, "原檔逐位元不變")
	check_eq(_problems(_restarted(content)).size(), 5, "磁碟上仍是修正前的行程")
	check(service.has_unsaved_progress() and not service.is_progress_saved(), "修正仍然待保存")
	check_eq(_problems(service.session), [], "記憶體裡的修正還在")
	files.is_broken = false
	service.flush_progress()
	check(_results.size() == 2 and _results[1].status == SAVED, "重試成功")
	check_same(_restarted(content), service.session, "寫入的是修正後的行程")
	check_eq(_originals().size(), 1, "第 10 版原檔保留一份")


func test_draft_warning_compares_the_old_plan_as_written() -> void:
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	var stored: GameSession = _planned(_usual())
	write_bytes(store.path(AUTO), _bytes(stored, KINDS[1]))
	var service: GameService = _service(content)
	var same: GameSession = _reloaded(stored, content)
	check_eq(service.autosave_risk(same).kind, GameService.AutosaveRisk.Kind.NONE, "同一份有問題的草稿")
	var repaired: GameSession = _reloaded(stored, content)
	repaired.repair_plan()
	var risk: GameService.AutosaveRisk = service.autosave_risk(repaired)
	check_eq([risk.kind, risk.is_only_draft], [GameService.AutosaveRisk.Kind.REPLACES, true], "修正過的是另一份草稿，會取代原本的安排")
	check_eq(_slots_of(risk.stored), _usual(), "提醒中的是原本的安排")


func test_backup_of_a_protected_slot_with_an_old_plan() -> void:
	var content: Catalog = _rules(5, ["vocal"], ["rehearse"])
	var retired: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/retired/schema_4.json")
	var backup: PackedByteArray = _bytes(_planned(_usual()), KINDS[0])
	write_bytes(store.path(ONE), retired)
	write_bytes(store.path(ONE, SaveStore.BACKUP), backup)
	var service: GameService = _service(content)
	var shown: LoadResult = service.inspect_backup(ONE)
	check(shown.session != null, "備份可以讀取")
	check_eq(service.load_confirmed_backup(ONE, shown.session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取備份")
	check_eq(_problems(service.session).size(), 5, "行程的問題照常列出")
	service.flush_progress()
	check_eq(_results.size(), 0, "沒有修改時不寫入")
	check(read_bytes(store.path(ONE)) == retired and read_bytes(store.path(ONE, SaveStore.BACKUP)) == backup, "受保護的槽不變")
	check_eq(service.session.set_slot(7, Catalog.REST), OK, "修正一格")
	service.flush_progress()
	check_eq(_results.map(func(result: SaveResult) -> SaveResult.Status: return result.status), [SAVED], "寫入自動槽")
	check_same(_restarted(content), service.session, "自動槽是修正到一半的行程")
	check(read_bytes(store.path(ONE)) == retired and read_bytes(store.path(ONE, SaveStore.BACKUP)) == backup, "受保護的槽仍然不變")
