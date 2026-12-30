extends SaveTestCase
## 升級前原檔的保留（SAVE-005A）。以測試專用的舊格式驗證，見 SaveTestCase.older_bytes：正式的升級步驟目前沒有任何一步。
## 要求與封存副本相同：既有的檔案一律不移除不覆寫，新的副本必須重讀無誤而且逐位元組相同，否則不可寫入新格式。

const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const IO_ERROR: SaveResult.Status = SaveResult.Status.IO_ERROR

var original: PackedByteArray
var session: GameSession
var files: PickyFiles


## 每項測試使用新的物件，因此在建立時準備。
func _init() -> void:
	original = older_bytes(session_at(2))
	write_bytes(store.path(ONE), original)
	session = older_store().load_slot(ONE, catalog()).session
	files = PickyFiles.new()


func _sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


## 內容為 bytes 的原檔，第 attempt 個會使用的副本檔名。
func _name(bytes: PackedByteArray, attempt: int = 0, slot: SaveStore.Slot = ONE) -> String:
	var base: String = "%s.v%d.%s" % [SaveStore.FILE_NAMES[slot], OLDER_SCHEMA, _sha256(bytes).left(16)]
	return base if attempt == 0 else "%s.%d" % [base, attempt]


func _place(name: String, bytes: PackedByteArray) -> void:
	write_bytes(directory.path_join(name), bytes)


func _content(name: String) -> PackedByteArray:
	return read_bytes(directory.path_join(name))


## 目錄中內容與原檔完全相同的副本檔名。
func _copies(slot: SaveStore.Slot = ONE) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.begins_with("%s.v%d." % [SaveStore.FILE_NAMES[slot], OLDER_SCHEMA]) and _content(file) == original:
			found.append(file)
	return found


func _is_current(bytes: PackedByteArray) -> bool:
	return bytes.get_string_from_utf8().begins_with("{\"schema\":%d," % SaveMigrations.CURRENT_SCHEMA)


func _save() -> SaveResult.Status:
	return older_store(files).save(ONE, session).status


func _check_untouched(name: String, bytes: PackedByteArray, label: String) -> void:
	check(not name in files.removed, "%s：沒有移除既有的檔案" % label)
	check(not name in files.written, "%s：沒有覆寫既有的檔案" % label)
	check(_content(name) == bytes, "%s：既有的檔案內容不變" % label)


func _check_nothing_replaced(label: String) -> void:
	check(_content(SaveStore.FILE_NAMES[ONE]) == original, "%s：舊格式的進度原樣留在槽中" % label)
	check(not FileAccess.file_exists(store.path(ONE, SaveStore.BACKUP)), "%s：沒有產生備份" % label)


func test_first_save_keeps_an_exact_copy_before_replacing() -> void:
	check_eq(_save(), SAVED, "存檔")
	check_eq(_copies(), [_name(original)] as Array[String], "原檔保留一份，內容逐位元組相同")
	check(_is_current(_content(SaveStore.FILE_NAMES[ONE])), "槽中已是目前的格式")
	check(files.reads.count(_name(original)) >= 1, "寫入後重新讀取過")


func test_existing_identical_copy_is_reused() -> void:
	_place(_name(original), original)
	check_eq(_save(), SAVED, "存檔")
	_check_untouched(_name(original), original, "內容相同")
	check_eq(_copies().size(), 1, "仍然只有一份")


func test_unreadable_existing_copy_is_never_removed_or_rewritten() -> void:
	_place(_name(original), original)
	files.unreadable.append(_name(original))
	check_eq(_save(), IO_ERROR, "讀不到既有的副本時不可繼續")
	_check_untouched(_name(original), original, "讀不到")
	_check_nothing_replaced("讀不到")
	files = PickyFiles.new()
	check_eq(_save(), SAVED, "之後讀得到時可以完成")
	check_eq(_copies().size(), 1, "相同內容只有一份")


func test_existing_copy_read_with_an_error_is_not_trusted() -> void:
	_place(_name(original), original)
	# 內容正確但讀取回報錯誤。只比對內容就會當成已經保留。
	files.read_errors.append(_name(original))
	check_eq(_save(), IO_ERROR, "讀取有錯誤就不算已經保留")
	_check_untouched(_name(original), original, "讀取有錯誤")
	_check_nothing_replaced("讀取有錯誤")


func test_existing_file_with_different_content_is_kept_and_another_name_is_used() -> void:
	var other: PackedByteArray = older_bytes(session_at(3))
	_place(_name(original), other)
	check_eq(_save(), SAVED, "改用另一個名稱")
	_check_untouched(_name(original), other, "同名而內容不同")
	check_eq(_copies(), [_name(original, 1)] as Array[String], "原檔完整保留在下一個名稱")


func test_unfinished_copy_from_an_interrupted_save_is_kept_and_does_not_block() -> void:
	var torn: PackedByteArray = original.slice(0, original.size() / 2)
	_place(_name(original), torn)
	for round: int in 2:
		check_eq(_save(), SAVED, "第 %d 次" % (round + 1))
		_check_untouched(_name(original), torn, "沒寫完的殘檔")
		check_eq(_copies().size(), 1, "完整的副本只有一份，重複升級不會越來越多")
		write_bytes(store.path(ONE), original)
		DirAccess.remove_absolute(store.path(ONE, SaveStore.BACKUP))


func test_no_free_name_fails_without_touching_anything() -> void:
	var occupied: Dictionary[String, PackedByteArray] = {}
	for attempt: int in SaveStore.KEPT_NAMES:
		occupied[_name(original, attempt)] = ("別的內容 %d" % attempt).to_utf8_buffer()
		_place(_name(original, attempt), occupied[_name(original, attempt)])
	check_eq(_save(), IO_ERROR, "沒有可用的名稱時不可繼續")
	for name: String in occupied:
		_check_untouched(name, occupied[name], name)
	_check_nothing_replaced("名稱用盡")
	check(not FileAccess.file_exists(directory.path_join(_name(original, SaveStore.KEPT_NAMES))), "不會無限制地往下找")


func test_new_copy_that_cannot_be_written_blocks_the_save() -> void:
	files.unwritable.append(_name(original))
	check_eq(_save(), IO_ERROR, "寫入失敗")
	_check_nothing_replaced("寫入失敗")
	check(_copies().is_empty(), "沒有留下任何副本")
	check(not _name(original, 1) in files.written, "寫入失敗時不改用其他名稱，直接回報")
	files = PickyFiles.new()
	check_eq(_save(), SAVED, "重試成功")
	check_eq(_copies().size(), 1, "重試後原檔完整保留")


func test_new_copy_must_read_back_without_error() -> void:
	# 重讀回報錯誤，內容卻正確。只比對內容就會當成成功，接著以新格式取代原檔。
	files.read_errors.append(_name(original))
	check_eq(_save(), IO_ERROR, "重讀有錯誤就不算保留成功")
	_check_nothing_replaced("重讀有錯誤")
	files = PickyFiles.new()
	check_eq(_save(), SAVED, "重試成功")
	check_eq(_copies().size(), 1, "重試後原檔完整保留一份")


func test_new_copy_that_reads_back_different_blocks_the_save() -> void:
	var silent: FaultyFiles
	for fail_at: int in range(1, 12):
		for file: String in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(file))
		write_bytes(store.path(ONE), original)
		silent = FaultyFiles.new(FaultyFiles.Mode.SILENT, fail_at)
		var status: SaveResult.Status = older_store(silent).save(ONE, session).status
		if status == SAVED:
			check_eq(_copies().size(), 1, "第 %d 次操作只寫一半：回報成功時原檔必須完整保留" % fail_at)
		else:
			check(_content(SaveStore.FILE_NAMES[ONE]) == original or _copies().size() == 1, "第 %d 次操作只寫一半：原檔仍在" % fail_at)


func test_saving_again_and_upgrading_the_same_original_again_keep_one_copy() -> void:
	check_eq(_save(), SAVED, "第一次")
	session.set_slot(0, "shift")
	check_eq(_save(), SAVED, "之後的存檔")
	check_eq(_copies().size(), 1, "之後的存檔不再產生副本")
	check(not _name(original) in files.written.slice(1), "副本只寫入一次")
	# 同一份舊檔再放回槽中升級一次，例如由備份還原。
	older_store().delete(ONE)
	write_bytes(store.path(ONE), original)
	files = PickyFiles.new()
	check_eq(_save(), SAVED, "同一份原檔再升級一次")
	check_eq(_copies(), [_name(original)] as Array[String], "沿用同一份副本")
	check(not _name(original) in files.written, "沒有重寫")


func test_old_backup_is_kept_too() -> void:
	var older_backup: PackedByteArray = older_bytes(session_at(1))
	write_bytes(store.path(ONE, SaveStore.BACKUP), older_backup)
	check_eq(_save(), SAVED, "存檔")
	check_eq(_copies().size(), 1, "主檔的原檔")
	check(_content(_name(older_backup)) == older_backup, "舊格式的備份也保留一份")


func test_automatic_clearing_uses_the_same_protection() -> void:
	var exploring: GameSession = Baseline.new_game(catalog(), 42)
	original = older_bytes(exploring)
	write_bytes(store.path(EXPLORE), original)
	var existing: String = _name(original, 0, EXPLORE)
	_place(existing, original)
	files.unreadable.append(existing)
	check(older_store(files).clear(EXPLORE, catalog()) != OK, "讀不到既有的副本時不清除")
	_check_untouched(existing, original, "清除")
	check(read_bytes(store.path(EXPLORE)) == original, "槽中的舊檔還在")
	var other: PackedByteArray = "別的內容".to_utf8_buffer()
	_place(existing, other)
	files = PickyFiles.new()
	check_eq(older_store(files).clear(EXPLORE, catalog()), OK, "同名而內容不同時改用另一個名稱")
	_check_untouched(existing, other, "清除")
	check_eq(_copies(EXPLORE), [_name(original, 1, EXPLORE)] as Array[String], "清除後原檔完整保留")
	check(not FileAccess.file_exists(store.path(EXPLORE)), "槽已清除")


## 任何一次檔案操作失敗或中斷之後：原檔至少有一份完整，既有的檔案沒有被移除，而且重試可以完成。
func test_fault_at_any_step_with_an_occupied_name_loses_nothing() -> void:
	var other: PackedByteArray = older_bytes(session_at(3))
	for mode: FaultyFiles.Mode in FaultyFiles.Mode.values():
		for fail_at: int in range(1, 34):
			for file: String in DirAccess.get_files_at(directory):
				DirAccess.remove_absolute(directory.path_join(file))
			write_bytes(store.path(ONE), original)
			_place(_name(original), other)
			var label: String = "模式 %s 第 %d 次操作" % [FaultyFiles.Mode.find_key(mode), fail_at]
			var status: SaveResult.Status = older_store(FaultyFiles.new(mode, fail_at)).save(ONE, session).status
			check(_content(_name(original)) == other, "%s：既有的同名檔案不變" % label)
			var in_slot: bool = read_bytes(store.path(ONE)) == original or read_bytes(store.path(ONE, SaveStore.BACKUP)) == original
			check(in_slot or _copies().size() >= 1, "%s：原檔至少有一份完整" % label)
			check(status != SAVED or _copies().size() >= 1, "%s：沒有保留原檔就不可回報成功" % label)
			if read_bytes(store.path(ONE)) == original:
				check_eq(older_store().save(ONE, session).status, SAVED, "%s：重試" % label)
				check_eq(_copies().size(), 1, "%s：重試後完整的副本剛好一份" % label)
				check(_content(_name(original)) == other, "%s：重試後既有的同名檔案仍然不變" % label)
