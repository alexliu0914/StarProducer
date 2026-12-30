extends SaveTestCase
## 「這一局有沒有保存」與「自動槽是否落後」是兩件事；每一種存檔失敗都說得出原因，而且不會再結算一次。

const C = SaveResult.Cause
const SAVED: SaveResult.Status = SaveResult.Status.SAVED

var _content: ContentLoader = ContentLoader.load_all()


## 在指定的位置失敗。只影響檔名含 target 的檔案。
class BlockedFiles extends SaveFiles:
	var fault: String = ""
	var target: String = ""
	var space: int = 1 << 40

	func _hits(path: String, kind: String) -> bool:
		return fault == kind and (target.is_empty() or path.get_file().contains(target))

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if _hits(path, "write") or _hits(path, "keep") and ".v10." in path else super(path, bytes)

	func read(path: String) -> FileContent:
		var content: FileContent = super(path)
		if _hits(path, "unreadable") and path.ends_with(".json"):
			content.error = ERR_FILE_CANT_OPEN
		if _hits(path, "reread") and path.ends_with(".tmp"):
			content.bytes[9] = content.bytes[9] ^ 1
		if _hits(path, "vanish") and path.ends_with(".tmp"):
			content.error = ERR_FILE_CANT_READ
		return content

	func rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if _hits(from, "rename") else super(from, to)

	func free_space(_path: String) -> int:
		return space


func _service(files: SaveFiles = SaveFiles.new()) -> GameService:
	return GameService.new(_content.catalog, SaveStore.new(directory, files), _content.story)


## 停在第 2 週的排程，已經保存在自動槽。
func _playing(files: SaveFiles = SaveFiles.new()) -> GameService:
	var service: GameService = _service(files)
	service.start_new_game(42)
	Scout.sign(service.session, "mu", 60)
	_settle(service)
	service.session.close_report()
	return service


func _settle(service: GameService) -> void:
	service.session.set_slot(0, "shift")
	service.session.set_slot(3, "vocal")
	check_eq(service.session.commit_week(service.session.current_plan()), GameSession.Outcome.OK, "結算")


func _states(service: GameService) -> Array:
	return [service.is_progress_kept(), service.is_progress_saved(), service.has_unsaved_progress()]


func _phase_in(slot: SaveStore.Slot) -> GameState.Phase:
	return store.load_slot(slot, _content.catalog).session.state.phase


# ---- 兩件事分開

## 自動存檔失敗後另存到手動欄位：這一局已經保存，但自動槽仍然落後，排除之後會補寫。
func test_a_manual_copy_is_not_the_same_as_an_up_to_date_automatic_slot() -> void:
	var files: BlockedFiles = BlockedFiles.new()
	var service: GameService = _playing(files)
	check_eq(_states(service), [true, true, false], "全部保存")
	files.fault = "write"
	files.target = "auto"
	_settle(service)
	check_eq(_states(service), [false, false, true], "哪裡都沒有")
	check_eq(service.save_game(ONE).status, SAVED, "另存")
	check_eq(_states(service), [true, false, true], "手動欄位有一份，自動槽沒有")
	check_eq([_phase_in(ONE), _phase_in(AUTO)], [GameState.Phase.REPORT, GameState.Phase.PLANNING], "檔案的內容與說法一致")
	files.fault = ""
	service.flush_progress()
	check_eq([_states(service), _phase_in(AUTO)], [[true, true, false], GameState.Phase.REPORT], "下一個保存點補寫自動槽")


## 唯一的一份被刪除、封存或換成別的內容之後，要重新判斷。
func test_losing_the_only_copy_is_noticed() -> void:
	for way: String in ["delete", "archive", "overwrite", "other"]:
		var files: BlockedFiles = BlockedFiles.new()
		var service: GameService = _playing(files)
		files.fault = "write"
		files.target = "auto"
		_settle(service)
		service.save_game(ONE)
		match way:
			"delete":
				service.delete_save(ONE)
			"archive":
				service.archive_save(ONE)
			"overwrite":
				# 進入下一週之後存進同一個欄位，再讀回原本的內容已經不可能。
				service.session.close_report()
				check(not service.is_progress_kept(), "有新的進展，還沒保存")
				service.save_game(ONE)
				check(service.is_progress_kept(), "換成新的一份")
				service.session.set_slot(0, "vocal")
			"other":
				service.save_game(TWO)
				service.delete_save(ONE)
				check(service.is_progress_kept(), "還有另一份")
				service.delete_save(TWO)
		check_eq(_states(service), [false, false, true], way)
		store.delete(ONE)


## 由畫面讀取的手動欄位，換成較新的內容之後又改回原樣：原本那一份已經不在，下一個保存點一定要寫入。
func test_overwriting_the_slot_a_player_loaded() -> void:
	var service: GameService = _playing()
	service.save_game(ONE)
	service = _service()
	check_eq(service.load_confirmed(ONE, service.inspect(ONE).session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取")
	service.session.set_slot(5, "vocal")
	service.save_game(ONE)
	service.session.set_slot(5, Catalog.REST)
	check_eq(_states(service), [false, false, true], "原本的內容哪裡都沒有")


func test_reading_an_old_slot_does_not_vouch_for_newer_progress() -> void:
	var service: GameService = _playing()
	service.save_game(ONE)
	var loaded: GameService = _service()
	loaded.load_game(ONE)
	check_eq(_states(loaded), [true, false, false], "剛讀取")
	loaded.delete_save(ONE)
	check_eq(_states(loaded), [false, false, false], "玩家自己刪除：沒有保存，也不自動寫回")
	loaded.load_game(AUTO)
	loaded.start_new_game(7)
	check(not loaded.is_progress_kept(), "上一局的記錄不可帶到新的一局")


## 現在離開會不會失去這一局。剛開始而還沒有任何進展、或受保護欄位的備份還在時，不算失去。
func test_what_leaving_now_would_lose() -> void:
	var service: GameService = _service()
	check(not service.would_lose_progress(), "沒有遊戲")
	service.start_new_game(42)
	check(not service.would_lose_progress(), "還沒有任何進展")
	service = _playing()
	service.save_game(ONE)
	service = _service()
	service.load_game(ONE)
	check(not service.would_lose_progress(), "手動欄位有一份")
	service.delete_save(ONE)
	check(service.would_lose_progress(), "唯一的一份被刪除，即使沒有新的變動")
	check_eq(service.save_game(TWO).status, SAVED, "另存")
	check(not service.would_lose_progress(), "又有一份了")
	# 主檔受保護，讀取的是備份。
	service.save_game(TWO)
	write_bytes(store.path(TWO), SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA + 1, SaveCodec.encode(service.session, 1, "9")))
	var backup: GameService = _service()
	check_eq(backup.load_confirmed_backup(TWO, backup.inspect_backup(TWO).session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取備份")
	check(not backup.would_lose_progress() and not backup.is_progress_kept() and backup.is_in_backup(), "備份還在")
	backup.session.set_slot(5, "vocal")
	check(backup.would_lose_progress() and not backup.is_in_backup(), "有了新的安排，備份裡沒有")
	backup.session.set_slot(5, Catalog.REST)
	backup.archive_save(TWO)
	check(backup.would_lose_progress() and not backup.is_in_backup(), "封存之後就沒有可以讀取的一份")


# ---- 失敗的原因

func test_every_failure_names_its_cause() -> void:
	# [失敗的方式, 剩餘空間, 原因]
	for sample: Array in [
		["write", 1 << 40, C.WRITE], ["rename", 1 << 40, C.WRITE], ["reread", 1 << 40, C.NOT_VERIFIED], ["vanish", 1 << 40, C.NOT_VERIFIED],
		["write", 1000, C.NO_SPACE], ["write", 0, C.NO_SPACE], ["write", -1, C.WRITE], ["rename", 1000, C.NO_SPACE], ["unreadable", 1 << 40, C.UNREADABLE],
	]:
		var files: BlockedFiles = BlockedFiles.new()
		var service: GameService = _playing(files)
		var before: PackedByteArray = read_bytes(store.path(AUTO))
		files.fault = sample[0]
		files.space = sample[1]
		_settle(service)
		check_eq(service.last_autosave.cause, sample[2], "%s" % [sample])
		check(read_bytes(store.path(AUTO)) == before, "%s：原檔不變" % [sample])
	check_eq([SaveResult.new(SAVED).cause, _playing().last_autosave.cause], [C.NONE, C.NONE], "成功時沒有原因")
	check(SaveFiles.new().free_space(ProjectSettings.globalize_path("user://")) > 0, "查得到剩餘空間")
	check_eq(SaveFiles.new().free_space("user://no/such/folder"), -1, "查不到")


func test_an_old_original_that_cannot_be_kept() -> void:
	for sample: Array in [[1 << 40, C.ORIGINAL, SAVED], [1000, C.NO_SPACE, SAVED]]:
		var files: BlockedFiles = BlockedFiles.new()
		write_bytes(store.path(AUTO), FileAccess.get_file_as_bytes("res://tests/fixtures/saves/schema_10_planning_mu.json"))
		var service: GameService = _service(files)
		service.load_game(AUTO)
		files.fault = "keep"
		files.space = sample[0]
		service.session.commit_week(service.session.current_plan())
		check_eq([service.last_autosave.cause, service.save_game(ONE).status], [sample[1], sample[2]], "空間 %d" % sample[0])
		check(read_bytes(store.path(AUTO)) == FileAccess.get_file_as_bytes("res://tests/fixtures/saves/schema_10_planning_mu.json"), "原檔不變")


func test_protected_and_impossible_states() -> void:
	var service: GameService = _playing()
	write_bytes(store.path(AUTO), SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA + 1, SaveCodec.encode(service.session, 1, "9")))
	_settle(service)
	check_eq(service.last_autosave.cause, C.PROTECTED, "較新的存檔")
	check_eq(service.save_game(ONE).status, SAVED, "可以另存")
	service.session.state.cash += 1
	check_eq([service.save_game(TWO).cause, service.save_game(TWO).status], [C.INVALID_STATE, SaveResult.Status.INVALID_STATE], "內容不合法")


## 任何一種失敗之後，重試與另存都只寫檔案。現金、帳本與能力都和只結算一次的結果相同。
func test_retrying_never_settles_the_week_again() -> void:
	for fault: String in ["write", "rename", "reread", "unreadable"]:
		var files: BlockedFiles = BlockedFiles.new()
		var service: GameService = _playing(files)
		files.fault = fault
		files.target = "auto"
		_settle(service)
		var settled: String = JSON.stringify(SaveCodec.encode(service.session, 0, ""))
		for attempt: int in 3:
			service.autosave()
			service.flush_progress()
			check_eq(service.session.commit_week(service.session.current_plan()), GameSession.Outcome.WRONG_PHASE, "不可再送出")
		check_eq(service.save_game(ONE).status, SAVED, "%s：另存" % fault)
		check(JSON.stringify(SaveCodec.encode(service.session, 0, "")) == settled, "%s：記憶體不變" % fault)
		check(JSON.stringify(SaveCodec.encode(store.load_slot(ONE, _content.catalog).session, 0, "")) == settled, "%s：另存的內容相同" % fault)
		files.fault = ""
		check_eq(service.autosave().status, SAVED, "%s：排除後成功" % fault)
		check(JSON.stringify(SaveCodec.encode(store.load_slot(AUTO, _content.catalog).session, 0, "")) == settled, "%s：自動槽的內容相同" % fault)
