extends SceneTree
## 量測長期存檔的大小與時間，並核對還原後的內容。
## 用法：godot --headless --path . --script res://tools/bench_saves.gd
## 只在記憶體中放寬最後週次，不改正式資料。

const DIRECTORY: String = "user://bench_saves"
const WEEKS: Array[int] = [4, 52, 520, 1560]
const SAMPLES: int = 5


func _initialize() -> void:
	var failed: bool = false
	var store: SaveStore = SaveStore.new(DIRECTORY)
	print("週數｜大小 KB｜首次存檔 ms｜後續存檔 ms｜讀檔 ms｜內容一致")
	for weeks: int in WEEKS:
		store.delete(SaveStore.Slot.AUTO)
		var session: GameSession = _play(weeks)
		var first: float = _time(func() -> void: store.save(SaveStore.Slot.AUTO, session), 1)
		var later: float = _time(func() -> void: store.save(SaveStore.Slot.AUTO, session), SAMPLES)
		var reading: float = _time(func() -> void: store.load_slot(SaveStore.Slot.AUTO, session.catalog), SAMPLES)
		var loaded: LoadResult = store.load_slot(SaveStore.Slot.AUTO, session.catalog)
		var same: bool = loaded.status == LoadResult.Status.LOADED \
			and SaveCodec.encode(loaded.session, 0, "") == SaveCodec.encode(session, 0, "")
		failed = failed or not same
		var size: int = FileAccess.get_file_as_bytes(store.path(SaveStore.Slot.AUTO)).size()
		print("%d｜%d｜%.1f｜%.1f｜%.1f｜%s" % [weeks, size / 1024, first, later, reading, same])
	store.delete(SaveStore.Slot.AUTO)
	DirAccess.remove_absolute(DIRECTORY)
	quit(1 if failed else 0)


## 每週打工與上課，直到完成指定週數。
func _play(weeks: int) -> GameSession:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = weeks
	var session: GameSession = GameSession.new_game(catalog, 42)
	session.sign_artist("mu")
	while session.state.phase != GameState.Phase.FINISHED:
		for slot: int in [0, 3, 6, 9, 12, 15]:
			session.set_slot(slot, "shift")
		for slot: int in [1, 4]:
			session.set_slot(slot, "vocal")
		session.commit_week(session.state.plan)
		session.close_report()
	return session


## 執行數次並回傳中位數，單位毫秒。
func _time(job: Callable, samples: int) -> float:
	var times: Array[int] = []
	for sample: int in samples:
		var start: int = Time.get_ticks_usec()
		job.call()
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	@warning_ignore("integer_division")
	return times[samples / 2] / 1000.0
