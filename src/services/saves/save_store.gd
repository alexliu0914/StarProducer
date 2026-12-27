class_name SaveStore
extends RefCounted
## 五個存檔槽的讀寫、備份與中斷恢復。流程與檔案配置見 docs/SAVE_SYSTEM.md。
##
## 每次改名的目標都是不存在的檔名，因此不依賴各平台覆蓋檔案的行為。

## AUTO 為簽約後的自動存檔，EXPLORE 為簽約前的探索，兩者互不覆蓋。
enum Slot { AUTO, MANUAL_1, MANUAL_2, MANUAL_3, EXPLORE }

const DEFAULT_DIRECTORY: String = "user://saves"
const FILE_NAMES: Dictionary[Slot, String] = {
	Slot.AUTO: "auto.json",
	Slot.MANUAL_1: "manual_1.json",
	Slot.MANUAL_2: "manual_2.json",
	Slot.MANUAL_3: "manual_3.json",
	Slot.EXPLORE: "explore.json",
}

const MAIN: String = ""
const BACKUP: String = ".bak"
## 寫入中的新檔。
const TEMPORARY: String = ".tmp"
## 替換期間暫放的上一份備份。
const PREVIOUS: String = ".old"
## 最近一次被換下的損壞檔，只供診斷。
const DAMAGED: String = ".damaged"

## 讀檔順序，也是可能含有進度的所有檔案。
const SOURCES: Dictionary[String, LoadResult.Source] = {
	MAIN: LoadResult.Source.MAIN,
	TEMPORARY: LoadResult.Source.INTERRUPTED,
	BACKUP: LoadResult.Source.BACKUP,
	PREVIOUS: LoadResult.Source.BACKUP,
}
## 這些檔案可能有效，只是目前無法使用。不可覆寫，讀檔時也不可改用更舊的進度。
const PROTECTED: Array[LoadResult.Status] = [
	LoadResult.Status.UNREADABLE,
	LoadResult.Status.NEWER_SCHEMA,
	LoadResult.Status.INCOMPATIBLE_CATALOG,
	LoadResult.Status.MIGRATION_FAILED,
]

## 記住的已驗證檔案數。五個槽各有正式檔與備份，其餘為替換中的檔案。
const VERIFIED_LIMIT: int = 20

var _directory: String
var _files: SaveFiles
var _migrations: SaveMigrations
## 已完整驗證過的檔案內容。相同內容不必重複核對，長期存檔才不會越存越慢。
var _verified: PackedStringArray = []


func _init(
	directory: String = DEFAULT_DIRECTORY,
	files: SaveFiles = SaveFiles.new(),
	migrations: SaveMigrations = SaveMigrations.new(),
) -> void:
	_directory = directory
	_files = files
	_migrations = migrations


func path(slot: Slot, suffix: String = MAIN) -> String:
	return _directory.path_join(FILE_NAMES[slot] + suffix)


## 只讀取，不修改任何檔案。
func load_slot(slot: Slot, catalog: Catalog) -> LoadResult:
	var problems: PackedStringArray = []
	var worst: LoadResult.Status = LoadResult.Status.EMPTY
	for suffix: String in SOURCES:
		var result: LoadResult = _examine(path(slot, suffix), catalog)
		result.source = SOURCES[suffix]
		match result.status:
			LoadResult.Status.LOADED:
				if suffix != MAIN:
					result.status = LoadResult.Status.RECOVERED
					result.errors = problems
				return result
			LoadResult.Status.EMPTY:
				if suffix == MAIN:
					problems.append("找不到正式存檔")
			LoadResult.Status.DAMAGED:
				# 沒寫完的新檔屬正常中斷，不代表存檔損壞。
				if suffix != TEMPORARY:
					problems.append_array(result.errors)
					worst = result.status
			_:
				return result
	var failure: LoadResult = LoadResult.new()
	failure.status = worst
	failure.errors = problems
	return failure


func save(slot: Slot, session: GameSession) -> SaveResult:
	var statuses: Dictionary[String, LoadResult.Status] = {}
	for suffix: String in SOURCES:
		var existing: LoadResult = _examine(path(slot, suffix), session.catalog, true)
		if existing.status in PROTECTED:
			return SaveResult.new(SaveResult.Status.PROTECTED, "；".join(existing.errors))
		statuses[suffix] = existing.status
		if _keep_original(slot, suffix, existing) != OK:
			return SaveResult.new(SaveResult.Status.IO_ERROR, "無法保留舊版存檔")
	if _finish_interrupted_save(slot, statuses) != OK:
		return SaveResult.new(SaveResult.Status.IO_ERROR, "無法整理上次中斷的存檔")

	var version: String = ProjectSettings.get_setting("application/config/version")
	var body: Dictionary = SaveCodec.encode(session, int(Time.get_unix_time_from_system()), version)
	var bytes: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)
	var temporary: String = path(slot, TEMPORARY)
	var failure: SaveResult = _write_verified(temporary, bytes, session.catalog)
	if failure == null and _promote(slot, statuses[MAIN]) != OK:
		failure = SaveResult.new(SaveResult.Status.IO_ERROR, "無法替換正式存檔")
	if failure == null:
		_remove_if_exists(path(slot, PREVIOUS))
		return SaveResult.new(SaveResult.Status.SAVED)
	# 既然回報失敗，就不留下可能被讀成新進度的檔案。
	_remove_if_exists(temporary)
	return failure


## 舊格式的原檔在第一次被新格式取代前另存一份，之後不再改動，刪除存檔槽時也不移除。
## 檔名含內容的指紋，因此不會蓋掉另一份原檔，重複執行也只有一份。
func _keep_original(slot: Slot, suffix: String, existing: LoadResult) -> Error:
	if existing.status != LoadResult.Status.LOADED or existing.schema >= SaveMigrations.CURRENT_SCHEMA:
		return OK
	var original: SaveFiles.FileContent = _files.read(path(slot, suffix))
	if original.error != OK:
		return original.error
	var archive: String = path(slot, ".v%d.%s" % [existing.schema, _sha256(original.bytes).left(16)])
	if _files.exists(archive):
		if _files.read(archive).bytes == original.bytes:
			return OK
		_files.remove(archive)
	var error: Error = _files.write(archive, original.bytes)
	return error if error != OK or _files.read(archive).bytes == original.bytes else ERR_FILE_CORRUPT


## 遊戲自動清除存檔槽之前使用。玩家沒有要求刪除，因此舊格式的原檔必須先保留，保留不下來就不清除。
func clear(slot: Slot, catalog: Catalog) -> Error:
	for suffix: String in SOURCES:
		var error: Error = _keep_original(slot, suffix, _examine(path(slot, suffix), catalog, true))
		if error != OK:
			return error
	return delete(slot)


## 刪除整個存檔槽。由舊到新刪除，中斷時不會冒出更早的進度。
func delete(slot: Slot) -> Error:
	for suffix: String in [PREVIOUS, BACKUP, DAMAGED, TEMPORARY, MAIN]:
		var error: Error = _remove_if_exists(path(slot, suffix))
		if error != OK:
			return error
	return OK


## status_only 為真時，曾驗證過的內容直接視為有效，結果不含 session。
func _examine(file: String, catalog: Catalog, status_only: bool = false) -> LoadResult:
	var name: String = file.get_file()
	if not _files.exists(file):
		return LoadResult.failed(LoadResult.Status.EMPTY, "%s：不存在" % name)
	var content: SaveFiles.FileContent = _files.read(file)
	if content.error != OK:
		return LoadResult.failed(LoadResult.Status.UNREADABLE, "%s：無法讀取，%s" % [name, error_string(content.error)])
	if status_only and not content.bytes.is_empty() and _verified.has(_fingerprint(content.bytes, catalog)):
		var known: LoadResult = LoadResult.new()
		known.status = LoadResult.Status.LOADED
		known.schema = SaveMigrations.CURRENT_SCHEMA
		return known
	return _parse(content.bytes, catalog, name)


## 由完整內容計算，任何一個位元組不同就必須重新驗證。
func _fingerprint(bytes: PackedByteArray, catalog: Catalog) -> String:
	return "%d:%s" % [catalog.get_instance_id(), _sha256(bytes)]


func _sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _parse(bytes: PackedByteArray, catalog: Catalog, name: String) -> LoadResult:
	var envelope: SaveEnvelope = SaveEnvelope.unpack(bytes, SaveMigrations.CURRENT_SCHEMA)
	if envelope.status != LoadResult.Status.LOADED:
		return LoadResult.failed(envelope.status, "%s：%s" % [name, envelope.error])
	var body: Dictionary = envelope.body
	var is_old: bool = envelope.schema < SaveMigrations.CURRENT_SCHEMA
	if is_old:
		body = _migrations.upgrade(body, envelope.schema)
		if body.is_empty():
			return LoadResult.failed(LoadResult.Status.MIGRATION_FAILED, "%s：無法從格式 %d 升級" % [name, envelope.schema])
	var result: LoadResult = SaveCodec.decode(body, catalog)
	for index: int in result.errors.size():
		result.errors[index] = "%s：%s" % [name, result.errors[index]]
	# 校驗碼正確但升級後不合法，較可能是遷移程式有錯，因此保護原檔。
	if is_old and result.status == LoadResult.Status.DAMAGED:
		result.status = LoadResult.Status.MIGRATION_FAILED
	result.schema = envelope.schema
	# 舊格式的檔案不記住，存檔時才知道要先保留原檔。
	if result.status == LoadResult.Status.LOADED and not is_old:
		_verified.append(_fingerprint(bytes, catalog))
		if _verified.size() > VERIFIED_LIMIT:
			_verified.remove_at(0)
	return result


## 把上次中斷的替換流程做完，讓槽內回到只有正式檔與備份的狀態，並更新 statuses。
func _finish_interrupted_save(slot: Slot, statuses: Dictionary[String, LoadResult.Status]) -> Error:
	if statuses[MAIN] != LoadResult.Status.LOADED and statuses[TEMPORARY] == LoadResult.Status.LOADED:
		var error: Error = _promote(slot, statuses[MAIN])
		if error != OK:
			return error
		statuses[MAIN] = LoadResult.Status.LOADED
	if statuses[PREVIOUS] == LoadResult.Status.LOADED and statuses[BACKUP] != LoadResult.Status.LOADED:
		var error: Error = _remove_if_exists(path(slot, BACKUP))
		return error if error != OK else _files.rename(path(slot, PREVIOUS), path(slot, BACKUP))
	return _remove_if_exists(path(slot, PREVIOUS))


## 成功時回傳 null。
func _write_verified(file: String, bytes: PackedByteArray, catalog: Catalog) -> SaveResult:
	var error: Error = _remove_if_exists(file)
	if error == OK:
		error = _files.write(file, bytes)
	if error != OK:
		return SaveResult.new(SaveResult.Status.IO_ERROR, "寫入失敗，%s" % error_string(error))
	var written: SaveFiles.FileContent = _files.read(file)
	if written.error != OK or written.bytes != bytes:
		return SaveResult.new(SaveResult.Status.IO_ERROR, "重新讀取的內容與寫入不同")
	var result: LoadResult = _parse(written.bytes, catalog, file.get_file())
	if result.status != LoadResult.Status.LOADED:
		return SaveResult.new(SaveResult.Status.INVALID_STATE, "；".join(result.errors))
	return null


## 把已驗證的新檔換成正式檔。任何一步失敗就倒序還原。
func _promote(slot: Slot, main_status: LoadResult.Status) -> Error:
	var moves: Array[Array] = []
	match main_status:
		LoadResult.Status.LOADED:
			if _files.exists(path(slot, BACKUP)):
				moves.append([path(slot, BACKUP), path(slot, PREVIOUS)])
			moves.append([path(slot), path(slot, BACKUP)])
		LoadResult.Status.DAMAGED:
			var error: Error = _remove_if_exists(path(slot, DAMAGED))
			if error != OK:
				return error
			moves.append([path(slot), path(slot, DAMAGED)])
	moves.append([path(slot, TEMPORARY), path(slot)])
	for index: int in moves.size():
		var error: Error = _files.rename(moves[index][0], moves[index][1])
		if error != OK:
			_undo(moves.slice(0, index))
			return error
	return OK


## 還原途中失敗就停下。繼續做會讓更早的備份蓋掉剛移過去的檔案。
func _undo(moves: Array[Array]) -> void:
	moves.reverse()
	for move: Array in moves:
		if _files.rename(move[1], move[0]) != OK:
			return


func _remove_if_exists(file: String) -> Error:
	return _files.remove(file) if _files.exists(file) else OK
