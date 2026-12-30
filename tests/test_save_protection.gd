extends SaveTestCase
## 校驗碼正確、但目前的規則讀不出來的存檔必須受到保護：不當成損壞、不改用較舊的備份、不被後續的存檔移動或覆寫。
## 驗收條件見 docs/P1-DELIVERY-PLAN.md 的「SAVE-001 的驗收條件」。

const SAMPLES: String = "res://tests/fixtures/saves/schema_10_%s.json"
## 凍結的第 10 版樣本與讀取後應有的階段。只保存原始輸入，預期結果由這裡指定。
const FROZEN: Dictionary[String, GameState.Phase] = {
	"scouting": GameState.Phase.SCOUTING,
	"talks_mu": GameState.Phase.SCOUTING,
	"ready_mu_60": GameState.Phase.SCOUTING,
	"rival_known_mu": GameState.Phase.PLANNING,
	"signed_mu": GameState.Phase.PLANNING,
	"signed_yuan": GameState.Phase.PLANNING,
	"planning_mu": GameState.Phase.PLANNING,
	"planning_yuan": GameState.Phase.PLANNING,
	"report_mu": GameState.Phase.REPORT,
	"finished_mu": GameState.Phase.FINISHED,
	"finished_yuan": GameState.Phase.FINISHED,
	"debt_mu": GameState.Phase.PLANNING,
	"bankrupt_mu": GameState.Phase.FINISHED,
}
const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const GARBAGE: String = "{\"schema\":10,\"checksum\":\"壞掉"


func _sample(sample: String) -> PackedByteArray:
	return read_bytes(SAMPLES % sample)


## 存入一局遊戲後的檔案內容。
func _bytes_of(session: GameSession) -> PackedByteArray:
	var scratch: SaveStore = SaveStore.new(directory.path_join("scratch"))
	check_eq(scratch.save(AUTO, session).status, SAVED, "準備存檔")
	var bytes: PackedByteArray = read_bytes(scratch.path(AUTO))
	scratch.delete(AUTO)
	DirAccess.remove_absolute(directory.path_join("scratch"))
	return bytes


## 把槽內換成指定的檔案，其餘清空。
func _arrange(files: Dictionary[String, PackedByteArray], slot: SaveStore.Slot = ONE) -> void:
	for file: String in DirAccess.get_files_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray():
		DirAccess.remove_absolute(directory.path_join(file))
	for suffix: String in files:
		write_bytes(store.path(slot, suffix), files[suffix])


## 槽內每個檔案的內容，用來確認沒有任何檔案被移動、改名或覆寫。
func _snapshot() -> Dictionary[String, PackedByteArray]:
	var result: Dictionary[String, PackedByteArray] = {}
	for file: String in DirAccess.get_files_at(directory):
		result[file] = read_bytes(directory.path_join(file))
	return result


## 改動內容後重新計算校驗碼，等於「校驗碼正確但內容不合法」。
func _tampered(bytes: PackedByteArray, change: Callable) -> PackedByteArray:
	var body: Dictionary = SaveEnvelope.unpack(bytes, SaveMigrations.CURRENT_SCHEMA).body
	change.call(body)
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)


func _six_shifts_planned() -> GameSession:
	var session: GameSession = new_session()
	for slot: int in [0, 3, 6, 9, 12, 15]:
		session.set_slot(slot, "shift")
	return session


func _with_shift_limit(limit: int) -> Catalog:
	var content: Catalog = catalog()
	content.actions["shift"].weekly_limit = limit
	return content


func _with_third_person() -> Catalog:
	return other_rules()


## 受保護：不是損壞、不可載入、存檔被拒絕，而且槽內的檔案完全不變。
func _check_protected(content: Catalog, label: String, slot: SaveStore.Slot = ONE) -> void:
	var before: Dictionary[String, PackedByteArray] = _snapshot()
	var result: LoadResult = store.load_slot(slot, content)
	check(result.status != LoadResult.Status.DAMAGED, "%s：不可判為損壞" % label)
	check(result.status in SaveStore.PROTECTED, "%s：必須受保護，實際 %s" % [label, LoadResult.Status.find_key(result.status)])
	check(result.session == null, "%s：不可載入" % label)
	check_eq(store.save(slot, new_session(content)).status, SaveResult.Status.PROTECTED, "%s：拒絕存檔" % label)
	check(_snapshot() == before, "%s：槽內的檔案沒有被移動、改名或覆寫，現有 %s" % [label, DirAccess.get_files_at(directory)])


func test_frozen_samples_load_with_unmodified_data() -> void:
	for sample: String in FROZEN:
		_arrange({"": _sample(sample)})
		var result: LoadResult = store.load_slot(ONE, catalog())
		check_eq(result.status, LOADED, "%s：%s" % [sample, "；".join(result.errors)])
		if result.session:
			check_eq(result.session.state.phase, FROZEN[sample], "%s 的階段" % sample)
			check_eq(result.schema, 10, "%s 的格式版本" % sample)


func test_frozen_samples_are_written_back_unchanged() -> void:
	# 讀取後再存一次，除了存檔時間以外內容相同，代表樣本的每個欄位都被讀到。
	for sample: String in FROZEN:
		_arrange({"": _sample(sample)})
		var loaded: LoadResult = store.load_slot(ONE, catalog())
		if loaded.session == null:
			check(false, "%s 讀不出來" % sample)
			continue
		var original: Dictionary = SaveEnvelope.unpack(_sample(sample), 10).body
		var again: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(loaded.session, loaded.saved_at, loaded.game_version)))
		check_eq(again.get("frame"), {"starting_cash": 60000.0, "final_week": 4.0, "debt_grace_weeks": 1.0}, "%s：升級時補上第 10 版的前提" % sample)
		again.erase("frame")
		check(again == original, "%s：讀取後再寫出，除了新增的 frame 以外內容相同" % sample)


## SAVE-005C 之前，這份存檔會受保護而讀不出來。還沒執行的行程不符合新的上限不是存檔的錯誤。
func test_lower_shift_limit_no_longer_protects_a_plan_that_exceeds_it() -> void:
	var bytes: PackedByteArray = _bytes_of(_six_shifts_planned())
	_arrange({"": bytes})
	check_eq(store.load_slot(ONE, catalog()).status, LOADED, "規則改動之前可以讀取")
	var found: LoadResult = store.load_slot(ONE, _with_shift_limit(5))
	check_eq(found.status, LOADED, "打工上限由 6 改為 5 之後仍然可以讀取")
	check(read_bytes(store.path(ONE)) == bytes, "讀取不改寫檔案")
	if found.session:
		check_eq(found.session.current_plan().slots.size(), 6, "六格打工原樣保留")
		check_eq(found.session.check_plan(found.session.current_plan()), GameSession.Outcome.WEEKLY_LIMIT, "修正前不能結算")


func test_changed_shift_limit_still_loads_a_plan_within_it() -> void:
	var session: GameSession = new_session()
	for slot: int in [0, 3, 6]:
		session.set_slot(slot, "shift")
	_arrange({"": _bytes_of(session)})
	var result: LoadResult = store.load_slot(ONE, _with_shift_limit(5))
	check_eq(result.status, LOADED, "沒有超過新上限的行程仍然合法")
	check_same(result.session, session, "內容相同")


## 第 11 版起，開局現金、最後一週與負債寬限屬於每一局自己的前提。資料改變後，既有的存檔照原本的前提讀取。
func test_changed_starting_cash_no_longer_affects_existing_saves() -> void:
	for sample: String in ["scouting", "planning_mu", "finished_mu"]:
		_arrange({"": _sample(sample)})
		var result: LoadResult = store.load_slot(ONE, catalog(70000))
		check_eq(result.status, LOADED, "開局現金改變，%s：%s" % [sample, "；".join(result.errors)])
		check_eq(result.session.state.frame.starting_cash if result.session else 0, 60000, "%s 維持原本的開局現金" % sample)


func test_changed_final_week_no_longer_affects_existing_saves() -> void:
	_arrange({"": _sample("finished_mu")})
	var finished: LoadResult = store.load_slot(ONE, catalog(60000, 52))
	check_eq(finished.status, LOADED, "延長週數，已結束的存檔：%s" % "；".join(finished.errors))
	check_eq(finished.session.state.phase if finished.session else -1, GameState.Phase.FINISHED, "仍然是結束")
	var third_week: GameSession = session_at(3)
	_arrange({"": _bytes_of(third_week)})
	var shorter: LoadResult = store.load_slot(ONE, catalog(60000, 2))
	check_eq(shorter.status, LOADED, "縮短週數，週次超過新的期限：%s" % "；".join(shorter.errors))
	check_same(shorter.session, third_week, "內容相同")


func test_longer_final_week_does_not_extend_a_save_in_progress() -> void:
	var session: GameSession = session_at(2)
	_arrange({"": _bytes_of(session)})
	var result: LoadResult = store.load_slot(ONE, catalog(60000, 52))
	check_eq(result.status, LOADED, "正常讀取")
	check_eq(result.session.state.frame.final_week if result.session else 0, 4, "這一局仍然是四週")
	while result.session.state.phase != GameState.Phase.FINISHED and result.session.state.week < 10:
		result.session.commit_week(result.session.state.plan)
		result.session.close_report()
	check_eq(result.session.state.week, 4, "在第 4 週結束，不會悄悄延長")


func test_third_fixed_person_without_a_new_schema_is_protected() -> void:
	for sample: String in ["scouting", "signed_mu"]:
		_arrange({"": _sample(sample)})
		_check_protected(_with_third_person(), "新增第三位固定人物，%s" % sample)


func test_valid_checksum_with_illegal_content_is_protected_and_never_loads() -> void:
	var changes: Dictionary[String, Callable] = {
		"現金與帳本不符": func(body: Dictionary) -> void: body["cash"] = int(body["cash"]) + 1000,
		"能力超過上限": func(body: Dictionary) -> void: body["roster"][0]["sing"] = 1001,
		"缺少欄位": func(body: Dictionary) -> void: body.erase("plan"),
		"未知欄位": func(body: Dictionary) -> void: body["extra"] = 1,
	}
	for label: String in changes:
		_arrange({"": _tampered(_sample("planning_mu"), changes[label])})
		_check_protected(catalog(), label)
	# 校驗碼正確但不是 JSON：檔案就是這樣寫入的，不是寫到一半。
	var rest: PackedByteArray = "不是 JSON".to_utf8_buffer()
	_arrange({"": ("{\"schema\":10,\"checksum\":\"%s\"," % SaveEnvelope._checksum(10, rest)).to_ascii_buffer() + rest})
	_check_protected(catalog(), "校驗碼正確但不是 JSON")
	_arrange({"": SaveEnvelope.pack(10, {}).slice(0, -1) + "]".to_utf8_buffer()})
	check(store.load_slot(ONE, catalog()).status == LoadResult.Status.DAMAGED, "校驗碼不符仍然是損壞")


func test_bad_checksum_still_falls_back_to_the_backup() -> void:
	_arrange({"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: _sample("planning_mu")})
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LoadResult.Status.RECOVERED, "校驗碼不符時改用備份")
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "損壞的主檔可以被新存檔取代")
	check_eq(store.load_slot(ONE, catalog()).session.state.week, 3, "新進度")


func test_protected_main_does_not_fall_back_to_a_readable_backup() -> void:
	var content: Catalog = other_rules()
	var readable: PackedByteArray = _bytes_of(session_at(2, content))
	_arrange({"": _sample("planning_mu"), SaveStore.BACKUP: readable})
	_check_protected(content, "主檔受保護、備份可讀")


func test_bad_main_with_protected_backup_is_protected() -> void:
	_arrange({"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: _sample("planning_mu")})
	_check_protected(other_rules(), "主檔校驗碼不符、備份受保護")


func test_protected_files_survive_every_later_save() -> void:
	var service: GameService = GameService.new(other_rules(), store)
	_arrange({"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu")}, AUTO)
	var before: Dictionary[String, PackedByteArray] = _snapshot()
	service.start_new_game(7)
	Scout.sign(service.session, "mu")
	for week: int in 2:
		service.session.commit_week(service.session.state.plan)
		service.session.close_report()
	check_eq(service.autosave().status, SaveResult.Status.PROTECTED, "自動存檔回報無法寫入")
	check_eq(service.save_game(AUTO).status, SaveResult.Status.PROTECTED, "手動存檔也不寫入")
	var after: Dictionary[String, PackedByteArray] = _snapshot()
	for file: String in before:
		check(after.get(file) == before[file], "%s 的位元組不變" % file)
	check(not after.has(SaveStore.FILE_NAMES[AUTO] + SaveStore.DAMAGED), "沒有被移到 .damaged")


func test_readable_main_keeps_a_protected_backup_before_saving() -> void:
	var content: Catalog = other_rules()
	# 目前格式、但這套規則讀不出來的備份。
	var backup: PackedByteArray = _bytes_of(session_at(1))
	_arrange({"": _bytes_of(session_at(2, content)), SaveStore.BACKUP: backup})
	check_eq(SaveStore.new(directory).load_backup(ONE, content).status, LoadResult.Status.EMPTY, "備份讀不出來")
	check_eq(store.load_slot(ONE, content).status, LOADED, "主檔正常讀取")
	check_eq(store.save(ONE, session_at(3, content)).status, SAVED, "可以存檔")
	check_eq(store.load_slot(ONE, content).session.state.week, 3, "新進度")
	check(_only(_kept(SaveStore.BACKUP), backup), "受保護的備份先封存，逐位元相同")


func test_protected_backup_that_cannot_be_kept_blocks_the_save() -> void:
	var content: Catalog = other_rules()
	var backup: PackedByteArray = _bytes_of(session_at(1))
	# ERROR 只讓一步失敗、之後照常：封存寫不進去時，接下來的移除若照做，備份就沒了。CRASH 則是從那一步起全部中斷。
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.ERROR, FaultyFiles.Mode.SILENT, FaultyFiles.Mode.CRASH]:
		var reached_the_end: bool = false
		for fail_at: int in range(1, 40):
			_arrange({"": _bytes_of(session_at(2, content)), SaveStore.BACKUP: backup})
			var files: FaultyFiles = FaultyFiles.new(mode, fail_at)
			var result: SaveResult = SaveStore.new(directory, files).save(ONE, session_at(3, content))
			if not files.was_triggered():
				check(fail_at > 6, "確實在封存途中注入過錯誤")
				reached_the_end = true
				break
			var label: String = "%s 第 %d 步" % [FaultyFiles.Mode.find_key(mode), fail_at]
			check(read_bytes(store.path(ONE, SaveStore.BACKUP)) == backup or _kept(SaveStore.BACKUP).has(backup), "%s：備份仍在原位或已完整封存" % label)
			var found: LoadResult = store.load_slot(ONE, content)
			# 新檔已經完整寫入時，讀到的是新進度，與一般存檔中斷的結果相同。
			check(found.session != null and found.session.state.week in [2, 3], "%s：讀得到原本或新的進度" % label)
			if result.status == SAVED:
				check_eq(found.session.state.week if found.session else 0, 3, "%s：回報成功時新進度確實寫入" % label)
		check(reached_the_end, "%s：走到不出錯的那一次" % FaultyFiles.Mode.find_key(mode))


func test_archive_keeps_exact_copies_then_clears_the_slot() -> void:
	var files: Dictionary[String, PackedByteArray] = {"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu")}
	_arrange(files)
	var result: SaveStore.ArchiveResult = store.archive(ONE)
	check_eq(result.error, OK, "封存")
	check_eq(result.files.size(), 2, "每個檔案各一份")
	for suffix: String in files:
		check(_only(_kept(suffix), files[suffix]), "「%s」的副本逐位元相同" % suffix)
	check_eq(store.load_slot(ONE, other_rules()).status, LoadResult.Status.EMPTY, "原槽清空")
	check_eq(store.save(ONE, new_session()).status, SAVED, "可以再使用")
	check_eq(store.delete(ONE), OK, "刪除存檔槽")
	check_eq(_kept("").size(), 1, "刪除存檔槽不移除封存副本")


func test_archive_never_replaces_another_archived_copy() -> void:
	_arrange({"": _sample("planning_mu")})
	check_eq(store.archive(ONE).error, OK, "第一份")
	_arrange_keeping_archives({"": _sample("finished_mu")})
	check_eq(store.archive(ONE).error, OK, "第二份")
	_arrange_keeping_archives({"": _sample("planning_mu")})
	check_eq(store.archive(ONE).error, OK, "相同內容再封存一次")
	var kept: Array[PackedByteArray] = _kept("")
	check_eq(kept.size(), 2, "不同內容各一份，相同內容只有一份")
	check(kept.has(_sample("planning_mu")) and kept.has(_sample("finished_mu")), "兩份都完整")


func test_archive_failure_leaves_the_slot_untouched() -> void:
	var files: Dictionary[String, PackedByteArray] = {"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu")}
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.ERROR, FaultyFiles.Mode.SILENT]:
		# 前六次操作都在封存階段：每個檔案讀取、確認不存在後寫入、重讀。
		for fail_at: int in range(1, 7):
			_arrange(files)
			var faulty: FaultyFiles = FaultyFiles.new(mode, fail_at)
			var result: SaveStore.ArchiveResult = SaveStore.new(directory, faulty).archive(ONE)
			var label: String = "%s 第 %d 步" % [FaultyFiles.Mode.find_key(mode), fail_at]
			check(faulty.was_triggered(), "%s：有注入錯誤" % label)
			check(result.error != OK, "%s：回報失敗" % label)
			for suffix: String in files:
				check(read_bytes(store.path(ONE, suffix)) == files[suffix], "%s：「%s」不變" % [label, suffix])
			for kept: PackedByteArray in _kept("") + _kept(SaveStore.BACKUP):
				check(files.values().has(kept), "%s：沒有留下寫壞的副本" % label)


func test_archive_interrupted_at_any_step_loses_nothing() -> void:
	var files: Dictionary[String, PackedByteArray] = {"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu"), SaveStore.DAMAGED: GARBAGE.to_utf8_buffer()}
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.CRASH, FaultyFiles.Mode.TORN_CRASH, FaultyFiles.Mode.ERROR, FaultyFiles.Mode.ERROR_TWICE]:
		for fail_at: int in range(1, 60):
			_arrange(files)
			var faulty: FaultyFiles = FaultyFiles.new(mode, fail_at)
			SaveStore.new(directory, faulty).archive(ONE)
			if not faulty.was_triggered():
				check(fail_at > 9, "%s：封存與清除的每一步都中斷過" % FaultyFiles.Mode.find_key(mode))
				break
			var label: String = "%s 第 %d 步" % [FaultyFiles.Mode.find_key(mode), fail_at]
			check(not faulty.overwrote_by_rename, "%s：沒有覆蓋任何檔案" % label)
			for suffix: String in files:
				check(read_bytes(store.path(ONE, suffix)) == files[suffix] or _kept(suffix).has(files[suffix]), "%s：「%s」的原檔或完整副本至少有一份" % [label, suffix])
			# 重新啟動後再做一次就能完成，沒寫完的副本不會擋住。
			check_eq(store.archive(ONE).error, OK, "%s：之後可以完成" % label)
			for suffix: String in files:
				check(_kept(suffix).has(files[suffix]), "%s：完成後「%s」有完整副本" % [label, suffix])
			check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.EMPTY, "%s：完成後原槽清空" % label)


func test_backup_of_a_protected_slot_loads_only_on_request() -> void:
	var content: Catalog = other_rules()
	var readable: PackedByteArray = _bytes_of(session_at(2, content))
	_arrange({"": _sample("planning_mu"), SaveStore.BACKUP: readable})
	var before: Dictionary[String, PackedByteArray] = _snapshot()
	var result: LoadResult = store.load_backup(ONE, content)
	check_eq(result.status, LoadResult.Status.RECOVERED, "明確要求時讀到備份")
	check_eq(result.session.state.week if result.session else 0, 2, "備份的進度")
	check(_snapshot() == before, "讀取備份不改動任何檔案")
	check_eq(store.save(ONE, result.session).status, SaveResult.Status.PROTECTED, "槽仍然受保護")
	_arrange({"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu")})
	check(store.load_backup(ONE, content).session == null, "備份也讀不出來時沒有進度")


func test_automatic_clearing_keeps_protected_files() -> void:
	var content: Catalog = other_rules()
	var protected_backup: PackedByteArray = _sample("scouting")
	_arrange({"": _bytes_of(Baseline.new_game(content, 42)), SaveStore.BACKUP: protected_backup}, EXPLORE)
	check_eq(store.clear(EXPLORE, content), OK, "遊戲自動清除探索槽")
	check(_only(_kept(SaveStore.BACKUP, EXPLORE), protected_backup), "受保護的檔案先封存")
	_arrange({"": _bytes_of(Baseline.new_game(content, 42)), SaveStore.BACKUP: protected_backup}, EXPLORE)
	var faulty: FaultyFiles = FaultyFiles.new(FaultyFiles.Mode.CRASH, 5)
	check(SaveStore.new(directory, faulty).clear(EXPLORE, content) != OK, "封存不了就不清除")
	check(read_bytes(store.path(EXPLORE, SaveStore.BACKUP)) == protected_backup, "原檔仍在")


func _only(kept: Array[PackedByteArray], bytes: PackedByteArray) -> bool:
	return kept.size() == 1 and kept[0] == bytes


## 以下為審查 ISSUE-001：既有的封存副本不可因為讀不到或內容不同而被移除或覆寫。

func _sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


## 內容為 bytes 的檔案，第一個會使用的封存檔名。
func _kept_name(bytes: PackedByteArray, suffix: String = "") -> String:
	return SaveStore.FILE_NAMES[ONE] + suffix + SaveStore.KEPT + _sha256(bytes)


func test_unreadable_archived_copy_is_never_removed_or_rewritten() -> void:
	var original: PackedByteArray = _sample("planning_mu")
	_arrange({"": original})
	write_bytes(directory.path_join(_kept_name(original)), original)
	var files: PickyFiles = PickyFiles.new()
	files.unreadable.append(_kept_name(original))
	var result: SaveStore.ArchiveResult = SaveStore.new(directory, files).archive(ONE)
	check(result.error != OK, "讀不到既有的副本時安全失敗")
	check(not _kept_name(original) in files.removed, "沒有移除既有的副本")
	check(not _kept_name(original) in files.written, "沒有覆寫既有的副本")
	check(read_bytes(directory.path_join(_kept_name(original))) == original, "既有的副本完整保留")
	check(read_bytes(store.path(ONE)) == original, "原始槽完整保留")
	check_eq(store.archive(ONE).error, OK, "之後讀得到時可以完成")
	check(_only(_kept(""), original), "相同內容仍然只有一份")


func test_archived_copy_with_different_content_is_kept_and_another_name_is_used() -> void:
	var original: PackedByteArray = _sample("planning_mu")
	var other: PackedByteArray = _sample("finished_mu")
	_arrange({"": original})
	write_bytes(directory.path_join(_kept_name(original)), other)
	var files: PickyFiles = PickyFiles.new()
	var result: SaveStore.ArchiveResult = SaveStore.new(directory, files).archive(ONE)
	check_eq(result.error, OK, "改用另一個名稱")
	check(not _kept_name(original) in files.removed and not _kept_name(original) in files.written, "同名而內容不同的檔案沒有被碰過")
	check(read_bytes(directory.path_join(_kept_name(original))) == other, "它的內容不變")
	check(_kept("").has(original), "原檔有完整的副本")
	check_eq(result.files.size(), 1, "回報一份副本")
	if result.files.size() == 1:
		check(result.files[0] != _kept_name(original), "回報的是實際使用的名稱")
		check(read_bytes(directory.path_join(result.files[0])) == original, "回報的檔案就是完整的副本")


func test_unfinished_copy_from_an_interrupted_archive_does_not_block_the_next_one() -> void:
	var original: PackedByteArray = _sample("planning_mu")
	var torn: PackedByteArray = original.slice(0, original.size() / 2)
	_arrange({"": original})
	write_bytes(directory.path_join(_kept_name(original)), torn)
	for round: int in 2:
		check_eq(store.archive(ONE).error, OK, "第 %d 次封存" % (round + 1))
		check(read_bytes(directory.path_join(_kept_name(original))) == torn, "沒寫完的副本原樣保留")
		check_eq(_kept("").count(original), 1, "完整的副本只有一份，重複封存不會越來越多")
		write_bytes(store.path(ONE), original)


func test_new_copy_must_read_back_without_error() -> void:
	var original: PackedByteArray = _sample("planning_mu")
	_arrange({"": original})
	var files: PickyFiles = PickyFiles.new()
	# 重讀回報錯誤，內容卻正確。只比對內容就會當成成功，然後清除原始槽。
	files.read_errors.append(_kept_name(original))
	var result: SaveStore.ArchiveResult = SaveStore.new(directory, files).archive(ONE)
	check(result.error != OK, "重讀有錯誤就不算封存成功")
	check(read_bytes(store.path(ONE)) == original, "原始槽完整保留")


## 以下為審查 ISSUE-002：封存完成但清除失敗時，必須與「沒有封存」分開。

func test_archive_reports_when_copies_are_safe_but_the_slot_is_not_cleared() -> void:
	var slot_files: Dictionary[String, PackedByteArray] = {"": _sample("planning_mu"), SaveStore.BACKUP: _sample("signed_mu"), SaveStore.DAMAGED: GARBAGE.to_utf8_buffer()}
	# 清除的順序是備份、損壞檔、主檔。
	for stuck: String in [SaveStore.BACKUP, SaveStore.DAMAGED, ""]:
		_arrange(slot_files)
		var files: PickyFiles = PickyFiles.new()
		files.unremovable.append(SaveStore.FILE_NAMES[ONE] + stuck)
		var result: SaveStore.ArchiveResult = SaveStore.new(directory, files).archive(ONE)
		var label: String = "「%s」移除失敗" % stuck
		check_eq(result.outcome, SaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED, "%s：封存完成、清除未完成" % label)
		check_eq(result.files.size(), 3, "%s：回報三份副本" % label)
		for suffix: String in slot_files:
			check(_kept(suffix).has(slot_files[suffix]), "%s：「%s」有完整的副本" % [label, suffix])
		check(read_bytes(store.path(ONE, stuck)) == slot_files[stuck], "%s：移除不了的檔案原樣留著" % label)
		var again: SaveStore.ArchiveResult = store.archive(ONE)
		check_eq(again.outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "%s：再試一次可以完成" % label)
		check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.EMPTY, "%s：完成後原槽清空" % label)
		for suffix: String in slot_files:
			check_eq(_kept(suffix).count(slot_files[suffix]), 1, "%s：重試不會多出副本" % label)


func test_archive_outcome_tells_not_kept_from_cleared() -> void:
	_arrange({"": _sample("planning_mu")})
	var files: PickyFiles = PickyFiles.new()
	files.read_errors.append(_kept_name(_sample("planning_mu")))
	check_eq(SaveStore.new(directory, files).archive(ONE).outcome, SaveStore.ArchiveResult.Outcome.NOT_KEPT, "封存沒有完成")
	check_eq(store.archive(ONE).outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "封存並清除")


## 某個檔案的封存副本內容。
func _kept(suffix: String, slot: SaveStore.Slot = ONE) -> Array[PackedByteArray]:
	var result: Array[PackedByteArray] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.begins_with(SaveStore.FILE_NAMES[slot] + suffix + SaveStore.KEPT):
			result.append(read_bytes(directory.path_join(file)))
	return result


func _arrange_keeping_archives(files: Dictionary[String, PackedByteArray]) -> void:
	for suffix: String in files:
		write_bytes(store.path(ONE, suffix), files[suffix])
