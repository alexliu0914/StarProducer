extends SceneTree
## 量測長期存檔的大小與時間，並核對還原後的內容。
## 用法：godot --headless --path . --script res://tools/bench_saves.gd
## 只在記憶體中放寬最後週次，不改正式資料。

const DIRECTORY: String = "user://bench_saves"
const WEEKS: Array[int] = [4, 52, 520, 1560]
const SAMPLES: int = 5


## 任何一次存檔或讀檔失敗，量到的時間就沒有意義。
var _failed: bool = false


func _initialize() -> void:
	var store: SaveStore = SaveStore.new(DIRECTORY)
	print("週數｜大小 KB｜首次存檔 ms｜後續存檔 ms｜讀檔 ms｜內容一致")
	for weeks: int in WEEKS:
		store.delete(SaveStore.Slot.AUTO)
		var session: GameSession = _play(weeks)
		var saving: Callable = func() -> bool:
			return store.save(SaveStore.Slot.AUTO, session).status == SaveResult.Status.SAVED
		var loading: Callable = func() -> bool:
			return store.load_slot(SaveStore.Slot.AUTO, session.catalog).status == LoadResult.Status.LOADED
		var first: float = _time(saving, 1)
		var later: float = _time(saving, SAMPLES)
		var reading: float = _time(loading, SAMPLES)
		var loaded: LoadResult = store.load_slot(SaveStore.Slot.AUTO, session.catalog)
		var same: bool = loaded.status == LoadResult.Status.LOADED \
			and SaveCodec.encode(loaded.session, 0, "") == SaveCodec.encode(session, 0, "")
		_failed = _failed or not same
		var size: int = FileAccess.get_file_as_bytes(store.path(SaveStore.Slot.AUTO)).size()
		print("%d｜%d｜%.1f｜%.1f｜%.1f｜%s" % [weeks, size / 1024, first, later, reading, same])
	store.delete(SaveStore.Slot.AUTO)
	DirAccess.remove_absolute(DIRECTORY)
	print("失敗" if _failed else "全部成功")
	quit(1 if _failed else 0)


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


## 執行數次並回傳中位數，單位毫秒。job 回傳是否成功。
func _time(job: Callable, samples: int) -> float:
	var times: Array[int] = []
	for sample: int in samples:
		var start: int = Time.get_ticks_usec()
		var succeeded: bool = job.call()
		times.append(Time.get_ticks_usec() - start)
		_failed = _failed or not succeeded
	times.sort()
	@warning_ignore("integer_division")
	return times[samples / 2] / 1000.0
