class_name FaultyFiles
extends SaveFiles
## 在第 fail_at 次檔案操作注入錯誤。

enum Mode {
	ERROR, ## 只有這一次回報失敗，沒有效果
	ERROR_TWICE, ## 連續兩次回報失敗，涵蓋還原步驟也失敗的情況
	CRASH, ## 從這一次起全部沒有效果，等同程式中斷
	TORN_CRASH, ## 同上，但寫入時留下前半段
	SILENT, ## 回報成功，但只寫入前半段
}

var mode: Mode
var fail_at: int
var operations: int = 0
## 有沒有改名到已存在的檔案。各平台行為不同，因此不允許發生。
var overwrote_by_rename: bool = false


func _init(fault_mode: Mode, fault_at: int) -> void:
	mode = fault_mode
	fail_at = fault_at


func was_triggered() -> bool:
	return operations >= fail_at


func read(path: String) -> FileContent:
	if _fails():
		var failed: FileContent = FileContent.new()
		failed.error = ERR_FILE_CANT_READ
		return failed
	return super(path)


func write(path: String, bytes: PackedByteArray) -> Error:
	if _fails():
		if mode == Mode.TORN_CRASH and operations == fail_at or mode == Mode.SILENT:
			super(path, bytes.slice(0, bytes.size() / 2))
		return OK if mode == Mode.SILENT else ERR_FILE_CANT_WRITE
	return super(path, bytes)


func rename(from: String, to: String) -> Error:
	overwrote_by_rename = overwrote_by_rename or FileAccess.file_exists(to)
	return ERR_FILE_CANT_WRITE if _fails() else super(from, to)


func remove(path: String) -> Error:
	return ERR_FILE_CANT_WRITE if _fails() else super(path)


func _fails() -> bool:
	operations += 1
	match mode:
		Mode.ERROR, Mode.SILENT:
			return operations == fail_at
		Mode.ERROR_TWICE:
			return operations in [fail_at, fail_at + 1]
	return operations >= fail_at
