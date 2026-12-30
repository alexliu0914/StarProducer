extends SaveTestCase
## 升級不了的舊版檔案（MIGRATION_FAILED）出現在備份的位置時：主檔可以使用就先原樣封存再讓位，
## 主檔不能使用時整個槽仍然受保護。它本身是主檔時也一樣受保護。

const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const PROTECTED: SaveResult.Status = SaveResult.Status.PROTECTED
const FAILED: LoadResult.Status = LoadResult.Status.MIGRATION_FAILED
const BACKUP: String = SaveStore.BACKUP
const PREVIOUS: String = SaveStore.PREVIOUS


## 目前格式的存檔內容。
func _current(session: GameSession) -> PackedByteArray:
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, SaveCodec.encode(session, 1000, "0.0.1"))


## 校驗碼正確、內容卻對不上帳本的第 10 版：升級之後仍然不合法。
func _illegal_older(session: GameSession = session_at(2)) -> PackedByteArray:
	var body: Dictionary = SaveCodec.encode(session, 1000, "0.0.1")
	body.erase("frame")
	body["cash"] = int(body["cash"]) + 1
	return SaveEnvelope.pack(OLDER_SCHEMA, body)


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


## 某個檔案的封存副本內容。
func _kept(suffix: String, slot: SaveStore.Slot = ONE) -> Array[PackedByteArray]:
	var result: Array[PackedByteArray] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.begins_with(SaveStore.FILE_NAMES[slot] + suffix + SaveStore.KEPT):
			result.append(read_bytes(directory.path_join(file)))
	return result


func _sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _kept_name(bytes: PackedByteArray, suffix: String) -> String:
	return SaveStore.FILE_NAMES[ONE] + suffix + SaveStore.KEPT + _sha256(bytes)


func _week_in(slot: SaveStore.Slot = ONE) -> int:
	var found: LoadResult = SaveStore.new(directory).load_slot(slot, catalog())
	return found.session.state.week if found.session else 0


func test_the_illegal_file_really_fails_to_upgrade() -> void:
	_arrange({"": _illegal_older()})
	check_eq(store.load_slot(ONE, catalog()).status, FAILED, "校驗碼正確、升級後不合法")
	check(FAILED in SaveStore.PROTECTED, "仍然是受保護的種類")
	check_eq(SaveStore.SET_ASIDE, [LoadResult.Status.REJECTED, LoadResult.Status.RETIRED_SCHEMA, FAILED] as Array[LoadResult.Status], "可以封存讓位的只有這三種")


func test_readable_main_sets_aside_a_backup_that_cannot_be_upgraded() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var main: PackedByteArray = _current(session_at(2))
	_arrange({"": main, BACKUP: illegal})
	check_eq(store.load_slot(ONE, catalog()).status, LOADED, "主檔正常讀取，畫面看不出槽內有受保護的備份")
	check_eq(store.load_backup(ONE, catalog()).status, LoadResult.Status.EMPTY, "備份讀不出來")
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "可以存檔")
	check_eq(_week_in(), 3, "新進度")
	check_eq(_kept(BACKUP), [illegal] as Array[PackedByteArray], "不合法的第 10 版原樣封存，逐位元相同，只有一份")
	check(read_bytes(store.path(ONE, BACKUP)) == main, "原本的主檔成為備份")
	check_eq(store.save(ONE, session_at(4)).status, SAVED, "之後的存檔照常")
	check_eq(_kept(BACKUP).size(), 1, "不再多出副本")


func test_main_that_cannot_be_upgraded_stays_protected() -> void:
	var illegal: PackedByteArray = _illegal_older()
	for backup: PackedByteArray in [_current(session_at(2)), older_bytes(session_at(2))]:
		_arrange({"": illegal, BACKUP: backup})
		var before: Dictionary[String, PackedByteArray] = _snapshot()
		check_eq(store.load_slot(ONE, catalog()).status, FAILED, "不改用備份")
		check_eq(store.save(ONE, session_at(3)).status, PROTECTED, "不可存檔")
		check_eq(_snapshot(), before, "沒有任何檔案被移動、封存或改寫")


func test_backup_that_can_be_upgraded_is_kept_as_an_original_not_set_aside() -> void:
	var older: PackedByteArray = older_bytes(session_at(1))
	_arrange({"": _current(session_at(2)), BACKUP: older})
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "可以存檔")
	check(_kept(BACKUP).is_empty(), "可以升級的備份不是受保護的檔案，不封存")
	var originals: Array = Array(DirAccess.get_files_at(directory)).filter(func(file: String) -> bool: return file.contains(".v10."))
	check_eq(originals.size(), 1, "保留一份第 10 版原檔")
	if originals.size() == 1:
		check(read_bytes(directory.path_join(originals[0])) == older, "原檔逐位元相同")


func test_other_protected_backups_are_never_moved() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var rejected: PackedByteArray = _current(session_at(1))
	# 目前格式而內容不合法。
	var body: Dictionary = SaveEnvelope.unpack(rejected, SaveMigrations.CURRENT_SCHEMA).body
	body["cash"] = int(body["cash"]) + 1
	rejected = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)
	var retired: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/retired/schema_4.json")
	var newer_body: Dictionary = SaveCodec.encode(session_at(1), 1000, "0.0.1")
	var newer: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA + 1, newer_body)

	_arrange({"": _current(session_at(2)), BACKUP: illegal, PREVIOUS: rejected})
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "兩份都確定用不到：存檔成功")
	check_eq([_kept(BACKUP), _kept(PREVIOUS)], [[illegal], [rejected]], "各自原樣封存")

	_arrange({"": _current(session_at(2)), BACKUP: retired, PREVIOUS: illegal})
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "已退役的版本與升級不了的版本：存檔成功")
	check_eq([_kept(BACKUP), _kept(PREVIOUS)], [[retired], [illegal]], "各自原樣封存")

	# 較新的版本可能只是要等遊戲更新，讀不到的檔案可能只是暫時的：留在原處，整個槽不可寫入。
	_arrange({"": _current(session_at(2)), BACKUP: illegal, PREVIOUS: newer})
	check_eq(store.save(ONE, session_at(3)).status, PROTECTED, "還有較新版本的檔案：不可存檔")
	check(read_bytes(store.path(ONE, PREVIOUS)) == newer and _kept(PREVIOUS).is_empty(), "較新版本的檔案留在原處，沒有封存")
	check(read_bytes(store.path(ONE, BACKUP)) == illegal or _kept(BACKUP) == [illegal], "升級不了的那一份在原位或已完整封存")
	check_eq(_week_in(), 2, "主檔不變")

	# 資料版本不同的檔案也可能只是要等遊戲更新。
	var other_data_body: Dictionary = SaveCodec.encode(session_at(1), 1000, "0.0.1")
	other_data_body["catalog"] = int(other_data_body["catalog"]) + 1
	var other_data: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, other_data_body)
	_arrange({"": _current(session_at(2)), BACKUP: illegal, PREVIOUS: other_data})
	check_eq(store.load_backup(ONE, catalog()).status, LoadResult.Status.EMPTY, "兩份備份都讀不出來")
	check_eq(store.save(ONE, session_at(3)).status, PROTECTED, "還有資料版本不同的檔案：不可存檔")
	check(read_bytes(store.path(ONE, PREVIOUS)) == other_data and _kept(PREVIOUS).is_empty(), "資料版本不同的檔案留在原處，沒有封存")
	check_eq(_week_in(), 2, "主檔不變")

	_arrange({"": _current(session_at(2)), BACKUP: illegal})
	var files: PickyFiles = PickyFiles.new()
	files.unreadable.append(SaveStore.FILE_NAMES[ONE] + PREVIOUS)
	write_bytes(store.path(ONE, PREVIOUS), illegal)
	check(SaveStore.new(directory, files).save(ONE, session_at(3)).status != SAVED, "還有讀不到的檔案：不可存檔")
	check(read_bytes(store.path(ONE, PREVIOUS)) == illegal, "讀不到的檔案留在原處")
	check_eq(_week_in(), 2, "主檔不變")


func test_unusable_main_never_moves_a_backup_that_cannot_be_upgraded() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var garbage: PackedByteArray = "{\"schema\":11,\"checksum\":\"壞掉".to_utf8_buffer()
	for main: PackedByteArray in [garbage, PackedByteArray()]:
		var files: Dictionary[String, PackedByteArray] = {BACKUP: illegal}
		if not main.is_empty():
			files[""] = main
		_arrange(files)
		var before: Dictionary[String, PackedByteArray] = _snapshot()
		check_eq(store.load_slot(ONE, catalog()).status, FAILED, "主檔不能用時整個槽受保護")
		check_eq(store.save(ONE, session_at(3)).status, PROTECTED, "不可存檔")
		check_eq(_snapshot(), before, "沒有任何檔案被移動或封存")


func test_archiving_the_backup_fails_safely_at_every_step() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var main: PackedByteArray = _current(session_at(2))
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.ERROR, FaultyFiles.Mode.ERROR_TWICE, FaultyFiles.Mode.SILENT, FaultyFiles.Mode.CRASH, FaultyFiles.Mode.TORN_CRASH]:
		var reached_the_end: bool = false
		for fail_at: int in range(1, 60):
			_arrange({"": main, BACKUP: illegal})
			var files: FaultyFiles = FaultyFiles.new(mode, fail_at)
			var result: SaveResult = SaveStore.new(directory, files).save(ONE, session_at(3))
			if not files.was_triggered():
				check(fail_at > 6, "確實在封存途中注入過錯誤")
				check_eq(result.status, SAVED, "不出錯的那一次成功")
				reached_the_end = true
				break
			var label: String = "%s 第 %d 步" % [FaultyFiles.Mode.find_key(mode), fail_at]
			check(not files.overwrote_by_rename, "%s：沒有覆蓋任何檔案" % label)
			check(read_bytes(store.path(ONE, BACKUP)) == illegal or _kept(BACKUP).has(illegal), "%s：原檔仍在原位或已完整封存" % label)
			check(_week_in() in [2, 3], "%s：讀得到原本或新的進度" % label)
			if result.status == SAVED:
				check_eq(_week_in(), 3, "%s：回報成功時新進度確實寫入" % label)
			# 重新啟動後再試一次就能完成，沒寫完的副本不會擋住，也不會被改寫。
			var leftovers: Dictionary[String, PackedByteArray] = _snapshot()
			check_eq(store.save(ONE, session_at(4)).status, SAVED, "%s：之後可以存檔" % label)
			check_eq(_week_in(), 4, "%s：重試後是新進度" % label)
			check(_kept(BACKUP).has(illegal), "%s：重試後有完整的封存副本" % label)
			for file: String in leftovers:
				if file.contains(SaveStore.KEPT):
					check(read_bytes(directory.path_join(file)) == leftovers[file], "%s：既有的副本 %s 沒有被改寫" % [label, file])
		check(reached_the_end, "%s：走到不出錯的那一次" % FaultyFiles.Mode.find_key(mode))


func test_copy_that_cannot_be_written_or_read_back_blocks_the_save() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var main: PackedByteArray = _current(session_at(2))
	var copy: String = _kept_name(illegal, BACKUP)
	for kind: String in ["寫不進去", "重讀有錯誤"]:
		_arrange({"": main, BACKUP: illegal})
		var files: PickyFiles = PickyFiles.new()
		if kind == "寫不進去":
			files.unwritable.append(copy)
		else:
			files.read_errors.append(copy)
		var result: SaveResult = SaveStore.new(directory, files).save(ONE, session_at(3))
		check_eq(result.status, SaveResult.Status.IO_ERROR, "%s：存檔失敗" % kind)
		check(read_bytes(store.path(ONE, BACKUP)) == illegal, "%s：原檔留在原位" % kind)
		check(read_bytes(store.path(ONE)) == main, "%s：主檔不變" % kind)
		check(not SaveStore.FILE_NAMES[ONE] + BACKUP in files.removed, "%s：沒有移除原檔" % kind)
		check_eq(store.save(ONE, session_at(3)).status, SAVED, "%s：之後可以完成" % kind)
		check(_kept(BACKUP).has(illegal), "%s：完成後有完整副本" % kind)


func test_existing_copies_are_never_replaced() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var main: PackedByteArray = _current(session_at(2))
	var copy: String = _kept_name(illegal, BACKUP)
	var other: PackedByteArray = _illegal_older(session_at(1))

	# 名稱被內容不同的檔案占用：改用下一個名稱。
	_arrange({"": main, BACKUP: illegal})
	write_bytes(directory.path_join(copy), other)
	var files: PickyFiles = PickyFiles.new()
	check_eq(SaveStore.new(directory, files).save(ONE, session_at(3)).status, SAVED, "名稱被占用時改用另一個名稱")
	check(not copy in files.removed and not copy in files.written, "占用名稱的檔案沒有被碰過")
	check(read_bytes(directory.path_join(copy)) == other, "它的內容不變")
	check_eq(_kept(BACKUP).count(illegal), 1, "原檔有一份完整的副本")

	# 相同內容的副本已經存在：不重複寫入。
	_arrange({"": main, BACKUP: illegal})
	write_bytes(directory.path_join(copy), illegal)
	files = PickyFiles.new()
	check_eq(SaveStore.new(directory, files).save(ONE, session_at(3)).status, SAVED, "已有相同的副本")
	check(not copy in files.written and not copy in files.removed, "既有的副本沒有被改寫")
	check_eq(_kept(BACKUP), [illegal] as Array[PackedByteArray], "只有一份")

	# 既有的副本讀不到：可能只是暫時的，安全失敗。
	_arrange({"": main, BACKUP: illegal})
	write_bytes(directory.path_join(copy), illegal)
	files = PickyFiles.new()
	files.unreadable.append(copy)
	check_eq(SaveStore.new(directory, files).save(ONE, session_at(3)).status, SaveResult.Status.IO_ERROR, "既有的副本讀不到時存檔失敗")
	check(not copy in files.removed and not copy in files.written, "沒有移除或覆寫既有的副本")
	check(read_bytes(store.path(ONE, BACKUP)) == illegal and read_bytes(store.path(ONE)) == main, "槽內不變")


## 遊戲實際的兩種存檔：自動存檔與手動存檔。
func test_automatic_and_manual_saves_work_afterwards() -> void:
	var illegal: PackedByteArray = _illegal_older()
	var results: Array[SaveResult.Status] = []
	for slot: SaveStore.Slot in [AUTO, ONE]:
		_arrange({"": _current(session_at(2)), BACKUP: illegal}, slot)
		var service: GameService = GameService.new(catalog(), store)
		service.autosaved.connect(func(result: SaveResult) -> void: results.append(result.status))
		check_eq(service.inspect(slot).status, LOADED, "畫面看到的是可以讀取的槽")
		check_eq(service.load_game(slot).status, LOADED, "讀取")
		check(not service.autosave_risk(service.session).kind == GameService.AutosaveRisk.Kind.BLOCKED or slot != AUTO, "自動槽不算被擋住")
		fill_week(service.session)
		results.clear()
		if slot == AUTO:
			service.flush_progress()
			check_eq(results, [SAVED] as Array[SaveResult.Status], "自動存檔成功")
			check(service.is_progress_saved(), "畫面顯示已保存")
		else:
			check_eq(service.save_game(slot).status, SAVED, "手動存檔成功")
		check_same(SaveStore.new(directory).load_slot(slot, catalog()).session, service.session, "寫入的就是目前的進度")
		check_eq(_kept(BACKUP, slot), [illegal] as Array[PackedByteArray], "不合法的備份原樣封存")
		service.session.commit_week(service.session.state.plan)
		check_eq(SaveStore.new(directory).load_slot(AUTO, catalog()).session.state.phase, GameState.Phase.REPORT, "之後的自動存檔照常")
		service.close_game()
