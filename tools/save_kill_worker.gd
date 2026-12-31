extends SceneTree
## 由 tools/test_save_kill.sh 執行。write 不斷推進並存檔直到被終止，check 核對留下的檔案。
## upgrade 不斷放入第 10 版的存檔並以目前的格式存檔，check_upgrade 核對每一份舊檔都還有逐位元組相同的副本。

const SLOT: SaveStore.Slot = SaveStore.Slot.AUTO
const ACKNOWLEDGED: String = "user://acknowledged.txt"
## 放進存檔槽之前先記下的舊格式原檔，依序編號。
const ORIGINALS: String = "user://originals"
## 原檔確實放進存檔槽之後才留下的記號。沒有記號的原檔還沒有進入存檔流程，不在核對範圍。
const PLACED: String = "user://placed"
## 前一版的正式格式：第 10 版，沒有 frame。
const OLDER_SCHEMA: int = 10


## 每次操作前後都停頓，並分兩段寫入，讓終止時間點落在操作之間與寫到一半時。
class SlowFiles extends SaveFiles:
	func write(path: String, bytes: PackedByteArray) -> Error:
		@warning_ignore("integer_division")
		super(path, bytes.slice(0, bytes.size() / 2))
		OS.delay_msec(4)
		var error: Error = super(path, bytes)
		OS.delay_msec(4)
		return error

	func rename(from: String, to: String) -> Error:
		OS.delay_msec(4)
		var error: Error = super(from, to)
		OS.delay_msec(4)
		return error

	func remove(path: String) -> Error:
		OS.delay_msec(4)
		return super(path)


func _initialize() -> void:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = GameFrame.MAX_WEEKS
	match OS.get_cmdline_user_args()[0]:
		"write":
			_write(catalog)
		"check":
			_check(catalog)
		"upgrade":
			_upgrade(catalog)
		"check_upgrade":
			_check_upgrade(catalog)


func _write(catalog: Catalog) -> void:
	var service: GameService = GameService.new(catalog, SaveStore.new(SaveStore.DEFAULT_DIRECTORY, SlowFiles.new()))
	if service.load_game(SLOT).session == null:
		service.start_new_game(42)
		Scout.sign(service.session, "mu")
	# 每週有三個保存點：排好的草稿、結算、關閉週報。
	while true:
		# 上一次可能停在週報，讀回後由週報接著走，不再結算。
		if service.session.state.phase == GameState.Phase.PLANNING:
			for slot: int in [0, 3, 6, 9, 12, 15]:
				service.session.set_slot(slot, "shift")
			service.flush_progress()
			_acknowledge(service)
			# 與畫面相同：預覽之前已經保存草稿，接著執行玩家確認的那一份。
			if service.session.commit_preview(service.session.preview_week()) != GameSession.Outcome.OK:
				push_error("預覽之後不能執行")
				return
			_acknowledge(service)
		service.session.close_report()
		_acknowledge(service)


## 第幾個保存點，只會增加。
static func _point(session: GameSession) -> int:
	if session.state.phase == GameState.Phase.REPORT:
		return session.state.week * 3 + 2
	return session.state.week * 3 + int(not session.current_plan().slots.is_empty())


## 確認存檔成功後才記錄保存點。先寫新檔再改名，避免紀錄本身被截斷。
func _acknowledge(service: GameService) -> void:
	if not service.is_progress_saved():
		push_error("這個保存點沒有寫入")
		return
	var file: FileAccess = FileAccess.open(ACKNOWLEDGED + ".new", FileAccess.WRITE)
	file.store_string(str(_point(service.session)))
	file.close()
	DirAccess.rename_absolute(ACKNOWLEDGED + ".new", ACKNOWLEDGED)


func _check(catalog: Catalog) -> void:
	var acknowledged: int = 0
	if FileAccess.file_exists(ACKNOWLEDGED):
		acknowledged = FileAccess.get_file_as_string(ACKNOWLEDGED).to_int()
	var store: SaveStore = SaveStore.new()
	var files: PackedStringArray = []
	if DirAccess.dir_exists_absolute(SaveStore.DEFAULT_DIRECTORY):
		files = DirAccess.get_files_at(SaveStore.DEFAULT_DIRECTORY)
	var result: LoadResult = store.load_slot(SLOT, catalog)
	var point: int = _point(result.session) if result.session else 0
	@warning_ignore("integer_division")
	print("已確認第 %d 週的第 %d 個保存點，讀到第 %d 週的第 %d 個，%s，%s，檔案 %s" % [
		acknowledged / 3, acknowledged % 3, point / 3, point % 3, LoadResult.Status.keys()[result.status], LoadResult.Source.keys()[result.source], ",".join(files)])
	quit(0 if point >= acknowledged and (result.session or acknowledged == 0) else 1)


## 第 10 版的遊戲都以 60000、4、1 開始。
func _schema_10_catalog() -> Catalog:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = SaveMigrations.SCHEMA_10_FRAME["final_week"]
	return catalog


func _older_store(files: SaveFiles) -> SaveStore:
	return SaveStore.new(SaveStore.DEFAULT_DIRECTORY, files)


## 先寫到別的名稱再改名，放進去的檔案不會只有一半。
func _place(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path + ".placing", FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	DirAccess.rename_absolute(path + ".placing", path)


## 每一輪：記下一份新的舊格式原檔，清出存檔槽，把它放進去，讀取，再以目前的格式存檔。
## 存檔的第一步就是保留原檔，被終止的時間點因此會落在保留的前後與途中。
func _upgrade(catalog: Catalog) -> void:
	var store: SaveStore = _older_store(SlowFiles.new())
	var number: int = 0
	if DirAccess.dir_exists_absolute(ORIGINALS):
		for file: String in DirAccess.get_files_at(ORIGINALS):
			number = maxi(number, file.to_int())
	while true:
		number += 1
		var body: Dictionary = SaveCodec.encode(Baseline.new_game(_schema_10_catalog(), number), 1000, "0.0.1")
		body.erase("frame")
		var original: PackedByteArray = SaveEnvelope.pack(OLDER_SCHEMA, body)
		_place("%s/%06d.bin" % [ORIGINALS, number], original)
		store.delete(SLOT)
		_place(store.path(SLOT), original)
		_place("%s/%06d.bin" % [PLACED, number], PackedByteArray([1]))
		var loaded: LoadResult = store.load_slot(SLOT, catalog)
		store.save(SLOT, loaded.session)


func _check_upgrade(catalog: Catalog) -> void:
	var store: SaveStore = _older_store(SaveFiles.new())
	var prefix: String = "%s.v%d." % [SaveStore.FILE_NAMES[SLOT], OLDER_SCHEMA]
	var copies: Array[PackedByteArray] = []
	# 寫入的程序可能在建立任何檔案之前就被終止。
	var saved: PackedStringArray = PackedStringArray()
	if DirAccess.dir_exists_absolute(SaveStore.DEFAULT_DIRECTORY):
		saved = DirAccess.get_files_at(SaveStore.DEFAULT_DIRECTORY)
	for file: String in saved:
		if file.begins_with(prefix):
			copies.append(FileAccess.get_file_as_bytes(SaveStore.DEFAULT_DIRECTORY.path_join(file)))
	var originals: PackedStringArray = DirAccess.get_files_at(ORIGINALS) if DirAccess.dir_exists_absolute(ORIGINALS) else PackedStringArray()
	originals.sort()
	var lost: int = 0
	var known: Array[PackedByteArray] = []
	for index: int in originals.size():
		if originals[index].ends_with(".placing") or not FileAccess.file_exists(PLACED.path_join(originals[index])):
			continue
		var original: PackedByteArray = FileAccess.get_file_as_bytes(ORIGINALS.path_join(originals[index]))
		known.append(original)
		if original in copies:
			continue
		# 還沒輪到保留就被終止：這時它必須原樣留在槽中，而且再存一次就能補上副本。
		var in_slot: bool = FileAccess.get_file_as_bytes(store.path(SLOT)) == original
		if in_slot:
			var again: SaveResult = store.save(SLOT, store.load_slot(SLOT, catalog).session)
			var kept: bool = Array(DirAccess.get_files_at(SaveStore.DEFAULT_DIRECTORY)).any(func(file: String) -> bool:
				return file.begins_with(prefix) and FileAccess.get_file_as_bytes(SaveStore.DEFAULT_DIRECTORY.path_join(file)) == original)
			if again.status != SaveResult.Status.SAVED or not kept:
				lost += 1
			continue
		lost += 1
	var unfinished: int = copies.filter(func(copy: PackedByteArray) -> bool: return not copy in known).size()
	print("原檔 %d 份，遺失 %d 份，留下沒寫完的副本 %d 份" % [known.size(), lost, unfinished])
	quit(0 if lost == 0 else 1)
