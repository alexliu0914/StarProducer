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
## 封存副本的檔名前段，後面接內容的指紋。玩家清出受保護的槽時建立，之後不再改動，刪除存檔槽時也不移除。
const KEPT: String = ".kept."
## 同一份內容最多嘗試幾個封存檔名。只有前面的名稱都被內容不同的檔案占用時才會用到下一個。
const KEPT_NAMES: int = 16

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
	LoadResult.Status.RETIRED_SCHEMA,
	LoadResult.Status.REJECTED,
]
## 內容已經確定這個版本不會使用的檔案。主檔可以使用時，它們先封存再讓出備份的位置，不擋住之後的存檔。
## 升級不了的舊版檔案也在內：升級的步驟是固定的，同一個檔案再試也是相同的結果，而主檔正常時畫面上看不出槽內有它，玩家沒有地方可以封存。
## 其餘受保護的檔案可能只是暫時讀不到，或要等遊戲更新，留在原處。
const SET_ASIDE: Array[LoadResult.Status] = [LoadResult.Status.REJECTED, LoadResult.Status.RETIRED_SCHEMA, LoadResult.Status.MIGRATION_FAILED]

## 寫入失敗時，剩餘空間低於這個大小就視為空間不足。遠大於一份存檔，因為替換途中同時有新檔、正式檔與備份。
const LOW_SPACE: int = 4 * 1024 * 1024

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
		# 主檔可以使用時，規則讀不出來、版本太舊或升級不了的備份先封存再讓出位置，不可直接丟棄。主檔不能用時整個槽受保護。
		if existing.status in SET_ASIDE and suffix != MAIN and statuses[MAIN] == LoadResult.Status.LOADED:
			if _set_aside(path(slot, suffix)) != OK:
				return _io_error("無法封存受保護的備份", SaveResult.Cause.ORIGINAL)
			existing.status = LoadResult.Status.EMPTY
		if existing.status in PROTECTED:
			# 暫時讀不到的檔案可能稍後就好，和真正受保護的不同。
			var cause: SaveResult.Cause = SaveResult.Cause.UNREADABLE if existing.status == LoadResult.Status.UNREADABLE else SaveResult.Cause.PROTECTED
			return SaveResult.new(SaveResult.Status.PROTECTED, "；".join(existing.errors), cause)
		statuses[suffix] = existing.status
		if _keep_original(slot, suffix, existing) != OK:
			return _io_error("無法保留舊版存檔", SaveResult.Cause.ORIGINAL)
	if _finish_interrupted_save(slot, statuses) != OK:
		return _io_error("無法整理上次中斷的存檔")

	var version: String = ProjectSettings.get_setting("application/config/version")
	var body: Dictionary = SaveCodec.encode(session, int(Time.get_unix_time_from_system()), version)
	var bytes: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)
	var temporary: String = path(slot, TEMPORARY)
	var failure: SaveResult = _write_verified(temporary, bytes, session.catalog)
	if failure == null and _promote(slot, statuses[MAIN]) != OK:
		failure = _io_error("無法替換正式存檔")
	if failure == null:
		_remove_if_exists(path(slot, PREVIOUS))
		return SaveResult.new(SaveResult.Status.SAVED)
	# 既然回報失敗，就不留下可能被讀成新進度的檔案。
	_remove_if_exists(temporary)
	return failure


## 任何一步失敗都先看是不是空間不足，否則玩家會被引導去做同樣會失敗的事。
func _io_error(detail: String, cause: SaveResult.Cause = SaveResult.Cause.WRITE) -> SaveResult:
	var space: int = _files.free_space(_directory)
	return SaveResult.new(SaveResult.Status.IO_ERROR, detail, SaveResult.Cause.NO_SPACE if space >= 0 and space < LOW_SPACE else cause)


## 舊格式的原檔在第一次被新格式取代前另存一份，之後不再改動，刪除存檔槽時也不移除。
## 檔名含原本的版本與內容的指紋，重複執行也只有一份。保存的方式與封存副本相同，見 _keep_copy。
func _keep_original(slot: Slot, suffix: String, existing: LoadResult) -> Error:
	if existing.status != LoadResult.Status.LOADED or existing.schema >= SaveMigrations.CURRENT_SCHEMA:
		return OK
	var original: SaveFiles.FileContent = _files.read(path(slot, suffix))
	if original.error != OK:
		return original.error
	return _keep_copy(original.bytes, path(slot, ".v%d.%s" % [existing.schema, _sha256(original.bytes).left(16)]))


## 遊戲自動清除存檔槽之前使用。玩家沒有要求刪除，因此舊格式的原檔與受保護的檔案必須先保留，保留不下來就不清除。
func clear(slot: Slot, catalog: Catalog) -> Error:
	for suffix: String in SOURCES:
		var existing: LoadResult = _examine(path(slot, suffix), catalog, true)
		var error: Error = _keep(path(slot, suffix)) if existing.status in PROTECTED else _keep_original(slot, suffix, existing)
		if error != OK:
			return error
	return delete(slot)


## 玩家要求清出受保護的槽。槽內每個檔案先各自封存，全部確認無誤後才清除，因此任何一步失敗或中斷，原檔或封存副本至少有一份完整。
## 結果分成三種，見 ArchiveResult.Outcome。清除途中失敗時，已經移除的檔案都有完整的封存副本，再執行一次即可完成。
func archive(slot: Slot) -> ArchiveResult:
	var result: ArchiveResult = ArchiveResult.new()
	for suffix: String in [MAIN, TEMPORARY, BACKUP, PREVIOUS, DAMAGED]:
		if not _files.exists(path(slot, suffix)):
			continue
		result.error = _keep(path(slot, suffix), result.files)
		if result.error != OK:
			result.outcome = ArchiveResult.Outcome.NOT_KEPT
			result.files.clear()
			return result
	result.error = delete(slot)
	if result.error != OK:
		result.outcome = ArchiveResult.Outcome.KEPT_NOT_CLEARED
	return result


## 只看備份，供玩家在主檔受保護時明確選擇較舊的進度。不修改任何檔案，槽仍然受保護。
func load_backup(slot: Slot, catalog: Catalog) -> LoadResult:
	for suffix: String in [BACKUP, PREVIOUS]:
		var result: LoadResult = _examine(path(slot, suffix), catalog)
		if result.status == LoadResult.Status.LOADED:
			result.status = LoadResult.Status.RECOVERED
			result.source = LoadResult.Source.BACKUP
			return result
	return LoadResult.failed(LoadResult.Status.EMPTY, "沒有可用的備份")


class ArchiveResult extends RefCounted:
	enum Outcome {
		CLEARED, ## 每個檔案都已封存，原槽也已清出
		KEPT_NOT_CLEARED, ## 每個檔案都已封存並確認，但原槽還有檔案移除不了。再執行一次即可
		NOT_KEPT, ## 封存沒有完成。原槽完全不變
	}

	var outcome: Outcome = Outcome.CLEARED
	var error: Error = OK
	## 已確認的封存副本檔名。
	var files: PackedStringArray = []


## 封存後移出槽內。封存不成功就不移除。
func _set_aside(file: String) -> Error:
	var error: Error = _keep(file)
	return error if error != OK else _files.remove(file)


## 把檔案原樣封存一份。成功時把副本的檔名加入 names。檔名含完整內容的指紋，因此相同的內容只保存一份。
func _keep(file: String, names: PackedStringArray = []) -> Error:
	var original: SaveFiles.FileContent = _files.read(file)
	if original.error != OK:
		return original.error
	return _keep_copy(original.bytes, file + KEPT + _sha256(original.bytes), names)


## 把內容另存到 base，並重新讀取，確認沒有錯誤而且逐位元組相同。成功時把實際使用的檔名加入 names。
##
## **既有的檔案一律不移除、不覆寫**：讀不到時可能只是暫時的，直接回報失敗；
## 內容不同時可能是上次沒寫完的副本，也可能是別的東西，改用下一個名稱。
func _keep_copy(bytes: PackedByteArray, base: String, names: PackedStringArray = []) -> Error:
	for attempt: int in KEPT_NAMES:
		var kept: String = base if attempt == 0 else "%s.%d" % [base, attempt]
		if _files.exists(kept):
			var existing: SaveFiles.FileContent = _files.read(kept)
			if existing.error != OK:
				return existing.error
			if existing.bytes != bytes:
				continue
		else:
			var error: Error = _files.write(kept, bytes)
			var written: SaveFiles.FileContent = _files.read(kept)
			if error == OK and written.error != OK:
				error = written.error
			if error == OK and written.bytes != bytes:
				error = ERR_FILE_CORRUPT
			if error != OK:
				# 這個名稱剛才還不存在，留下的只會是這一次沒寫好的副本。移除不掉也無妨，下次會改用另一個名稱。
				_remove_if_exists(kept)
				return error
		names.append(kept.get_file())
		return OK
	return ERR_ALREADY_EXISTS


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
		# 版本低於支援的範圍時不解讀內容。它不是損壞，也不是升級失敗。
		if not _migrations.can_upgrade(envelope.schema):
			return LoadResult.failed(LoadResult.Status.RETIRED_SCHEMA,
				"%s：第 %d 版的存檔已經不再支援，目前的格式是第 %d 版" % [name, envelope.schema, SaveMigrations.CURRENT_SCHEMA])
		body = _migrations.upgrade(body, envelope.schema)
		if body.is_empty():
			return LoadResult.failed(LoadResult.Status.MIGRATION_FAILED, "%s：無法從格式 %d 升級" % [name, envelope.schema])
	var result: LoadResult = SaveCodec.decode(body, catalog)
	for index: int in result.errors.size():
		result.errors[index] = "%s：%s" % [name, result.errors[index]]
	# 校驗碼正確但內容不合法，不是檔案損壞：舊格式較可能是遷移程式有錯，目前的格式較可能是規則或資料改動。兩者都保護原檔。
	if result.status == LoadResult.Status.DAMAGED:
		result.status = LoadResult.Status.MIGRATION_FAILED if is_old else LoadResult.Status.REJECTED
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
		return _io_error("寫入失敗，%s" % error_string(error))
	var written: SaveFiles.FileContent = _files.read(file)
	if written.error != OK or written.bytes != bytes:
		return _io_error("重新讀取的內容與寫入不同", SaveResult.Cause.NOT_VERIFIED)
	var result: LoadResult = _parse(written.bytes, catalog, file.get_file())
	if result.status != LoadResult.Status.LOADED:
		return SaveResult.new(SaveResult.Status.INVALID_STATE, "；".join(result.errors), SaveResult.Cause.INVALID_STATE)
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
