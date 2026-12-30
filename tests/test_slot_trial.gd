extends SaveTestCase
## 把活動排進一格的判斷：排得進去的一定會照常進行，排不進去時行程完全不變，並且只使用正式的查詢。


func _all_ids(session: GameSession) -> Array:
	return session.catalog.actions.keys() + ["no_such_course", ""]


## 任意行程、任意格子、任意活動：接受的一定照常執行，拒絕的一定有原因，而且行程不變。
func test_accepted_means_it_really_happens() -> void:
	var accepted: int = 0
	var refused: int = 0
	for sample: int in 40:
		var session: GameSession = new_session(catalog([60000, 5000][sample % 2]), ["mu", "yuan"][sample % 2])
		var rng: SeededRng = SeededRng.new(sample)
		var ids: Array = _all_ids(session)
		session.state.artist.fatigue = rng.roll(0, 90)
		for step: int in 30:
			var slot: int = rng.roll(0, 20)
			var id: String = ids[rng.roll(0, ids.size() - 1)]
			var before: Dictionary = session.current_plan().slots
			var trial: SlotTrial = SlotTrial.of(session, slot, id)
			check(session.current_plan().slots == before, "試算不改變行程")
			var done: SlotTrial = SlotTrial.put(session, slot, id)
			check_eq(done.refusal, trial.refusal, "試算與排入的判斷相同")
			if done.refusal.is_empty():
				accepted += 1
				check_eq(session.current_plan().action_at(slot), id, "已排入")
				if before.get(slot, Catalog.REST) != id:
					check_eq(session.preview(session.current_plan()).entries[slot].action_id, id, "%s 照常執行" % id)
			else:
				refused += 1
				check(session.current_plan().slots == before, "%s：拒絕時行程不變" % id)
	check(accepted > 200 and refused > 200, "兩種都有測到：%d、%d" % [accepted, refused])


func test_every_refusal_says_why() -> void:
	var session: GameSession = new_session()
	for slot: int in [0, 3, 6]:
		check_eq(SlotTrial.put(session, slot, "vocal").refusal, "", "前三堂")
	check_eq(SlotTrial.put(session, 9, "vocal").refusal, "歌藝這週已經上滿 3 堂", "第 4 堂")
	check(SlotTrial.of(session, 0, "pop_singing").refusal.begins_with("歌藝需要 400，目前"), "門檻不足")
	for slot: int in [1, 4, 7, 10, 13, 16]:
		check_eq(SlotTrial.put(session, slot, "shift").refusal, "", "六格打工")
	check_eq(SlotTrial.put(session, 19, "shift").refusal, "打工一週最多 6 格", "第 7 格")
	for id: String in ["rehearse", "joint", "no_such_course"]:
		check(SlotTrial.put(session, 20, id).refusal.contains("不能安排"), "%s 不開放新增" % id)
	session.state.artist.fatigue = 85
	check_eq(SlotTrial.of(session, 0, "drama").refusal, "太累了，需要先休息", "太累")
	session.state.artist.fatigue = 0
	session.state.cash = 100
	check(SlotTrial.of(session, 0, "drama").refusal.begins_with("公司資金不足"), "沒錢")
	session.commit_week(session.current_plan())
	check(not SlotTrial.put(session, 0, Catalog.REST).refusal.is_empty(), "已經結算的一週不能修改")


## 再排一次同樣的活動不算錯誤，也不改變任何內容，即使它已經超額。
func test_repeating_the_same_choice_is_harmless() -> void:
	var session: GameSession = new_session()
	for slot: int in [3, 6, 9]:
		SlotTrial.put(session, slot, "vocal")
	SlotTrial.put(session, 0, "vocal")
	check_eq(session.current_plan().slots.size(), 4, "在前面加一堂，後面的超額而保留")
	var before: Dictionary = session.current_plan().slots
	for count: int in 3:
		check_eq(SlotTrial.put(session, 9, "vocal").refusal, "", "原本就是這項活動")
		check(session.current_plan().slots == before, "不變")
	check_eq(SlotTrial.put(session, 9, Catalog.REST).refusal, "", "可以改回休息")
	check(not session.current_plan().slots.has(9), "已清空")


## 已經排好但會停掉的格子，另外提供停掉的原因，不影響能不能保留。
func test_a_stopped_choice_reports_the_reason() -> void:
	var session: GameSession = new_session()
	for slot: int in [3, 6, 9]:
		SlotTrial.put(session, slot, "vocal")
	SlotTrial.put(session, 0, "vocal")
	var stopped: SlotTrial = SlotTrial.of(session, 9, "vocal")
	check_eq([stopped.refusal, stopped.interruption, stopped.is_unchanged], ["", "歌藝這週已經上滿 3 堂", true], "停掉的格子")
	var running: SlotTrial = SlotTrial.of(session, 0, "vocal")
	check_eq([running.refusal, running.interruption, running.is_unchanged], ["", "", true], "照常進行的格子")
	check_eq(SlotTrial.of(session, 1, "drama").outlook.report.cash_end, session.preview(session.current_plan()).cash_end - 1500, "排入之後的處境")


## 存檔中已有的排練照常保留，只是不能新增。
func test_planned_rehearsals_stay() -> void:
	var session: GameSession = new_session()
	session.set_slot(0, "rehearse")
	check_eq(SlotTrial.put(session, 0, "rehearse").refusal, "", "原本就有的不受影響")
	check_eq(SlotTrial.put(session, 1, "vocal").refusal, "", "可以修改其他格")
	check_eq(session.current_plan().action_at(0), "rehearse", "排練還在")


## 在前面多排一堂會讓後面原本可以上的停掉。只列出新受影響的，由玩家決定要不要排。
func test_later_slots_that_would_stop_are_listed() -> void:
	var session: GameSession = new_session()
	for slot: int in [3, 6, 9]:
		SlotTrial.put(session, slot, "vocal")
	var trial: SlotTrial = SlotTrial.of(session, 0, "vocal")
	check_eq([trial.refusal, trial.disrupted.map(func(entry: LedgerEntry) -> int: return entry.slot)], ["", [9]], "第 4 堂在週四早")
	check_eq(SlotTrial.of(session, 12, "vocal").disrupted.size(), 0, "被拒絕的這一格不算其他格子")
	SlotTrial.put(session, 0, "vocal")
	check_eq(session.current_plan().action_at(9), "vocal", "後面的安排不會被偷偷刪除")
	check_eq(SlotTrial.of(session, 1, "drama").disrupted.size(), 0, "本來就停掉的不重複列出")
	SlotTrial.put(session, 3, "shift")
	check(session.preview(session.current_plan()).interrupted.is_empty(), "前面騰出名額後自動恢復")


func test_trials_leave_no_trace() -> void:
	var session: GameSession = new_session()
	fill_week(session)
	var saved: String = JSON.stringify(SaveCodec.encode(session, 0, ""))
	var signals: Array[int] = [0]
	session.progressed.connect(func() -> void: signals[0] += 1)
	session.explored.connect(func() -> void: signals[0] += 1)
	for id: String in _all_ids(session):
		var trial: SlotTrial = SlotTrial.of(session, 8, id)
		if trial.entry:
			trial.entry.fatigue_after = 999
	check_eq(JSON.stringify(SaveCodec.encode(session, 0, "")), saved, "狀態與亂數不變")
	SlotTrial.put(session, 8, "drama")
	check_eq(signals[0], 0, "排入一格也不觸發存檔")
