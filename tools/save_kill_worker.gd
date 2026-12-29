extends SceneTree
## 由 tools/test_save_kill.sh 執行。write 不斷推進並存檔直到被終止，check 核對留下的檔案。

const SLOT: SaveStore.Slot = SaveStore.Slot.AUTO
const ACKNOWLEDGED: String = "user://acknowledged.txt"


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
	catalog.final_week = 100000
	if OS.get_cmdline_user_args()[0] == "write":
		_write(catalog)
	else:
		_check(catalog)


func _write(catalog: Catalog) -> void:
	var service: GameService = GameService.new(catalog, SaveStore.new(SaveStore.DEFAULT_DIRECTORY, SlowFiles.new()))
	if service.load_game(SLOT).session == null:
		service.start_new_game(42)
		Scout.sign(service.session, "mu")
	# 每週有三個保存點：排好的草稿、結算、關閉週報。
	while true:
		for slot: int in [0, 3, 6, 9, 12, 15]:
			service.session.set_slot(slot, "shift")
		service.flush_progress()
		_acknowledge(service)
		service.session.commit_week(service.session.current_plan())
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
