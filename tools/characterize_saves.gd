extends SceneTree
## 記錄讀檔對大量輸入的判定，用來確認重構沒有改變行為。
## 用法：tools/characterize_saves.sh <輸出檔>，或 tools/characterize_saves.sh --time
## 直接執行時：godot --headless --path . --script res://tools/characterize_saves.gd -- <輸出檔的絕對路徑> [--only=樣本|--only=samples]
##
## 在修改之前與之後各執行一次。純重構時兩份輸出必須逐位元組相同；改變格式時，以 tools/compare_characterizations.py 比較，
## 只允許版本造成的差異。只使用 SaveStore 與 SaveCodec 的公開介面，
## 因此內部怎麼拆分都不影響這支工具。輸入是 tests/fixtures/saves 的凍結樣本，以及由它們逐欄改壞的內容。
## 加上 --time 時只量測讀取時間，不寫出判定。

const DIRECTORY: String = "res://tests/fixtures/saves"
## 逐欄改壞的樣本：各個階段、兩位人物、每一種談判狀態，以及由舊進度而來的帳本、合約與行程。
const TAMPERED: Array[String] = [
	"schema_10_scouting", "schema_10_talks_every_kind_mu_1", "schema_10_rival_every_kind_yuan_1", "schema_10_signed_mu",
	"schema_10_planning_mu", "schema_10_report_mu", "schema_10_finished_yuan", "schema_10_debt_mu", "schema_10_bankrupt_mu", "schema_10_capped",
	"schema_10_from_1_finished", "schema_10_from_4_signed_45", "schema_10_from_7_planning_mu", "schema_10_from_8_mixed", "schema_10_from_9_overfull_mu",
]
## 文字欄位另外換成的內容，涵蓋每一種階段、停課原因與公式。
const TEXTS: Dictionary[String, Array] = {
	"phase": ["scouting", "planning", "report", "finished"],
	"reason": ["planned", "exhausted", "no_cash", "rent", "locked", "capped", "weekly_limit"],
	"formula": ["", "legacy", "staged", "segmented"],
	"action_id": ["rest", "shift", "vocal", "drama", "rent"],
	"planned_id": ["rest", "shift", "vocal", "drama", ""],
	"stat": ["", "sing", "act", "dance"],
}
const SLOT: SaveStore.Slot = SaveStore.Slot.MANUAL_1

var _catalog: Catalog
var _store: SaveStore = SaveStore.new("user://characterize")
var _lines: PackedStringArray = []


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	_catalog = ContentLoader.load_catalog().catalog
	if arguments.has("--time"):
		_time()
	elif arguments.has("--list"):
		pass
	elif arguments.is_empty():
		printerr("需要輸出檔的路徑")
		quit(1)
		return
	else:
		# 逐欄改壞的案例很多，由 characterize_saves.sh 分成多個程序同時執行。
		var only: String = ""
		for argument: String in arguments:
			if argument.begins_with("--only="):
				only = argument.trim_prefix("--only=")
		if only in ["", "samples"]:
			_record_samples()
		for sample: String in TAMPERED:
			if only in ["", sample]:
				_record_tampering(sample)
		var out: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
		out.store_string("\n".join(_lines) + "\n")
		out.close()
		print("記錄 %d 項判定" % _lines.size())
	if arguments.has("--list"):
		print("\n".join(TAMPERED))
	_store.delete(SLOT)
	DirAccess.remove_absolute("user://characterize")
	quit(0)


func _files() -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIRECTORY):
		# 只取存檔樣本。目錄中還有預期結果的紀錄（expected_from_schema_10.json），它不是存檔。
		if file.begins_with("schema_") and file.ends_with(".json"):
			files.append(file)
	for file: String in DirAccess.get_files_at(DIRECTORY.path_join("retired")):
		if file.ends_with(".json"):
			files.append("retired/" + file)
	files.sort()
	return files


func _load(bytes: PackedByteArray) -> LoadResult:
	DirAccess.make_dir_recursive_absolute("user://characterize")
	var file: FileAccess = FileAccess.open(_store.path(SLOT), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return _store.load_slot(SLOT, _catalog)


func _verdict(result: LoadResult) -> String:
	return "%s\t%s" % [LoadResult.Status.find_key(result.status), " ｜ ".join(result.errors)]


func _sha(text: String) -> String:
	return text.sha256_text().left(16)


## 第 10 版的樣本升級後多出 frame。拿掉它之後，其餘的內容才能與升級之前的紀錄直接比較，
## 而且重新以第 10 版包裝的位元組必須與原檔相同。前提的值是否正確由測試另外確認。
func _comparable(encoded: Dictionary, schema: int) -> Dictionary:
	if schema == 10:
		encoded.erase("frame")
	return encoded


## 每一份樣本：判定、解碼後的完整狀態、再次編碼的位元組、亂數，以及接著玩到結束的結果。
func _record_samples() -> void:
	for file: String in _files():
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(DIRECTORY.path_join(file))
		var result: LoadResult = _load(bytes)
		var line: String = "樣本\t%s\t%s" % [file, _verdict(result)]
		if result.session:
			var session: GameSession = result.session
			var encoded: Dictionary = _comparable(SaveCodec.encode(session, result.saved_at, result.game_version), result.schema)
			line += "\t狀態 %s\t位元組 %s\t亂數 %s" % [_sha(JSON.stringify(encoded)),
				"相同" if SaveEnvelope.pack(result.schema, encoded) == bytes else "不同", session.rng.to_save()]
			if session.state.phase != GameState.Phase.SCOUTING:
				while session.state.phase != GameState.Phase.FINISHED:
					if session.state.phase == GameState.Phase.REPORT:
						session.close_report()
					else:
						session.commit_week(session.state.plan)
				line += "\t結束 %s\t之後的亂數 %s" % [_sha(JSON.stringify(_comparable(SaveCodec.encode(session, 0, ""), result.schema))),
					range(3).map(func(_index: int) -> int: return session.rng.roll(1, 1000000))]
				# 結束後的狀態存檔再讀取，必須被接受而且相同。
				var again: LoadResult = _load(SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, SaveCodec.encode(session, 0, "")))
				line += "\t結束後讀取 %s" % _verdict(again)
		_lines.append(line)


## 逐欄改壞一份樣本，每一種改法記錄一項判定。校驗碼重新計算，因此測到的是內容的檢查。
func _record_tampering(sample: String) -> void:
	var body: Dictionary = SaveEnvelope.unpack(FileAccess.get_file_as_bytes("%s/%s.json" % [DIRECTORY, sample]), 10).body
	var changes: Array[Array] = []
	_collect(body, [], changes)
	for change: Array in changes:
		var copy: Dictionary = body.duplicate(true)
		if not _apply(copy, change[0], change[1], change[2]):
			continue
		var result: LoadResult = _load(SaveEnvelope.pack(10, copy))
		var line: String = "改壞\t%s\t%s\t%s\t%s" % [sample, "/".join(change[0].map(func(key: Variant) -> String: return str(key))), change[3], _verdict(result)]
		if result.session:
			line += "\t狀態 %s" % _sha(JSON.stringify(_comparable(SaveCodec.encode(result.session, 0, ""), result.schema)))
		_lines.append(line)


## 走訪整份內容，列出每一個位置可以做的改動：[路徑, 做法, 新的值, 說明]。
func _collect(value: Variant, path: Array, changes: Array[Array]) -> void:
	if not path.is_empty():
		changes.append([path, "erase", null, "移除"])
	if value is Dictionary:
		changes.append([path, "add", null, "加入未知欄位"])
		for key: Variant in value:
			_collect(value[key], path + [key], changes)
	elif value is Array:
		if not (value as Array).is_empty():
			changes.append([path, "pop", null, "移除最後一項"])
			changes.append([path, "repeat", null, "重複最後一項"])
		for index: int in (value as Array).size():
			_collect(value[index], path + [index], changes)
	elif value is float or value is int:
		for delta: float in [1.0, -1.0]:
			changes.append([path, "set", float(value) + delta, "%+d" % int(delta)])
		changes.append([path, "set", float(value) + 0.5, "加半點"])
		changes.append([path, "set", 1e15, "極大"])
		changes.append([path, "set", str(value), "改成文字"])
	elif value is String:
		changes.append([path, "set", "", "清空"])
		changes.append([path, "set", "不存在", "未知的內容"])
		changes.append([path, "set", 1.0, "改成數字"])
		for text: String in TEXTS.get(str(path[-1]), []):
			if text != value:
				changes.append([path, "set", text, "改成 %s" % text])
	elif value is bool:
		changes.append([path, "set", not value, "反轉"])
	else:
		changes.append([path, "set", 1.0, "空值改成數字"])


func _apply(root: Dictionary, path: Array, how: String, value: Variant) -> bool:
	var parent: Variant = root
	for key: Variant in path.slice(0, -1):
		parent = parent[key]
	var target: Variant = root if path.is_empty() else parent[path[-1]]
	match how:
		"add":
			target["未知欄位"] = 1.0
		"pop":
			(target as Array).pop_back()
		"repeat":
			(target as Array).append((target as Array)[-1])
		"erase":
			if parent is Dictionary:
				(parent as Dictionary).erase(path[-1])
			else:
				(parent as Array).remove_at(path[-1])
		"set":
			parent[path[-1]] = value
	return true


## 讀取並驗證全部第 10 版樣本所需的時間，重複多次取中位數。
func _time() -> void:
	var samples: Array[PackedByteArray] = []
	for file: String in _files():
		if not file.begins_with("retired/"):
			samples.append(FileAccess.get_file_as_bytes(DIRECTORY.path_join(file)))
	# 舊版的內容先升級，量測的才是成功讀取的時間。任何一份讀不出來就停止，不回報沒有意義的數字。
	var bodies: Array[Dictionary] = []
	for bytes: PackedByteArray in samples:
		var envelope: SaveEnvelope = SaveEnvelope.unpack(bytes, SaveMigrations.CURRENT_SCHEMA)
		var body: Dictionary = SaveMigrations.new().upgrade(envelope.body, envelope.schema)
		if SaveCodec.decode(body, _catalog).status != LoadResult.Status.LOADED:
			printerr("第 %d 份樣本讀不出來，無法量測" % bodies.size())
			quit(1)
			return
		bodies.append(body)
	var times: Array[int] = []
	for round: int in 31:
		var start: int = Time.get_ticks_usec()
		for body: Dictionary in bodies:
			SaveCodec.decode(body, _catalog)
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	print("解碼並驗證 %d 份樣本：中位數 %.2f 毫秒，最快 %.2f，最慢 %.2f（31 次）" % [bodies.size(), times[15] / 1000.0, times[0] / 1000.0, times[-1] / 1000.0])
