extends SaveTestCase
## 存檔第 11 版的 frame：一局遊戲的開局現金、最後一週與負債寬限，以及由第 10 版升級的步驟。

const SAMPLES: String = "res://tests/fixtures/saves/schema_10_%s.json"
const DAMAGED: LoadResult.Status = LoadResult.Status.DAMAGED
const MIGRATION_FAILED: LoadResult.Status = LoadResult.Status.MIGRATION_FAILED
const SCHEMA_10: Dictionary = {"starting_cash": 60000, "final_week": 4, "debt_grace_weeks": 1}


func _decode(body: Dictionary, content: Catalog = catalog()) -> LoadResult:
	return SaveCodec.decode(body, content)


func _sample_body(sample: String) -> Dictionary:
	return SaveEnvelope.unpack(read_bytes(SAMPLES % sample), 10).body


## 改動第 10 版的內容後重新計算校驗碼，經由正式的讀檔流程讀取。
func _load_schema_10(body: Dictionary) -> LoadResult:
	write_bytes(store.path(ONE), SaveEnvelope.pack(10, body))
	return store.load_slot(ONE, catalog())


func _shift_cash(body: Dictionary, amount: float) -> void:
	body["cash"] += amount
	for entry: Dictionary in body["ledger"]:
		entry["cash_after"] += amount


func test_a_new_game_takes_its_frame_from_the_data_once() -> void:
	var content: Catalog = catalog(70000, 6)
	content.debt_grace_weeks = 2
	var session: GameSession = new_session(content)
	var frame: GameFrame = session.state.frame
	check_eq([frame.starting_cash, frame.final_week, frame.debt_grace_weeks], [70000, 6, 2], "取自開始時的資料")
	check_eq(session.state.cash, 70000, "開局現金")
	# 遊戲進行中資料又被修改：這一局不受影響。
	content.starting_cash = 1
	content.final_week = 1
	content.debt_grace_weeks = 0
	check_eq([frame.starting_cash, frame.final_week, frame.debt_grace_weeks], [70000, 6, 2], "之後不隨資料改變")
	finish(session)
	check_eq(session.state.week, 6, "照這一局的期限結束")


func test_the_frame_cannot_be_changed_from_outside() -> void:
	var session: GameSession = new_session()
	var frame: GameFrame = session.state.frame
	frame.starting_cash = 999999
	frame.final_week = 99
	frame.debt_grace_weeks = 99
	check_eq([frame.starting_cash, frame.final_week, frame.debt_grace_weeks], [60000, 4, 1], "指定新的值沒有效果")
	check(session.state.copy().frame.equals(frame), "複製的狀態帶著相同的前提")
	finish(session)
	check_eq(session.state.week, 4, "遊戲照原本的期限結束")
	check_eq(body_of(session)["frame"], {"starting_cash": 60000.0, "final_week": 4.0, "debt_grace_weeks": 1.0}, "存檔寫出的也是原本的值")


func test_frame_survives_saving_and_loading() -> void:
	var content: Catalog = catalog(70000, 6)
	content.debt_grace_weeks = 2
	var session: GameSession = session_at(3, content)
	check_eq(store.save(ONE, session).status, SaveResult.Status.SAVED, "存檔")
	check(read_bytes(store.path(ONE)).get_string_from_utf8().begins_with("{\"schema\":11,"), "第 11 版")
	var loaded: GameSession = store.load_slot(ONE, catalog()).session
	check_same(loaded, session, "讀取")
	check_eq([loaded.state.frame.starting_cash, loaded.state.frame.final_week, loaded.state.frame.debt_grace_weeks], [70000, 6, 2], "前提來自存檔，不是目前的資料")


func test_rejects_a_missing_or_malformed_frame() -> void:
	var changes: Dictionary[String, Callable] = {
		"沒有 frame": func(body: Dictionary) -> void: body.erase("frame"),
		"frame 不是物件": func(body: Dictionary) -> void: body["frame"] = [60000, 4, 1],
		"frame 是空值": func(body: Dictionary) -> void: body["frame"] = null,
		"frame 有未知欄位": func(body: Dictionary) -> void: body["frame"]["rent"] = 8000,
		"frame 有 game_id": func(body: Dictionary) -> void: body["frame"]["game_id"] = "1",
	}
	for field: String in SaveCodec.FRAME_FIELDS:
		changes["缺少 %s" % field] = func(body: Dictionary) -> void: body["frame"].erase(field)
		changes["%s 是文字" % field] = func(body: Dictionary) -> void: body["frame"][field] = "4"
		changes["%s 不是整數" % field] = func(body: Dictionary) -> void: body["frame"][field] = 4.5
		changes["%s 是空值" % field] = func(body: Dictionary) -> void: body["frame"][field] = null
		changes["%s 是布林" % field] = func(body: Dictionary) -> void: body["frame"][field] = true
		changes["%s 是負數" % field] = func(body: Dictionary) -> void: body["frame"][field] = -1
		changes["%s 超過整數可以精確表示的範圍" % field] = func(body: Dictionary) -> void: body["frame"][field] = 9007199254740993.0
	for label: String in changes:
		var body: Dictionary = body_of(session_at(2))
		changes[label].call(body)
		var result: LoadResult = _decode(body)
		check_eq(result.status, DAMAGED, label)
		check(result.session == null, "%s：不載入" % label)


func test_frame_values_must_be_within_fixed_bounds() -> void:
	# [欄位, 值, 是否接受]。範圍是固定的常數，與目前的遊戲資料無關。
	var cases: Array[Array] = [
		["starting_cash", -1, false], ["starting_cash", 0, true], ["starting_cash", GameFrame.MAX_STARTING_CASH, true], ["starting_cash", GameFrame.MAX_STARTING_CASH + 1, false],
		["final_week", 0, false], ["final_week", 1, true], ["final_week", GameFrame.MAX_WEEKS, true], ["final_week", GameFrame.MAX_WEEKS + 1, false],
		["debt_grace_weeks", 0, true], ["debt_grace_weeks", GameFrame.MAX_WEEKS, true], ["debt_grace_weeks", GameFrame.MAX_WEEKS + 1, false],
	]
	for case: Array in cases:
		var content: Catalog = catalog()
		if case[2]:
			# 以這個值開始一局新的遊戲，存檔後必須讀得回來。
			content.set(case[0], case[1])
			var session: GameSession = Baseline.new_game(content, 42)
			var result: LoadResult = _decode(body_of(session))
			check_eq(result.status, LOADED, "%s = %d：%s" % [case[0], case[1], "；".join(result.errors)])
			check(GameFrame.of(content).is_valid(), "%s = %d 是合法的前提" % [case[0], case[1]])
		else:
			var body: Dictionary = body_of(Baseline.new_game(content, 42))
			body["frame"][case[0]] = case[1]
			if case[0] == "starting_cash":
				# 現金跟著改，帳本仍然對得上：被拒絕的原因只能是超出範圍。
				body["cash"] = case[1]
			check_eq(_decode(body).status, DAMAGED, "%s = %d 超出範圍" % [case[0], case[1]])
	check_eq([GameFrame.MAX_STARTING_CASH, GameFrame.MAX_WEEKS], [1000000000000, 5200], "範圍是固定的常數")
	# 遊戲資料的上限比存檔的範圍小也不影響：存檔只看自己的範圍。
	var long_game: Catalog = catalog(60000, 5000)
	check_eq(_decode(body_of(session_at(2, long_game)), catalog()).status, LOADED, "5000 週的遊戲可以在四週的資料下讀取")


func test_frame_must_agree_with_the_rest_of_the_save() -> void:
	var changes: Dictionary[String, Callable] = {
		"最後一週早於目前的週次": func(body: Dictionary) -> void: body["frame"]["final_week"] = 2,
		"開局現金與帳本不符": func(body: Dictionary) -> void: body["frame"]["starting_cash"] = 70000,
	}
	for label: String in changes:
		var body: Dictionary = body_of(session_at(3))
		changes[label].call(body)
		check_eq(_decode(body).status, DAMAGED, label)
	var exploring: Dictionary = body_of(Baseline.new_game(catalog(), 42))
	exploring["frame"]["starting_cash"] = 70000
	check_eq(_decode(exploring).status, DAMAGED, "探索階段的現金必須等於這一局的開局現金")
	var finished: GameSession = session_at(4)
	rest_one_week(finished)
	check_eq(finished.state.phase, GameState.Phase.FINISHED, "第 4 週結束")
	var early: Dictionary = body_of(finished)
	early["frame"]["final_week"] = 52
	check_eq(_decode(early).status, DAMAGED, "期限是 52 週時，第 4 週還不能結束")
	# 把期限寫得很長不會讓讀檔多做任何事：帳本的筆數仍然必須等於已經結算的週數。
	var long_frame: Dictionary = body_of(session_at(3))
	long_frame["frame"]["final_week"] = GameFrame.MAX_WEEKS
	var result: LoadResult = _decode(long_frame)
	check_eq(result.status, LOADED, "期限很長、只玩了兩週：%s" % "；".join(result.errors))
	check_eq(result.session.state.ledger.size() if result.session else -1, 2, "帳本只有實際玩過的兩週")


## 升級步驟本身：只加入第 10 版固定的前提，不讀取其他任何東西。
func test_the_upgrade_step_is_pure_and_repeatable() -> void:
	check_eq(SaveMigrations.SCHEMA_10_FRAME, SCHEMA_10, "第 10 版的前提是寫死的 60000、4、1")
	var content: Catalog = catalog(70000, 52)
	content.debt_grace_weeks = 5
	for sample: String in ["scouting", "planning_mu", "finished_yuan", "from_8_mixed"]:
		var body: Dictionary = _sample_body(sample)
		var before: String = JSON.stringify(body)
		var first: Dictionary = SaveMigrations.new().upgrade(body, 10)
		var second: Dictionary = SaveMigrations.new().upgrade(body, 10)
		check_eq(JSON.stringify(body), before, "%s：傳入的內容沒有被修改" % sample)
		check_eq(JSON.stringify(first), JSON.stringify(second), "%s：升級兩次結果相同" % sample)
		check_eq(first["frame"], SCHEMA_10, "%s：補上固定的前提，與目前的資料無關" % sample)
		check_eq([first["seed"], first["rng_state"]], [body["seed"], body["rng_state"]], "%s：亂數不變" % sample)
		# 升級的結果是獨立的內容：修改它不會影響寫死的基準，也不會影響下一次升級。
		check(not (first["frame"] as Dictionary).is_read_only(), "%s：補上的前提不是共用的常數" % sample)
		second["frame"] = {"starting_cash": 1, "final_week": 1, "debt_grace_weeks": 0}
		check_eq(SaveMigrations.new().upgrade(body, 10)["frame"], SCHEMA_10, "%s：之後的升級仍然得到原本的基準" % sample)
		first.erase("frame")
		check_eq(JSON.stringify(first), before, "%s：其餘內容不變" % sample)
		check(SaveMigrations.new().upgrade(first, 9).is_empty(), "第 9 版沒有升級路徑")
		# 目前的資料不同也不影響升級的結果。
		write_bytes(store.path(ONE), read_bytes(SAMPLES % sample))
		var loaded: LoadResult = store.load_slot(ONE, content)
		check_eq(loaded.status, LOADED, "%s：資料改變後仍然可以升級讀取" % sample)
		check_eq(loaded.session.state.frame.starting_cash if loaded.session else 0, 60000, "%s：開局現金來自第 10 版的事實" % sample)


func test_schema_10_content_that_already_has_a_frame_is_not_upgraded() -> void:
	var body: Dictionary = _sample_body("planning_mu")
	body["frame"] = SCHEMA_10.duplicate()
	check(SaveMigrations.new().upgrade(body, 10).is_empty(), "步驟回報失敗")
	var result: LoadResult = _load_schema_10(body)
	check_eq(result.status, MIGRATION_FAILED, "升級失敗")
	check_eq(store.save(ONE, session_at(2)).status, SaveResult.Status.PROTECTED, "原檔受保護")
	# 即使帶著一個與被改過的金額相符的 frame，也不會被採用。
	var shifted: Dictionary = _sample_body("planning_mu")
	_shift_cash(shifted, 10000.0)
	shifted["frame"] = {"starting_cash": 70000, "final_week": 4, "debt_grace_weeks": 1}
	check_eq(_load_schema_10(shifted).status, MIGRATION_FAILED, "自己帶著相符的 frame 的第 10 版內容")


## 第 10 版原本拒絕的金額竄改，升級後仍然拒絕：開局現金不由存檔的內容推算。
func test_upgrading_does_not_accept_tampered_cash() -> void:
	var cases: Array[Array] = [
		["探索階段的現金 +10000", "scouting", func(body: Dictionary) -> void: body["cash"] += 10000.0],
		["談判中的現金 +10000", "talks_mu", func(body: Dictionary) -> void: body["cash"] += 10000.0],
		["已簽約、沒有帳本的現金 +10000", "signed_mu", func(body: Dictionary) -> void: body["cash"] += 10000.0],
		["已簽約、沒有帳本的現金 -59000", "signed_yuan", func(body: Dictionary) -> void: body["cash"] -= 59000.0],
		["帳本第一筆的 cash_after +10000", "planning_mu", func(body: Dictionary) -> void: body["ledger"][0]["cash_after"] += 10000.0],
		["整本帳本與最終現金 +10000", "planning_mu", func(body: Dictionary) -> void: _shift_cash(body, 10000.0)],
		["已結束的存檔整本 +1000000", "finished_mu", func(body: Dictionary) -> void: _shift_cash(body, 1000000.0)],
		["破產的存檔整本 +100000", "bankrupt_mu", func(body: Dictionary) -> void: _shift_cash(body, 100000.0)],
		["由舊進度而來的存檔整本 +10000", "from_8_mixed", func(body: Dictionary) -> void: _shift_cash(body, 10000.0)],
		["只改最終現金 +1", "planning_mu", func(body: Dictionary) -> void: body["cash"] += 1.0],
	]
	for case: Array in cases:
		check_eq(_load_schema_10(_sample_body(case[1])).status, LOADED, "%s：沒有修改時可以讀取" % case[0])
		var body: Dictionary = _sample_body(case[1])
		(case[2] as Callable).call(body)
		var result: LoadResult = _load_schema_10(body)
		check_eq(result.status, MIGRATION_FAILED, "%s：升級後通不過檢查" % case[0])
		check(result.session == null, "%s：不載入" % case[0])
		check_eq(store.save(ONE, session_at(2)).status, SaveResult.Status.PROTECTED, "%s：原檔受保護" % case[0])


func test_versions_around_the_current_one_are_told_apart() -> void:
	var body: Dictionary = body_of(session_at(2))
	var statuses: Dictionary[int, LoadResult.Status] = {
		9: LoadResult.Status.RETIRED_SCHEMA, 11: LOADED, 12: LoadResult.Status.NEWER_SCHEMA, 1000: LoadResult.Status.NEWER_SCHEMA,
	}
	for schema: int in statuses:
		write_bytes(store.path(ONE), SaveEnvelope.pack(schema, body))
		check_eq(store.load_slot(ONE, catalog()).status, statuses[schema], "第 %d 版" % schema)
	# 第 11 版的內容包成第 10 版：已經有 frame，不升級。
	write_bytes(store.path(ONE), SaveEnvelope.pack(10, body))
	check_eq(store.load_slot(ONE, catalog()).status, MIGRATION_FAILED, "帶著 frame 的第 10 版")


## 讀取、預覽與瀏覽存檔都不改動第 10 版的檔案。第一次存檔時才寫成第 11 版，原檔另外保留。
func test_reading_never_rewrites_a_schema_10_file() -> void:
	var original: PackedByteArray = read_bytes(SAMPLES % "planning_mu")
	write_bytes(store.path(AUTO), original)
	var service: GameService = GameService.new(catalog(), store)
	check_eq(service.inspect(AUTO).status, LOADED, "瀏覽")
	check_eq(service.inspect(AUTO).schema, 10, "記得原本的格式")
	check_eq(service.load_game(AUTO).status, LOADED, "讀取")
	service.session.preview(service.session.state.plan)
	check_eq(DirAccess.get_files_at(directory), PackedStringArray([SaveStore.FILE_NAMES[AUTO]]), "沒有產生任何檔案")
	check(read_bytes(store.path(AUTO)) == original, "原檔逐位元組不變")
	check_eq(service.autosave().status, SaveResult.Status.SAVED, "第一次存檔")
	check(read_bytes(store.path(AUTO)).get_string_from_utf8().begins_with("{\"schema\":11,"), "寫成第 11 版")
	var kept: Array = Array(DirAccess.get_files_at(directory)).filter(func(file: String) -> bool: return file.contains(".v10."))
	check_eq(kept.size(), 1, "保留一份第 10 版的原檔：%s" % [kept])
	check(read_bytes(directory.path_join(kept[0])) == original if kept.size() == 1 else false, "原檔逐位元組相同")
	check(read_bytes(store.path(AUTO, SaveStore.BACKUP)) == original, "原檔也成為備份")
	check_eq(service.autosave().status, SaveResult.Status.SAVED, "再存一次")
	check_eq(Array(DirAccess.get_files_at(directory)).filter(func(file: String) -> bool: return file.contains(".v10.")).size(), 1, "升級之後的存檔不再產生原檔的副本")
	check_same(store.load_slot(AUTO, catalog()).session, service.session, "讀回相同的進度")


func test_an_illegal_schema_10_file_is_never_overwritten() -> void:
	var body: Dictionary = _sample_body("planning_mu")
	body["cash"] += 1000.0
	var illegal: PackedByteArray = SaveEnvelope.pack(10, body)
	write_bytes(store.path(AUTO), illegal)
	var service: GameService = GameService.new(catalog(), store)
	check_eq(service.load_game(AUTO).status, MIGRATION_FAILED, "讀不出來")
	service.start_new_game(7)
	Scout.sign(service.session, "mu")
	check_eq(service.autosave().status, SaveResult.Status.PROTECTED, "自動存檔不可覆寫")
	check_eq(service.save_game(AUTO).status, SaveResult.Status.PROTECTED, "手動存檔也不可覆寫")
	check(read_bytes(store.path(AUTO)) == illegal, "原檔逐位元組不變")
	check_eq(DirAccess.get_files_at(directory), PackedStringArray([SaveStore.FILE_NAMES[AUTO]]), "沒有產生其他檔案")


## 主檔與備份是不同的版本：各自照自己的格式讀取，第 10 版的那一份在被取代前另外保留。
func test_main_and_backup_of_different_schemas() -> void:
	var older: PackedByteArray = older_bytes(session_at(2))
	check_eq(store.save(ONE, session_at(3)).status, SaveResult.Status.SAVED, "第 11 版的主檔")
	write_bytes(store.path(ONE, SaveStore.BACKUP), older)
	check_eq(store.load_slot(ONE, catalog()).session.state.week, 3, "讀到主檔")
	check_eq(store.load_backup(ONE, catalog()).session.state.week, 2, "第 10 版的備份可以升級讀取")
	check_eq(store.save(ONE, session_at(4)).status, SaveResult.Status.SAVED, "再存檔")
	check(Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool:
		return file.contains(".v10.") and read_bytes(directory.path_join(file)) == older), "第 10 版的備份被換掉之前保留了一份")
	# 反過來：主檔第 10 版、備份第 11 版。
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	check_eq(store.save(ONE, session_at(1)).status, SaveResult.Status.SAVED, "第 11 版")
	DirAccess.rename_absolute(store.path(ONE), store.path(ONE, SaveStore.BACKUP))
	write_bytes(store.path(ONE), older)
	var loaded: LoadResult = store.load_slot(ONE, catalog())
	check_eq([loaded.status, loaded.schema, loaded.session.state.week], [LOADED, 10, 2], "讀到第 10 版的主檔")
	check_eq(store.save(ONE, loaded.session).status, SaveResult.Status.SAVED, "存檔")
	check(Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool:
		return file.contains(".v10.") and read_bytes(directory.path_join(file)) == older), "第 10 版的主檔保留了一份")


## 讀取另一局之前的提醒：前提不同就是不同的一局，即使種子與經過相同。
func test_same_seed_with_a_different_frame_is_another_game() -> void:
	var service: GameService = GameService.new(catalog(), store)
	var stored: GameSession = Baseline.new_game(catalog(), 42)
	check_eq(store.save(EXPLORE, stored).status, SaveResult.Status.SAVED, "探索槽")
	check(not service.would_replace_exploration(Baseline.new_game(catalog(), 42)), "同一局：不提醒")
	for change: Callable in [
		func(content: Catalog) -> void: content.starting_cash = 70000,
		func(content: Catalog) -> void: content.final_week = 52,
		func(content: Catalog) -> void: content.debt_grace_weeks = 2,
	]:
		var content: Catalog = catalog()
		change.call(content)
		var other: GameSession = Baseline.new_game(content, 42)
		check(service.would_replace_exploration(other), "前提不同：探索槽會被取代，提醒")
		check(not GameService.is_same_save(other, stored), "不是同一份進度")
	# 簽約後的自動槽也一樣。
	check_eq(store.save(AUTO, session_at(2)).status, SaveResult.Status.SAVED, "自動槽")
	check_eq(service.autosave_risk(session_at(3)).kind, GameService.AutosaveRisk.Kind.NONE, "同一局較晚的進度：不提醒")
	check_eq(service.autosave_risk(session_at(3, catalog(70000))).kind, GameService.AutosaveRisk.Kind.REPLACES, "開局現金不同：提醒")
	check_eq(service.autosave_risk(session_at(3, catalog(60000, 52))).kind, GameService.AutosaveRisk.Kind.REPLACES, "期限不同：提醒")
