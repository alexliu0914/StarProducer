extends ScheduleCase
## 本週行程與第 11 版存檔的整合：升級、草稿恢復、這一局自己的前提，以及受保護的自動槽。
## 全部由存讀檔畫面讀取，再以真實按鈕安排行程。

const SAMPLES: String = "res://tests/fixtures/saves/"


func _write(slot: SaveStore.Slot, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(_gallery.store.path(slot), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _sample(name: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(SAMPLES + name)


## 在標題讀取欄位「壹」裡的內容。
func _load(bytes: PackedByteArray, files: SaveFiles = null) -> AppShell:
	var shell: AppShell = await _signed("mu", files)
	_gallery.store.delete(AUTO)
	_write(ONE, bytes)
	shell.open(Routes.SAVES, {}, true)
	(shell.screen.get_node("%%Tickets/Ticket%d" % ONE) as Button).pressed.emit()
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeConfirmButton")
	return shell


## 指定前提的一局，剛簽約，停在指定的週次。
func _framed(cash: int, final_week: int, grace: int, week: int = 1) -> GameSession:
	var rules: Catalog = ContentLoader.load_catalog().catalog
	rules.starting_cash = cash
	rules.final_week = final_week
	rules.debt_grace_weeks = grace
	var session: GameSession = GameSession.new_game(rules, 42)
	Scout.sign(session, "mu", 60)
	while session.state.week < week:
		session.commit_week(session.current_plan())
		session.close_report()
	return session


func _packed(session: GameSession) -> PackedByteArray:
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, SaveCodec.encode(session, 1000, "0.0.1"))


## 升級時保留的原檔不屬於任何欄位，畫廊不會清除，留著會影響下一項測試。
func tear_down() -> void:
	for file: String in _files(".v10.") if DirAccess.dir_exists_absolute(ScreenGallery.DIRECTORY) else []:
		DirAccess.remove_absolute(ScreenGallery.DIRECTORY.path_join(file))
	super()


func _files(pattern: String) -> Array:
	return Array(DirAccess.get_files_at(ScreenGallery.DIRECTORY)).filter(func(file: String) -> bool: return file.contains(pattern))


# ---- 升級與恢復

## 第 10 版的存檔可以直接進入行程。只瀏覽時不寫入，安排之後以第 11 版保存，草稿與這一局的前提都還在。
func test_schema_10_progress_enters_the_schedule() -> void:
	for name: String in ["schema_10_planning_mu.json", "schema_10_planning_yuan.json"]:
		var shell: AppShell = await _load(_sample(name))
		var session: GameSession = _session(shell)
		check(session != null and session.state.phase == GameState.Phase.PLANNING, "%s：讀取" % name)
		if shell.current_route() == Routes.OFFICE:
			_tap(shell, "ScheduleButton")
		check_eq(shell.current_route(), Routes.SCHEDULE, "%s：進入行程" % name)
		var before: Dictionary = _plan(shell)
		for slot: int in WeekPlan.SLOT_COUNT:
			var expected: String = session.catalog.name_of(before.get(slot, Catalog.REST))
			check(_texts(_node(shell, _slot(slot))).replace("\n", "").contains(expected), "%s 第 %d 格：%s" % [name, slot, expected])
		await _back(shell)
		check(_stored() == null, "%s：只瀏覽不寫入" % name)
		_tap(shell, "ScheduleButton")
		# 把已經排好的一格改成休息，任何疲勞與資金都做得到。
		check(not before.is_empty(), "%s：樣本有草稿" % name)
		_choose(shell, before.keys()[0], "rest")
		await _back(shell)
		check(SaveEnvelope.unpack(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)), SaveMigrations.CURRENT_SCHEMA).body.has("frame"), "%s：以第 11 版保存" % name)
		check(_stored().state.frame.equals(GameFrame.new(60000, 4, 1)), "%s：前提不變" % name)
		check(_stored().current_plan().slots == _plan(shell), "%s：草稿" % name)
		tear_down()
		await tree.process_frame


func test_a_schema_11_draft_is_restored() -> void:
	var original: GameSession = _framed(60000, 6, 2, 3)
	for slot: int in [0, 3]:
		original.set_slot(slot, "shift")
	original.set_slot(7, "vocal")
	var shell: AppShell = await _load(_packed(original))
	check_eq(shell.current_route(), Routes.SCHEDULE, "有草稿時直接回到行程")
	check(_plan(shell) == original.current_plan().slots, "草稿相同")
	check(_texts(shell.screen).contains("課程 1・打工 2・休息 18") and _texts(shell.screen).contains("第 3 週"), "畫面顯示同一份")
	for name: String in ["schema_11_frame_planning_week_5.json", "schema_11_from_10_planning_mu.json", "schema_11_from_10_from_9_overfull_mu.json"]:
		tear_down()
		await tree.process_frame
		shell = await _load(_sample(name))
		if shell.current_route() == Routes.OFFICE:
			_tap(shell, "ScheduleButton")
		check_eq(shell.current_route(), Routes.SCHEDULE, "%s：可以進入" % name)


# ---- 這一局的前提

## 目前的資料是 4 週與寬限 1 週。讀取的舊局使用自己的前提，畫面的預告與選活動的警告都依照它，並與之後真正的結算相同。
func test_forecasts_use_the_premises_of_the_loaded_game() -> void:
	# [最後一週, 寬限, 週次, 是否為最後一週]
	for sample: Array in [[6, 1, 4, false], [6, 1, 6, true], [4, 1, 4, true], [2, 1, 2, true]]:
		var shell: AppShell = await _load(_packed(_framed(60000, sample[0], sample[1], sample[2])))
		_tap(shell, "ScheduleButton")
		check_eq(_session(shell).state.week, sample[2], "週次")
		check_eq(_text(shell, "FatigueLabel").contains("帶到下週"), not sample[3], "%s：%s" % [sample, _text(shell, "FatigueLabel")])
		check_eq(_session(shell).outlook(_session(shell).current_plan()).is_final, sample[3], "%s：正式的判斷" % [sample])
		_session(shell).commit_week(_session(shell).current_plan())
		_session(shell).close_report()
		check_eq(_session(shell).state.phase == GameState.Phase.FINISHED, sample[3], "%s：結算之後" % [sample])
		tear_down()
		await tree.process_frame


## 同樣連續兩週負債：寬限 1 週的局會破產，寬限 3 週的局只是欠錢。
func test_bankruptcy_uses_the_premises_of_the_loaded_game() -> void:
	for sample: Array in [[1, true], [3, false]]:
		var shell: AppShell = await _load(_packed(_framed(5000, 8, sample[0], 2)))
		_tap(shell, "ScheduleButton")
		var foreseen: WeekOutlook = _session(shell).outlook(_session(shell).current_plan())
		check_eq([foreseen.debt_weeks, foreseen.is_bankrupt], [2, sample[1]], "寬限 %d 週：正式的預告" % sample[0])
		check_eq([_text(shell, "CashLabel").contains("公司會破產"), _text(shell, "CashLabel").contains("欠錢")], [sample[1], not sample[1]], "寬限 %d 週：%s" % [sample[0], _text(shell, "CashLabel")])
		for slot: int in [0, 3, 6, 9]:
			_choose(shell, slot, "shift")
		check(not _session(shell).outlook(_session(shell).current_plan()).is_in_debt(), "打工之後還得清")
		_tap(shell, _slot(9))
		_tap(shell, _card("rest"))
		var note: String = _text(shell, "NoteLabel")
		check_eq([note.contains("公司會破產"), note.contains("欠")], [sample[1], not sample[1]], "寬限 %d 週，選活動：%s" % [sample[0], note])
		_tap(shell, "ConfirmButton")
		_session(shell).commit_week(_session(shell).current_plan())
		check_eq(_session(shell).is_bankrupt(), sample[1], "寬限 %d 週：結算之後" % sample[0])
		tear_down()
		await tree.process_frame


# ---- 保存

## 自動槽裡是第 10 版的進度。安排行程後第一次以第 11 版寫入時失敗：原檔逐位元組不變，草稿仍待保存。
## 下一個保存點補存，並留下一份相同的原檔。
func test_a_draft_survives_a_failed_upgrade() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var original: PackedByteArray = _sample("schema_10_planning_mu.json")
	var shell: AppShell = await _signed("mu", files)
	_gallery.store.delete(AUTO)
	_write(AUTO, original)
	shell.open(Routes.SAVES, {}, true)
	(shell.screen.get_node("%%Tickets/Ticket%d" % AUTO) as Button).pressed.emit()
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeConfirmButton")
	if shell.current_route() == Routes.OFFICE:
		_tap(shell, "ScheduleButton")
	files.is_broken = true
	_choose(shell, 20, "idea_sparks")
	await _back(shell)
	await tree.process_frame
	check(shell.screen.modal.is_open(), "提醒沒有存到")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)) == original, "原檔逐位元組不變")
	_tap(shell, "NoticeCloseButton")
	check(shell.context.service.has_unsaved_progress(), "仍然待保存")
	files.is_broken = false
	_tap(shell, "ScheduleButton")
	check_eq(_stored().current_plan().action_at(20), "idea_sparks", "下一個保存點補存")
	check(SaveEnvelope.unpack(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)), SaveMigrations.CURRENT_SCHEMA).body.has("frame"), "已是第 11 版")
	var kept: Array = _files("auto.json.v10.")
	check_eq(kept.size(), 1, "留下一份原檔")
	for file: String in kept:
		check(FileAccess.get_file_as_bytes(ScreenGallery.DIRECTORY.path_join(file)) == original, "內容等於原檔")


## 自動槽是讀不出來而受保護的存檔時，怎麼安排都不會覆寫它，並且提醒玩家。
func test_a_protected_automatic_slot_is_never_overwritten() -> void:
	var shell: AppShell = await _board()
	var body: Dictionary = SaveCodec.encode(_session(shell), 1000, "9.9.9")
	var newer: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA + 1, body)
	_gallery.store.delete(AUTO)
	_write(AUTO, newer)
	_choose(shell, 0, "vocal")
	_fill_with(shell, "shift")
	_tap(shell, _slot(3))
	shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await tree.process_frame
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeCloseButton")
	await _back(shell)
	await _back(shell)
	await tree.process_frame
	check(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)) == newer, "內容逐位元組不變")
	check_eq(_files("auto.json").size(), 1, "沒有產生其他檔案")
	check(shell.context.service.has_unsaved_progress() and _plan(shell).size() == 2, "行程還在記憶體，仍然待保存")
	if shell.screen.modal.is_open():
		_tap(shell, "NoticeCloseButton")
	check_eq(shell.context.service.save_game(ONE).status, SaveResult.Status.SAVED, "仍可存到其他欄位")


## SAVE-005C 之後，含有不合法行程的存檔照常讀取，行程原樣保留並列出問題，不會當掉，也不會改動檔案。
func test_a_save_with_an_illegal_plan_loads_and_is_kept_as_written() -> void:
	for slots: Dictionary in [{0: "shift"}, {0: "removed_course"}, {0: "shift", 1: "shift", 2: "shift", 3: "shift", 4: "shift", 5: "shift", 6: "shift"}]:
		var session: GameSession = _framed(60000, 4, 1)
		session.set_slot(20, "vocal")
		var bytes: PackedByteArray = _packed(session)
		var body: Dictionary = SaveEnvelope.unpack(bytes, SaveMigrations.CURRENT_SCHEMA).body
		body["plan"] = _encoded_plan(body["plan"], slots)
		bytes = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)
		var shell: AppShell = await _signed()
		_write(ONE, bytes)
		var is_legal: bool = slots == {0: "shift"}
		# 第一項是對照：同樣改寫而合法的行程沒有問題，後面兩項各有一格不能執行。
		var found: LoadResult = _gallery.store.load_slot(ONE, shell.context.content.catalog)
		check_eq(found.status, LoadResult.Status.LOADED, "%s" % [slots])
		var kept: WeekPlan = found.session.current_plan()
		check_eq(kept.slots, slots, "行程原樣保留：%s" % [slots])
		check_eq(found.session.plan_problems(kept).size(), 0 if is_legal else 1, "不能執行的格子：%s" % [slots])
		check_eq(found.session.check_plan(kept) == GameSession.Outcome.OK, is_legal, "修正前不能結算：%s" % [slots])
		shell.open(Routes.SAVES, {}, true)
		check(shell.current_route() == Routes.SAVES and FileAccess.get_file_as_bytes(_gallery.store.path(ONE)) == bytes, "畫面正常，檔案不變")
		tear_down()
		await tree.process_frame


## 以存檔的格式寫出行程，和範例的格式相同。
func _encoded_plan(example: Variant, slots: Dictionary) -> Variant:
	if example is Dictionary:
		var result: Dictionary = {}
		for slot: int in slots:
			result[str(slot)] = slots[slot]
		return result
	var rows: Array = []
	for slot: int in slots:
		rows.append([slot, slots[slot]] if example[0] is Array else {"slot": slot, "action": slots[slot]})
	return rows
