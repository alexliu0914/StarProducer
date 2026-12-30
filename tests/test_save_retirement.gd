extends SaveTestCase
## 第 1 到 9 版的存檔不再升級。它們必須被辨識為不再支援的舊版，受到保護，不可當成損壞、不可被覆寫或刪除。
## retired/schema_N.json 是各版本當時由正式程式寫出的真實存檔，各保留一份。

const RETIRED: String = "res://tests/fixtures/saves/retired/schema_%d.json"
const SAMPLE: String = "res://tests/fixtures/saves/schema_10_planning_mu.json"
const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const PROTECTED: SaveResult.Status = SaveResult.Status.PROTECTED
const GARBAGE: String = "{\"schema\":3,\"checksum\":\"壞掉"


func _retired(version: int) -> PackedByteArray:
	return read_bytes(RETIRED % version)


func _arrange(files: Dictionary[String, PackedByteArray], slot: SaveStore.Slot = ONE) -> void:
	for file: String in DirAccess.get_files_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray():
		DirAccess.remove_absolute(directory.path_join(file))
	for suffix: String in files:
		write_bytes(store.path(slot, suffix), files[suffix])


func _snapshot() -> Dictionary[String, PackedByteArray]:
	var result: Dictionary[String, PackedByteArray] = {}
	for file: String in DirAccess.get_files_at(directory):
		result[file] = read_bytes(directory.path_join(file))
	return result


func _kept(suffix: String, slot: SaveStore.Slot = ONE) -> Array[PackedByteArray]:
	var result: Array[PackedByteArray] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.begins_with(SaveStore.FILE_NAMES[slot] + suffix + SaveStore.KEPT):
			result.append(read_bytes(directory.path_join(file)))
	return result


func _status(result: LoadResult) -> String:
	return LoadResult.Status.find_key(result.status)


## 不再支援的舊版：不升級、不載入、不是損壞、受保護，而且槽內的檔案完全不變。
func _check_retired(label: String, slot: SaveStore.Slot = ONE) -> void:
	var before: Dictionary[String, PackedByteArray] = _snapshot()
	var result: LoadResult = store.load_slot(slot, catalog())
	check_eq(_status(result), "RETIRED_SCHEMA", "%s：辨識為不再支援的舊版" % label)
	check(result.session == null, "%s：不升級也不載入" % label)
	check(result.status in SaveStore.PROTECTED, "%s：受保護" % label)
	check_eq(store.save(slot, new_session()).status, PROTECTED, "%s：拒絕存檔" % label)
	check(_snapshot() == before, "%s：槽內的檔案沒有被移動、改名或覆寫，現有 %s" % [label, DirAccess.get_files_at(directory)])


func test_migration_chain_starts_at_the_current_schema() -> void:
	check_eq(SaveMigrations.CURRENT_SCHEMA, 11, "目前的格式")
	check_eq(SaveMigrations.released_steps().keys(), [10], "只有第 10 版到第 11 版一步")
	for version: int in range(0, 10):
		check(not SaveMigrations.new().can_upgrade(version), "第 %d 版沒有升級路徑" % version)
	check(SaveMigrations.new().can_upgrade(10), "第 10 版可以升級")
	check(SaveMigrations.new().can_upgrade(11), "目前的格式不需要升級")


func test_real_saves_of_every_retired_version_are_protected_not_upgraded() -> void:
	for version: int in range(1, 10):
		_arrange({"": _retired(version)})
		check_eq(SaveEnvelope.unpack(_retired(version), 10).schema, version, "樣本確實是第 %d 版" % version)
		_check_retired("第 %d 版" % version)
		check(store.load_slot(ONE, catalog()).errors[0].contains("第 %d 版" % version), "第 %d 版：說明是哪一版" % version)


## 版本一旦低於支援的範圍就不再解讀內容，因此任何內容都一樣。
func test_any_content_below_the_supported_schema_is_retired() -> void:
	for version: int in range(0, 10):
		for body: Dictionary in [{}, {"anything": [1, 2]}, SaveEnvelope.unpack(read_bytes(SAMPLE), 10).body]:
			_arrange({"": SaveEnvelope.pack(version, body)})
			check_eq(_status(store.load_slot(ONE, catalog())), "RETIRED_SCHEMA", "第 %d 版，內容 %d 個欄位" % [version, body.size()])


func test_other_problems_are_still_told_apart() -> void:
	var body: Dictionary = SaveEnvelope.unpack(read_bytes(SAMPLE), 10).body
	_arrange({"": read_bytes(SAMPLE)})
	check_eq(_status(store.load_slot(ONE, catalog())), "LOADED", "第 10 版正常讀取")
	for newer: int in [12, 13, 99]:
		_arrange({"": SaveEnvelope.pack(newer, body)})
		check_eq(_status(store.load_slot(ONE, catalog())), "NEWER_SCHEMA", "較新的第 %d 版" % newer)
	body["cash"] = int(body["cash"]) + 1
	_arrange({"": SaveEnvelope.pack(10, body)})
	check_eq(_status(store.load_slot(ONE, catalog())), "MIGRATION_FAILED", "第 10 版內容不合法，升級後通不過檢查")
	body["frame"] = SaveMigrations.SCHEMA_10_FRAME.duplicate()
	_arrange({"": SaveEnvelope.pack(11, body)})
	check_eq(_status(store.load_slot(ONE, catalog())), "REJECTED", "第 11 版內容不合法")
	var files: PickyFiles = PickyFiles.new()
	files.unreadable.append(SaveStore.FILE_NAMES[ONE])
	_arrange({"": _retired(4)})
	check_eq(_status(SaveStore.new(directory, files).load_slot(ONE, catalog())), "UNREADABLE", "讀不到")
	_arrange({})
	check_eq(_status(store.load_slot(ONE, catalog())), "EMPTY", "沒有存檔")


func test_retired_save_with_a_bad_checksum_is_damaged_and_falls_back() -> void:
	for version: int in range(1, 10):
		var torn: PackedByteArray = _retired(version)
		torn[torn.size() - 5] = torn[torn.size() - 5] ^ 1
		_arrange({"": torn})
		check_eq(_status(store.load_slot(ONE, catalog())), "DAMAGED", "第 %d 版校驗碼不符就是損壞" % version)
	_arrange({"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: read_bytes(SAMPLE)})
	check_eq(_status(store.load_slot(ONE, catalog())), "RECOVERED", "損壞的舊版主檔改用可讀的備份")


func test_illegal_schema_fields_are_damaged_not_retired() -> void:
	var good: String = read_bytes(SAMPLE).get_string_from_utf8()
	for label: String in ["\"schema\":\"3\",", "\"schema\":-1,", "\"schema\":03,", "\"schema\":3.0,", "\"schema\":null,", "\"version\":3,"]:
		_arrange({"": good.replace("\"schema\":10,", label).to_utf8_buffer()})
		check_eq(_status(store.load_slot(ONE, catalog())), "DAMAGED", "檔頭 %s" % label)
	_arrange({"": "不是存檔".to_utf8_buffer()})
	check_eq(_status(store.load_slot(ONE, catalog())), "DAMAGED", "不是存檔的格式")


func test_retired_main_does_not_fall_back_to_a_readable_backup() -> void:
	_arrange({"": _retired(5), SaveStore.BACKUP: read_bytes(SAMPLE)})
	_check_retired("舊版主檔、可讀的備份")
	var backup: LoadResult = store.load_backup(ONE, catalog())
	check_eq(_status(backup), "RECOVERED", "玩家明確要求時可以讀取備份")
	check(backup.session != null and backup.session.state.artist.id == "mu", "備份的進度")
	check_eq(store.save(ONE, backup.session).status, PROTECTED, "槽仍然受保護")


func test_readable_main_keeps_a_retired_backup_before_saving() -> void:
	_arrange({"": read_bytes(SAMPLE), SaveStore.BACKUP: _retired(4)})
	var loaded: LoadResult = store.load_slot(ONE, catalog())
	check_eq(_status(loaded), "LOADED", "主檔正常讀取")
	check_eq(store.save(ONE, loaded.session).status, SAVED, "可以存檔")
	check(_kept(SaveStore.BACKUP).size() == 1 and _kept(SaveStore.BACKUP)[0] == _retired(4), "舊版的備份先封存，逐位元相同")
	for fail_at: int in range(1, 30):
		_arrange({"": read_bytes(SAMPLE), SaveStore.BACKUP: _retired(4)})
		var files: FaultyFiles = FaultyFiles.new(FaultyFiles.Mode.ERROR, fail_at)
		var result: SaveResult = SaveStore.new(directory, files).save(ONE, loaded.session)
		if not files.was_triggered():
			check(fail_at > 6, "確實在封存途中注入過錯誤")
			return
		check(read_bytes(store.path(ONE, SaveStore.BACKUP)) == _retired(4) or _kept(SaveStore.BACKUP).has(_retired(4)), "第 %d 步失敗：舊版備份仍在原位或已完整封存" % fail_at)
		check(result.status != SAVED or store.load_slot(ONE, catalog()).session != null, "第 %d 步失敗：回報成功時進度讀得到" % fail_at)
	check(false, "沒有走到不出錯的那一次")


func test_autosave_and_manual_save_never_touch_a_retired_save() -> void:
	var service: GameService = GameService.new(catalog(), store)
	_arrange({"": _retired(4), SaveStore.BACKUP: _retired(3)}, AUTO)
	_arrange_more({"": _retired(6)}, EXPLORE)
	_arrange_more({"": _retired(9)}, ONE)
	var before: Dictionary[String, PackedByteArray] = _snapshot()
	service.start_new_game(7)
	service.session.end_day()
	check_eq(service.autosave().status, PROTECTED, "探索的自動存檔寫不進去")
	Scout.sign(service.session, "mu")
	service.session.commit_week(service.session.state.plan)
	service.session.close_report()
	check_eq(service.autosave().status, PROTECTED, "簽約後的自動存檔寫不進去")
	check_eq(service.save_game(ONE).status, PROTECTED, "手動存檔寫不進去")
	check(_snapshot() == before, "所有舊版檔案的位元組與檔名都不變，現有 %s" % [DirAccess.get_files_at(directory)])
	check_eq(service.save_game(TWO).status, SAVED, "其他的槽可以使用")


func _arrange_more(files: Dictionary[String, PackedByteArray], slot: SaveStore.Slot) -> void:
	for suffix: String in files:
		write_bytes(store.path(slot, suffix), files[suffix])


func test_automatic_clearing_of_the_exploration_slot_keeps_a_retired_save() -> void:
	var exploring: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_10_scouting.json")
	_arrange({"": exploring, SaveStore.BACKUP: _retired(7)}, EXPLORE)
	check_eq(store.clear(EXPLORE, catalog()), OK, "遊戲自動清除探索槽")
	check(_kept(SaveStore.BACKUP, EXPLORE).has(_retired(7)), "舊版的檔案先封存")
	_arrange({"": exploring, SaveStore.BACKUP: _retired(7)}, EXPLORE)
	var files: PickyFiles = PickyFiles.new()
	files.unreadable.append(SaveStore.FILE_NAMES[EXPLORE] + SaveStore.BACKUP)
	check(SaveStore.new(directory, files).clear(EXPLORE, catalog()) != OK, "封存不了就不清除")
	check(read_bytes(store.path(EXPLORE, SaveStore.BACKUP)) == _retired(7), "原檔仍在")


func test_retired_save_can_be_archived_and_the_archive_can_be_retried() -> void:
	var files: Dictionary[String, PackedByteArray] = {"": _retired(2), SaveStore.BACKUP: _retired(1)}
	_arrange(files)
	var picky: PickyFiles = PickyFiles.new()
	picky.unreadable.append(SaveStore.FILE_NAMES[ONE] + SaveStore.BACKUP)
	var failed: SaveStore.ArchiveResult = SaveStore.new(directory, picky).archive(ONE)
	check_eq(failed.outcome, SaveStore.ArchiveResult.Outcome.NOT_KEPT, "封存失敗")
	for suffix: String in files:
		check(read_bytes(store.path(ONE, suffix)) == files[suffix], "失敗後「%s」不變" % suffix)
	picky = PickyFiles.new()
	picky.unremovable.append(SaveStore.FILE_NAMES[ONE])
	check_eq(SaveStore.new(directory, picky).archive(ONE).outcome, SaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED, "封存完成、清除未完成")
	check_eq(store.archive(ONE).outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "重試後完成")
	for suffix: String in files:
		check(_kept(suffix).size() == 1 and _kept(suffix)[0] == files[suffix], "「%s」只有一份逐位元相同的副本" % suffix)
	check_eq(_status(store.load_slot(ONE, catalog())), "EMPTY", "原槽清空")
	check_eq(store.save(ONE, new_session()).status, SAVED, "可以再使用")


func test_loading_another_save_while_the_autosave_slot_is_retired_is_blocked_not_replaced() -> void:
	var service: GameService = GameService.new(catalog(), store)
	_arrange({"": _retired(8)}, AUTO)
	var before: PackedByteArray = read_bytes(store.path(AUTO))
	var risk: GameService.AutosaveRisk = service.autosave_risk(new_session())
	check_eq(risk.kind, GameService.AutosaveRisk.Kind.BLOCKED, "自動槽是舊版時，自動存檔寫不進去")
	check(read_bytes(store.path(AUTO)) == before, "判斷不改動檔案")
