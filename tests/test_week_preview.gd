extends SaveTestCase
## 預覽與正式執行的一致性：執行的一定是玩家最後確認的那一份，條件改變時不執行，也不會執行兩次。

const FIELDS: Array[String] = ["week", "slot", "reason", "planned_id", "action_id", "income", "artist_income", "expense", "cash_after", "stat", "ability_before", "ability_after",
	"formula", "gain", "stage", "effect", "condition", "crossed", "rest", "fatigue_before", "fatigue_after"]
const TOTALS: Array[String] = ["week", "cash_start", "cash_end", "income", "action_cost", "rent", "ability_gains", "fatigue_start", "fatigue_peak", "fatigue_end"]
const OK_: GameSession.Outcome = GameSession.Outcome.OK
const STALE: GameSession.Outcome = GameSession.Outcome.STALE_PREVIEW


func _signed(artist_id: String = "mu", share: int = 60, cash: int = 60000, final_week: int = 4, grace: int = 1) -> GameSession:
	var rules: Catalog = ContentLoader.load_catalog().catalog
	rules.starting_cash = cash
	rules.final_week = final_week
	rules.debt_grace_weeks = grace
	var session: GameSession = GameSession.new_game(rules, 42)
	Scout.sign(session, artist_id, share)
	return session


func _fill(session: GameSession, week: Dictionary) -> void:
	for id: String in week:
		for slot: int in week[id]:
			check_eq(session.set_slot(slot, id), OK_, "%s %d" % [id, slot])


## 兩份結果逐欄相同。
func _same(first: WeekOutlook, second: WeekOutlook, label: String) -> void:
	for total: String in TOTALS:
		check_eq(second.report.get(total), first.report.get(total), "%s：%s" % [label, total])
	for list: String in ["slowed", "interrupted"]:
		check_eq(second.report.get(list).map(func(entry: LedgerEntry) -> int: return entry.slot), first.report.get(list).map(func(entry: LedgerEntry) -> int: return entry.slot), "%s：%s" % [label, list])
	check_eq(second.report.entries.size(), first.report.entries.size(), "%s：筆數" % label)
	for index: int in first.report.entries.size():
		for field: String in FIELDS:
			check_eq(second.report.entries[index].get(field), first.report.entries[index].get(field), "%s：第 %d 筆 %s" % [label, index, field])
	check_eq([second.standing(), second.debt_weeks, second.is_final, second.is_bankrupt], [first.standing(), first.debt_weeks, first.is_final, first.is_bankrupt], "%s：處境" % label)


## 正常、每一種停課、負債、最後機會、破產與最後一週，兩位藝人與不同分成，逐欄比對。
func test_the_result_is_exactly_what_was_previewed() -> void:
	var reasons: Dictionary = {}
	var standings: Dictionary = {}
	for sample: Array in [
		["mu", 50, 60000, 4, 1, {"vocal": [0, 3], "shift": [6, 9]}], ["yuan", 85, 60000, 4, 1, {"drama": [0, 3], "shift": [6, 9]}],
		["mu", 60, 60000, 4, 1, {"vocal": [0, 3, 6, 9]}], ["mu", 70, 900, 4, 1, {"vocal": [1, 4], "idea_sparks": [7]}],
		["yuan", 60, 60000, 4, 1, {"drama": [1, 4, 7], "posture": [2, 5, 8], "speech_basics": [10, 13, 16], "shift": [0, 3, 6, 9, 12, 15]}],
		["mu", 60, 9000, 4, 3, {"vocal": [0, 3]}], ["mu", 60, 9000, 4, 1, {"vocal": [0]}], ["mu", 60, 5000, 4, 0, {}],
		["yuan", 60, 60000, 1, 1, {"drama": [0]}], ["yuan", 60, 5000, 1, 1, {}], ["mu", 60, 60000, 4, 1, {}],
	]:
		var session: GameSession = _signed(sample[0], sample[1], sample[2], sample[3], sample[4])
		_fill(session, sample[5])
		var preview: WeekPreview = session.preview_week()
		if preview == null:
			check(false, "%s 沒有預覽" % [sample])
			continue
		check_eq(session.commit_preview(preview), OK_, "%s 執行" % [sample])
		_same(preview.outlook, session.settled_outlook(), "%s" % [sample])
		standings[preview.outlook.standing()] = true
		for entry: LedgerEntry in preview.outlook.report.interrupted:
			reasons[entry.reason] = true
	check_eq(standings.size(), WeekOutlook.Standing.size(), "六種處境都比對過")
	for reason: LedgerEntry.Reason in [LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.WEEKLY_LIMIT]:
		check(reasons.has(reason), "停課原因 %s 比對過" % LedgerEntry.Reason.find_key(reason))


## 還沒解鎖與沒有成長空間要改寫狀態才排得出來，屬於測試資料。
func test_locked_and_capped_lessons_match_too() -> void:
	for sample: Array in [["pop_singing", 10, LedgerEntry.Reason.LOCKED], ["vocal", 0, LedgerEntry.Reason.CAPPED]]:
		var session: GameSession = _signed()
		session.state.plan.slots[0] = sample[0]
		if sample[2] == LedgerEntry.Reason.LOCKED:
			session.state.artist.abilities["sing"] = sample[1]
		else:
			session.state.candidates["mu"].potential.caps["sing"] = session.state.artist.abilities["sing"]
		var preview: WeekPreview = session.preview_week()
		check(preview != null and preview.outlook.report.interrupted.any(func(entry: LedgerEntry) -> bool: return entry.reason == sample[2]), "%s 停課" % sample[0])
		check_eq(session.commit_preview(preview), OK_, "執行")
		if preview:
			_same(preview.outlook, session.settled_outlook(), sample[0])


## 預覽只是查詢：狀態、主亂數都不變，也不發出會觸發存檔的訊號。
func test_previewing_changes_nothing() -> void:
	var session: GameSession = _signed()
	_fill(session, {"vocal": [0, 3], "shift": [6]})
	var emitted: Array[int] = [0]
	session.progressed.connect(func() -> void: emitted[0] += 1)
	var before: String = JSON.stringify(SaveCodec.encode(session, 1000, "0"))
	for count: int in 3:
		check(session.preview_week() != null, "有預覽")
	check_eq([JSON.stringify(SaveCodec.encode(session, 1000, "0")), emitted[0]], [before, 0], "沒有改變")
	check(session.discoveries(1).is_empty(), "結算前沒有發現任何天賦")


## 確認之後行程、階段或任何結算的前提改變，都不執行，也不改變任何東西。改完仍然合法也一樣。
func test_a_changed_week_is_never_run() -> void:
	for change: Array in [
		["換了活動", func(session: GameSession) -> void: session.set_slot(0, "drama")],
		["多排一格", func(session: GameSession) -> void: session.set_slot(20, "shift")],
		["對調兩格", func(session: GameSession) -> void: _swap(session)],
		["改成休息", func(session: GameSession) -> void: session.set_slot(3, Catalog.REST)],
		["資金", func(session: GameSession) -> void: session.state.cash += 1],
		["疲勞", func(session: GameSession) -> void: session.state.artist.fatigue += 1],
		["負債週數", func(session: GameSession) -> void: session.state.debt_weeks += 1],
		["有上課的能力", func(session: GameSession) -> void: session.state.artist.abilities["sing"] += 1],
		["沒有上課的能力", func(session: GameSession) -> void: session.state.artist.abilities["dance"] += 1],
		["前提", func(session: GameSession) -> void: session.state.frame = GameFrame.new(60000, 9, 1)],
		["寬限", func(session: GameSession) -> void: session.state.frame = GameFrame.new(60000, 4, 2)],
	]:
		var session: GameSession = _signed()
		_fill(session, {"vocal": [0, 3], "shift": [6]})
		var preview: WeekPreview = session.preview_week()
		(change[1] as Callable).call(session)
		var before: String = JSON.stringify(SaveCodec.encode(session, 1000, "0"))
		check_eq(session.commit_preview(preview), STALE, "%s：要重新確認" % change[0])
		check_eq(JSON.stringify(SaveCodec.encode(session, 1000, "0")), before, "%s：沒有執行" % change[0])
		var latest: WeekPreview = session.preview_week()
		check_eq(session.commit_preview(latest), OK_, "%s：重新確認之後可以執行" % change[0])


func _swap(session: GameSession) -> void:
	session.set_slot(0, "shift")
	session.set_slot(6, "vocal")


## 預覽物件公開的任何內容被改過，就不是玩家看過的那一份：不執行，正式狀態也不變。重新預覽之後可以執行。
func test_an_edited_preview_is_never_run() -> void:
	var edits: Dictionary[String, Callable] = {
		"plan.slots": func(preview: WeekPreview) -> void: preview.plan.slots[1] = "shift",
		"plan.week": func(preview: WeekPreview) -> void: preview.plan.week += 1,
		"plan 換成別的": func(preview: WeekPreview) -> void: preview.plan = WeekPlan.new(1),
		"report.cash_end": func(preview: WeekPreview) -> void: preview.outlook.report.cash_end += 90000,
		"report.income": func(preview: WeekPreview) -> void: preview.outlook.report.income += 1,
		"report.ability_gains": func(preview: WeekPreview) -> void: preview.outlook.report.ability_gains["sing"] = 999,
		"report.fatigue_end": func(preview: WeekPreview) -> void: preview.outlook.report.fatigue_end += 1,
		"report.interrupted": func(preview: WeekPreview) -> void: preview.outlook.report.interrupted.append(LedgerEntry.new()),
		"report.entries 少一筆": func(preview: WeekPreview) -> void: preview.outlook.report.entries.pop_back(),
		"outlook.is_bankrupt": func(preview: WeekPreview) -> void: preview.outlook.is_bankrupt = true,
		"outlook.is_final": func(preview: WeekPreview) -> void: preview.outlook.is_final = true,
		"outlook.debt_weeks": func(preview: WeekPreview) -> void: preview.outlook.debt_weeks += 1,
		"outlook.is_next_debt_fatal": func(preview: WeekPreview) -> void: preview.outlook.is_next_debt_fatal = not preview.outlook.is_next_debt_fatal,
		"outlook 換成別的": func(preview: WeekPreview) -> void: preview.outlook = WeekOutlook.new(),
		"一筆紀錄的資金": func(preview: WeekPreview) -> void: preview.outlook.report.entries[0].cash_after += 1,
		"一筆紀錄的原因": func(preview: WeekPreview) -> void: preview.outlook.report.entries[5].reason = LedgerEntry.Reason.EXHAUSTED,
	}
	for label: String in edits:
		var session: GameSession = _signed()
		_fill(session, {"vocal": [0]})
		var preview: WeekPreview = session.preview_week()
		edits[label].call(preview)
		var before: String = JSON.stringify(SaveCodec.encode(session, 1000, "0"))
		check_eq(session.commit_preview(preview), STALE, "%s：不執行" % label)
		check_eq(JSON.stringify(SaveCodec.encode(session, 1000, "0")), before, "%s：正式狀態不變" % label)
		check_eq(session.commit_preview(session.preview_week()), OK_, "%s：重新預覽之後可以執行" % label)


func test_a_week_runs_only_once() -> void:
	var session: GameSession = _signed()
	_fill(session, {"vocal": [0]})
	var preview: WeekPreview = session.preview_week()
	check_eq(session.commit_preview(preview), OK_, "第一次")
	var cash: int = session.state.cash
	check_eq([session.commit_preview(preview), session.state.cash, session.state.ledger.size()], [GameSession.Outcome.WRONG_PHASE, cash, 1], "第二次不執行")
	check(session.preview_week() == null, "結算之後沒有預覽")
	session.close_report()
	check_eq([session.commit_preview(preview), session.state.cash, session.state.ledger.size()], [STALE, cash, 1], "下一週不能用上一週的預覽")


func test_an_illegal_week_has_no_preview() -> void:
	var session: GameSession = _signed()
	_fill(session, {"vocal": [0]})
	var preview: WeekPreview = session.preview_week()
	session.state.plan.slots[4] = "removed_course"
	check(session.preview_week() == null, "沒有預覽")
	check_eq([session.commit_preview(preview), session.commit_preview(null), session.state.phase], [GameSession.Outcome.UNKNOWN_ACTION, GameSession.Outcome.UNKNOWN_ACTION, GameState.Phase.PLANNING], "不執行")
	session.set_slot(4, Catalog.REST)
	check_eq(session.commit_preview(null), STALE, "沒有看過預覽就不執行")
	check_eq(session.commit_preview(session.preview_week()), OK_, "修正之後可以執行")


## 看完預覽之後關閉遊戲，讀回來再執行，結果與先前看到的逐欄相同。先前的預覽也仍然是同一份。
func test_a_restart_gives_the_same_result() -> void:
	for sample: Array in [["mu", 60, 60000, 4, 1], ["yuan", 85, 9000, 6, 2]]:
		var session: GameSession = _signed(sample[0], sample[1], sample[2], sample[3], sample[4])
		_fill(session, {"vocal": [0, 3], "drama": [6], "shift": [9, 12]})
		var seen: WeekPreview = session.preview_week()
		var loaded: GameSession = SaveCodec.decode(SaveCodec.encode(session, 1000, "0"), session.catalog).session
		check(loaded != null and seen != null, "讀檔")
		if loaded == null or seen == null:
			continue
		check_eq(loaded.commit_preview(loaded.preview_week()), OK_, "執行")
		_same(seen.outlook, loaded.settled_outlook(), "%s" % [sample])


## 有沒有真正上過課：打工、休息與排了卻停掉的課都不算，之前任何一週上過都算。
func test_only_lessons_that_really_happened_count_as_training() -> void:
	for sample: Array in [[{}, 0, false], [{"shift": [0]}, 0, false], [{"vocal": [0]}, 100, false], [{"vocal": [0]}, 0, true]]:
		var session: GameSession = _signed()
		_fill(session, sample[0])
		session.state.artist.fatigue = sample[1]
		check(not session.has_trained(), "結算之前還沒有")
		session.commit_preview(session.preview_week())
		check_eq(session.has_trained(), sample[2], "%s" % [sample])
		session.close_report()
		session.commit_preview(session.preview_week())
		check_eq(session.has_trained(), sample[2], "%s：休息一週之後不變" % [sample])
