extends SaveTestCase
## 第 10 版的凍結樣本。這些檔案是之後每一次存檔改動的基準：只能讀取，不可重新產生或修改。
##
## schema_10_from_N_* 由第 N 版的正式樣本，以退役前的程式（main 1a7a39b）升級而成。
## 它們帶有只會出現在舊進度裡、但在第 10 版仍然合法的內容：舊公式的帳本、舊條款的合約與談判、補上的潛力與天賦。
## 來源與規則見 tests/fixtures/saves/README.md。

const DIRECTORY: String = "res://tests/fixtures/saves"
const SAVED: SaveResult.Status = SaveResult.Status.SAVED
## 人物原本的六項能力之外，第 6 版才有的四項。
const SHARES: Array[int] = [25, 30, 35, 40, 45, 50, 55, 60]


func _samples() -> PackedStringArray:
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIRECTORY):
		if file.begins_with("schema_10_") and file.ends_with(".json"):
			names.append(file.trim_suffix(".json"))
	names.sort()
	return names


func _samples_11() -> PackedStringArray:
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIRECTORY):
		if file.begins_with("schema_11_") and file.ends_with(".json"):
			names.append(file.trim_suffix(".json"))
	names.sort()
	return names


func _bytes(sample: String) -> PackedByteArray:
	return read_bytes("%s/%s.json" % [DIRECTORY, sample])


func _load(sample: String) -> GameSession:
	write_bytes(store.path(ONE), _bytes(sample))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "%s：%s" % [sample, "；".join(result.errors)])
	return result.session


func _sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _encoded(session: GameSession) -> Dictionary:
	return SaveCodec.encode(session, 0, "")


func test_samples_are_exactly_the_frozen_files() -> void:
	var expected: Dictionary[String, String] = {}
	for line: String in FileAccess.get_file_as_string(DIRECTORY.path_join("SHA256SUMS")).split("\n", false):
		expected[line.get_slice("  ", 1)] = line.get_slice("  ", 0)
	check_eq(expected.size(), 124, "32 份第 10 版、63 份由舊版升級、9 份退役版本，以及 20 份第 11 版的樣本")
	var found: PackedStringArray = []
	for sample: String in _samples() + _samples_11():
		found.append(sample + ".json")
	for file: String in DirAccess.get_files_at(DIRECTORY.path_join("retired")):
		if file.ends_with(".json"):
			found.append("retired/" + file)
	for file: String in found:
		check_eq(_sha256(read_bytes(DIRECTORY.path_join(file))), expected.get(file, "不在清單中"), "%s 沒有被修改或重新產生" % file)
	check_eq(found.size(), expected.size(), "沒有多出或缺少樣本")


func test_every_sample_loads_and_writes_back_the_same_content() -> void:
	for sample: String in _samples():
		write_bytes(store.path(ONE), _bytes(sample))
		var loaded: LoadResult = store.load_slot(ONE, catalog())
		check_eq(loaded.status, LOADED, "%s：%s" % [sample, "；".join(loaded.errors)])
		if loaded.session == null:
			continue
		check_eq(loaded.schema, 10, "%s 的格式版本" % sample)
		var original: Dictionary = SaveEnvelope.unpack(_bytes(sample), 10).body
		var encoded: Dictionary = SaveCodec.encode(loaded.session, loaded.saved_at, loaded.game_version)
		# 升級只加入 frame。拿掉它之後，每一個欄位都必須與原檔相同，連編碼出來的位元組也相同。
		check_eq(encoded.get("frame"), SaveMigrations.SCHEMA_10_FRAME, "%s：升級時補上第 10 版的前提" % sample)
		encoded.erase("frame")
		var again: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		check(again == original, "%s：讀取後再寫出，除了 frame 以外內容相同" % sample)
		check_eq(loaded.session.rng.to_save(), {"seed": original["seed"], "rng_state": original["rng_state"]}, "%s：亂數的種子與狀態" % sample)
		check(SaveEnvelope.pack(10, encoded) == _bytes(sample), "%s：除了 frame 以外編碼出相同的位元組" % sample)


func _short_hash(body: Dictionary) -> String:
	return JSON.stringify(body).sha256_text().left(16)


## 預期的結果由升級之前的程式（第 10 版，main 5bef671）產生，記錄在 expected_from_schema_10.json：
## 每一份樣本讀取後的完整狀態，以及已簽約的樣本接著玩到結束的狀態與之後抽出的三個亂數。
## 升級到第 11 版之後，除了新增的 frame，這些都必須完全相同。
func test_upgraded_samples_match_what_schema_10_produced() -> void:
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY.path_join("expected_from_schema_10.json")))
	check_eq(expected.size(), 95, "每一份第 10 版樣本都有紀錄")
	var played: int = 0
	for sample: String in _samples():
		write_bytes(store.path(ONE), _bytes(sample))
		var loaded: LoadResult = store.load_slot(ONE, catalog())
		var record: Dictionary = expected.get(sample + ".json", {})
		if loaded.session == null or record.is_empty():
			check(false, "%s 讀不出來，或沒有紀錄" % sample)
			continue
		var session: GameSession = loaded.session
		var state: Dictionary = SaveCodec.encode(session, loaded.saved_at, loaded.game_version)
		state.erase("frame")
		check_eq(_short_hash(state), record["state"], "%s：讀取後的狀態" % sample)
		check_eq(record.has("end"), session.state.phase != GameState.Phase.SCOUTING, "%s：已簽約的樣本才有結束的紀錄" % sample)
		if not record.has("end"):
			continue
		played += 1
		while session.state.phase != GameState.Phase.FINISHED:
			if session.state.phase == GameState.Phase.REPORT:
				session.close_report()
			else:
				session.commit_week(session.state.plan)
		var ended: Dictionary = SaveCodec.encode(session, 0, "")
		ended.erase("frame")
		check_eq(_short_hash(ended), record["end"], "%s：接著玩到結束的狀態" % sample)
		check_eq(range(3).map(func(_index: int) -> float: return float(session.rng.roll(1, 1000000))), record["rolls"], "%s：結束後抽出的亂數" % sample)
	check_eq(played, 63, "已簽約的樣本")


## 第 11 版的凍結樣本：15 份由第 10 版樣本升級後寫出，5 份以不同的前提開始。
func test_schema_11_samples_load_and_write_back_the_same_bytes() -> void:
	var frames: Dictionary[String, Array] = {
		"schema_11_frame_scouting": [70000, 6, 2], "schema_11_frame_report_week_4": [70000, 6, 2], "schema_11_frame_planning_week_5": [70000, 6, 2],
		"schema_11_frame_finished_week_6": [70000, 6, 2], "schema_11_frame_bankrupt_week_1": [5000, 4, 0],
	}
	check_eq(_samples_11().size(), 20, "第 11 版樣本的數量")
	# 目前的資料與這些樣本的前提都不同，仍然必須讀得出來。
	for content: Catalog in [catalog(), catalog(123456, 9)]:
		for sample: String in _samples_11():
			write_bytes(store.path(ONE), _bytes(sample))
			var loaded: LoadResult = store.load_slot(ONE, content)
			check_eq(loaded.status, LOADED, "%s：%s" % [sample, "；".join(loaded.errors)])
			if loaded.session == null:
				continue
			check_eq(loaded.schema, 11, "%s 的格式版本" % sample)
			check(SaveEnvelope.pack(11, SaveCodec.encode(loaded.session, loaded.saved_at, loaded.game_version)) == _bytes(sample), "%s：讀取後編碼出相同的位元組" % sample)
			var frame: GameFrame = loaded.session.state.frame
			check_eq([frame.starting_cash, frame.final_week, frame.debt_grace_weeks], frames.get(sample, [60000, 4, 1]), "%s 的前提" % sample)
			store.delete(TWO)
			check_eq(store.save(TWO, loaded.session).status, SAVED, "%s：再存檔" % sample)
			check_same(store.load_slot(TWO, content).session, loaded.session, "%s：再存檔後讀取相同" % sample)
			check(not Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.contains(".v1")), "%s：第 11 版存檔不產生升級前的副本" % sample)
	check_eq(_load_11("schema_11_frame_finished_week_6").state.week, 6, "六週的遊戲在第 6 週結束")
	check(_load_11("schema_11_frame_bankrupt_week_1").is_bankrupt(), "沒有寬限的遊戲第 1 週破產")
	check(not _load_11("schema_11_frame_report_week_4").is_bankrupt(), "六週的遊戲第 4 週還沒結束")
	var continuing: GameSession = _load_11("schema_11_frame_report_week_4")
	continuing.close_report()
	check_eq([continuing.state.phase, continuing.state.week], [GameState.Phase.PLANNING, 5], "看完第 4 週的週報後進入第 5 週")


func _load_11(sample: String) -> GameSession:
	write_bytes(store.path(ONE), _bytes(sample))
	return store.load_slot(ONE, catalog()).session


## 由第 10 版樣本升級而成的第 11 版樣本，就是「讀取第 10 版、存成第 11 版」的結果。之後這段路徑寫出的位元組不可改變。
func test_upgrading_a_schema_10_sample_writes_the_frozen_schema_11_bytes() -> void:
	var count: int = 0
	for sample: String in _samples_11():
		if not sample.begins_with("schema_11_from_10_"):
			continue
		count += 1
		write_bytes(store.path(ONE), _bytes(sample.replace("schema_11_from_10_", "schema_10_")))
		var loaded: LoadResult = store.load_slot(ONE, catalog())
		check(SaveEnvelope.pack(11, SaveCodec.encode(loaded.session, loaded.saved_at, loaded.game_version)) == _bytes(sample), "%s：升級後寫出的位元組" % sample)
	check_eq(count, 15, "由第 10 版升級的樣本")


func test_every_sample_saves_and_reloads_to_the_same_game() -> void:
	for sample: String in _samples():
		var session: GameSession = _load(sample)
		if session == null:
			continue
		check_eq(store.save(TWO, session).status, SAVED, "%s：以目前版本存檔" % sample)
		check_same(store.load_slot(TWO, catalog()).session, session, "%s：再次讀取" % sample)
		store.delete(TWO)


## 讀取兩次、做相同的事，得到完全相同的結果：能力、金額、帳本與亂數都由存檔決定。
func test_every_signed_sample_plays_on_the_same_way_every_time() -> void:
	var played: int = 0
	for sample: String in _samples():
		var first: GameSession = _load(sample)
		var second: GameSession = _load(sample)
		if first == null or second == null or first.state.phase == GameState.Phase.SCOUTING:
			continue
		played += 1
		for session: GameSession in [first, second]:
			while session.state.phase != GameState.Phase.FINISHED:
				if session.state.phase == GameState.Phase.REPORT:
					session.close_report()
				else:
					check_eq(session.commit_week(session.state.plan), GameSession.Outcome.OK, "%s：執行排好的行程" % sample)
			# 亂數接著存檔的狀態往下走。
			session.rng.roll(1, 1000000)
		check(_encoded(first) == _encoded(second), "%s：兩次的結果完全相同" % sample)
		check_eq(first.rng.to_save(), second.rng.to_save(), "%s：亂數的下一步相同" % sample)
		check_eq(store.save(TWO, first).status, SAVED, "%s：結束後存檔" % sample)
		check_same(store.load_slot(TWO, catalog()).session, first, "%s：結束後再次讀取" % sample)
		store.delete(TWO)
	check(played >= 40, "已簽約的樣本都接著玩過，實際 %d 份" % played)


## 主亂數已經離開初始狀態的存檔。正式流程目前不會抽取主亂數，其他樣本都停在初始狀態，
## 因此只有這幾份能發現「讀檔時忘了還原狀態、改用種子重建」。
func test_random_state_is_restored_not_rebuilt_from_the_seed() -> void:
	for sample: String in ["schema_10_random_moved_scouting_mu", "schema_10_random_moved_scouting_yuan", "schema_10_random_moved_planning_mu", "schema_10_random_moved_planning_yuan"]:
		var body: Dictionary = SaveEnvelope.unpack(_bytes(sample), 10).body
		var session: GameSession = _load(sample)
		if session == null:
			continue
		var fresh: SeededRng = SeededRng.new((body["seed"] as String).to_int())
		check(body["rng_state"] != fresh.to_save()["rng_state"], "%s：樣本確實不在初始狀態" % sample)
		var continued: SeededRng = SeededRng.from_save(body)
		var expected: Array = range(8).map(func(_index: int) -> int: return continued.roll(1, 1000000))
		var rebuilt: Array = range(8).map(func(_index: int) -> int: return fresh.roll(1, 1000000))
		var actual: Array = range(8).map(func(_index: int) -> int: return session.rng.roll(1, 1000000))
		check_eq(actual, expected, "%s：接著存檔的狀態往下抽" % sample)
		check(actual != rebuilt, "%s：不是由種子重新開始" % sample)


## 舊合約維持原本的分成。過去的帳本不變，之後的收入、預覽與存讀檔也都用原本的分成。
func test_old_contracts_keep_their_share_forever() -> void:
	for share: int in SHARES:
		var session: GameSession = _load("schema_10_from_4_signed_%d" % share)
		if session == null:
			continue
		check_eq([session.state.artist.contract.company_share, session.state.artist.loyalty], [share, 50], "%d%% 不變" % share)
		check_eq([session.state.ledger[1][0].income, session.state.ledger[1][0].artist_income], [50 * share, 5000 - 50 * share], "%d%% 過去的帳本" % share)
		if session.state.phase == GameState.Phase.REPORT:
			session.close_report()
		session.set_slot(0, "shift")
		var preview: WeekReport = session.preview(session.state.plan)
		var before: int = session.state.cash
		session.commit_week(session.state.plan)
		var entry: LedgerEntry = session.state.ledger[session.state.week][0]
		check_eq([entry.income, entry.artist_income, preview.cash_end], [50 * share, 5000 - 50 * share, session.state.cash], "%d%% 之後的收入" % share)
		check(session.state.cash < before + 50 * 65, "沒有被提高到新合約的分成")


func test_contracts_from_before_negotiation_stay_at_forty_percent() -> void:
	for sample: String in ["schema_10_from_3_signed", "schema_10_from_3_report", "schema_10_from_1_planning"]:
		var session: GameSession = _load(sample)
		if session:
			check_eq(session.state.artist.contract.company_share, 40, "%s 的分成" % sample)


## 由舊版補上的潛力與天賦標示為產生版本 0，內容照存檔，不重新抽取。
func test_potential_and_traits_added_to_old_progress_are_read_as_saved() -> void:
	for sample: String in ["schema_10_from_5_planning", "schema_10_from_5_ready", "schema_10_from_1_planning"]:
		var session: GameSession = _load(sample)
		if session == null:
			continue
		var body: Dictionary = SaveEnvelope.unpack(_bytes(sample), 10).body
		for id: String in session.state.candidates:
			var candidate: CandidateState = session.state.candidates[id]
			check_eq(candidate.potential.generation, Potential.FROM_OLD_SAVE, "%s %s 的潛力來自舊進度" % [sample, id])
			check_eq(candidate.traits.generation, TraitSet.FROM_OLD_SAVE, "%s %s 的天賦來自舊進度" % [sample, id])
			check_eq(candidate.potential.aptitude, body["scouting"][id]["potential"]["aptitude"], "%s %s 的資質照存檔" % [sample, id])


## 最後一堂歌藝課的紀錄。
func _last_lesson(body: Dictionary) -> Dictionary:
	var lessons: Array = (body["ledger"] as Array).filter(func(entry: Dictionary) -> bool: return entry["stat"] == "sing")
	return lessons[-1]


func _check_rejected(body: Dictionary, label: String) -> void:
	write_bytes(store.path(ONE), SaveEnvelope.pack(10, body))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LoadResult.Status.MIGRATION_FAILED, "%s：不合法的第 10 版內容升級後通不過檢查，受保護而不載入" % label)


## 舊公式的帳本仍然逐筆核對：只記得結果的（第 7 版以前），以及整堂課只用一個階段的（第 8 版）。
func test_ledgers_written_by_older_formulas_are_still_verified() -> void:
	for sample: Array in [["schema_10_from_8_planning_mu", "staged"], ["schema_10_from_7_planning_mu", "legacy"]]:
		var original: Dictionary = SaveEnvelope.unpack(_bytes(sample[0]), 10).body
		check_eq(_last_lesson(original)["formula"], sample[1], "%s 使用舊公式" % sample[0])
		for field: String in ["ability_after", "ability_before"]:
			var body: Dictionary = original.duplicate(true)
			_last_lesson(body)[field] = float(_last_lesson(body)[field]) + 1.0
			_check_rejected(body, "%s 修改 %s" % [sample[0], field])
		var switched: Dictionary = original.duplicate(true)
		_last_lesson(switched)["formula"] = "segmented"
		_check_rejected(switched, "%s 把舊公式改成新公式" % sample[0])
	var staged: Dictionary = SaveEnvelope.unpack(_bytes("schema_10_from_8_planning_mu"), 10).body
	for change: Array in [["gain", 18.0], ["stage", 100.0], ["effect", 180.0], ["condition", 50.0], ["rest", 1.0]]:
		var body: Dictionary = staged.duplicate(true)
		_last_lesson(body)[change[0]] = change[1] if _last_lesson(body)[change[0]] != change[1] else change[1] + 1
		_check_rejected(body, "第 8 版公式修改 %s" % change[0])


## 沒有每週上限時排好的行程原樣保留，執行時才依現在的規則處理。
func test_overfull_plans_follow_the_current_rule_when_executed() -> void:
	for sample: Array in [["overfull_mu", "sing", 9], ["overfull_yuan", "act", 6]]:
		var session: GameSession = _load("schema_10_from_9_%s" % sample[0])
		if session == null:
			continue
		var planned: Dictionary[int, String] = session.state.plan.slots.duplicate()
		check_eq(session.weekly_lessons(session.state.plan)[sample[1]].x, sample[2], "%s 排定的堂數原樣保留" % sample[0])
		var history: Array = [1, 2].map(func(week: int) -> Dictionary: return session.report(week).ability_gains)
		var preview: WeekReport = session.preview(session.state.plan)
		check_eq(session.commit_week(session.state.plan), GameSession.Outcome.OK, "%s 可以執行" % sample[0])
		var report: WeekReport = session.report(3)
		check_eq(report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == sample[1]).size(), 3, "%s 只上 3 堂" % sample[0])
		var extra: Array = report.interrupted.filter(func(entry: LedgerEntry) -> bool: return entry.reason == LedgerEntry.Reason.WEEKLY_LIMIT)
		check(not extra.is_empty() and extra.all(func(entry: LedgerEntry) -> bool: return entry.expense == 0 and entry.action_id == "rest"), "%s 超額的課免費休息並列在週報" % sample[0])
		check_eq([report.cash_end, report.ability_gains], [preview.cash_end, preview.ability_gains], "%s 預覽等於結算" % sample[0])
		check_eq(session.state.plan.slots, planned, "%s 執行後仍看得到原本的安排" % sample[0])
		check_eq([1, 2].map(func(week: int) -> Dictionary: return session.report(week).ability_gains), history, "%s 過去的週報不變" % sample[0])


## 由舊進度接著訓練：已經取得的成長、歷史帳本與個人上限不變，之後的課程使用現在的公式。
func test_training_continues_from_old_progress() -> void:
	var early: GameSession = _load("schema_10_from_5_planning")
	if early:
		var before: int = early.state.artist.abilities["act"]
		check_eq([early.state.artist.id, before], ["yuan", 344], "已取得的成長")
		var gained: int = early.preview(early.state.plan).ability_gains["act"]
		check(gained > 24, "排好的課程仍然有效，而且受天賦影響")
		early.commit_week(early.state.plan)
		check_eq(early.state.artist.abilities["act"], 344 + gained, "接著成長")
		check_eq([early.state.candidates["mu"].potential.caps["act"], early.state.candidates["yuan"].potential.caps["sing"]], [500, 500], "原本的個人上限不變")
	var staged: GameSession = _load("schema_10_from_6_planning_yuan")
	if staged:
		var before: int = staged.state.artist.abilities["act"]
		staged.commit_week(staged.state.plan)
		var total: int = 0
		for entry: LedgerEntry in staged.state.ledger[staged.state.week]:
			if entry.stat == "act":
				check(entry.effect >= 125, "沉浸式演技生效")
				total += 12 * 75 * entry.effect * 100
		@warning_ignore("integer_division")
		check_eq([staged.state.artist.abilities["act"], staged.state.artist.rests["act"]], [before + total / 1000000, total % 1000000], "由零頭 0 開始累積")
		check_eq(staged.state.ledger.size(), 4, "先前的三週都還在")
	var carried: GameSession = _load("schema_10_from_7_planning_mu")
	if carried:
		check_eq([carried.state.artist.abilities["sing"], carried.state.artist.rests["sing"]], [433, 160000], "433.16")
		carried.commit_week(carried.state.plan)
		var total: int = 433160000
		for entry: LedgerEntry in carried.state.ledger[3]:
			if entry.stat == "sing":
				check_eq([entry.formula, entry.stage], [LedgerEntry.Formula.SEGMENTED, 75], "新的課程使用現在的公式")
				total += 12 * 75 * entry.effect * 100
		@warning_ignore("integer_division")
		check_eq([carried.state.artist.abilities["sing"], carried.state.artist.rests["sing"]], [total / 1000000, total % 1000000], "沒有遺失零頭")
		check_eq(store.save(TWO, carried).status, SAVED, "新舊公式並存的帳本")
		check_same(store.load_slot(TWO, catalog()).session, carried, "再次讀取")


## 已經到達上限時，排好的課程改為免費休息。
func test_capped_ability_from_old_progress_stops_paying() -> void:
	var session: GameSession = _load("schema_10_from_7_capped")
	if session == null:
		return
	var before: int = session.state.artist.abilities["sing"]
	check_eq(before, session.state.candidates["mu"].potential.caps["sing"], "已經到達上限")
	session.commit_week(session.state.plan)
	var stopped: Array = session.report(2).interrupted
	check_eq(stopped.map(func(entry: LedgerEntry) -> Array: return [entry.reason, entry.expense]), [[LedgerEntry.Reason.CAPPED, 0], [LedgerEntry.Reason.CAPPED, 0]], "兩堂課都不收費")
	check_eq(session.state.artist.abilities["sing"], before, "能力不變")


## 不合法的零頭一律不載入：藝人與帳本、課程與其他行程、只改一邊或兩邊同時改。
func test_illegal_rests_in_old_progress_are_not_loaded() -> void:
	var original: Dictionary = SaveEnvelope.unpack(_bytes("schema_10_from_7_planning_mu"), 10).body
	for rest: Variant in [-1, -0.5, 0.5, 1000000, 1e18, "16", null, true, [], {}]:
		for place: int in 4:
			var body: Dictionary = original.duplicate(true)
			if place in [0, 2]:
				body["roster"][0]["rests"]["sing"] = rest
			if place in [1, 2]:
				_last_lesson(body)["rest"] = rest
			if place == 3:
				body["ledger"][0]["rest"] = rest
			write_bytes(store.path(ONE), SaveEnvelope.pack(10, body))
			check(store.load_slot(ONE, catalog()).session == null, "零頭 %s，%s" % [rest, ["藝人", "帳本", "兩邊同時", "不是課程"][place]])


## 規則改動後，由舊進度而來的樣本同樣受到保護。
func test_samples_from_old_progress_are_protected_when_rules_change() -> void:
	for sample: String in ["schema_10_from_1_planning", "schema_10_from_4_open", "schema_10_from_8_mixed"]:
		write_bytes(store.path(ONE), _bytes(sample))
		var before: PackedByteArray = read_bytes(store.path(ONE))
		check_eq(store.load_slot(ONE, catalog(70000)).status, LOADED, "%s：開局現金改變不影響既有的存檔" % sample)
		check_eq(store.load_slot(ONE, other_rules()).status, LoadResult.Status.MIGRATION_FAILED, "%s：新增固定人物後受保護" % sample)
		check_eq(store.save(ONE, new_session(other_rules())).status, SaveResult.Status.PROTECTED, "%s：拒絕覆寫" % sample)
		check(read_bytes(store.path(ONE)) == before, "%s：原檔不變" % sample)
