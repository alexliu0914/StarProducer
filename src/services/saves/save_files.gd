class_name SaveFiles
extends RefCounted
## 存檔使用的檔案操作。獨立出來是為了讓測試在任一步注入錯誤。


class FileContent extends RefCounted:
	var error: Error = OK
	var bytes: PackedByteArray


func exists(path: String) -> bool:
	return FileAccess.file_exists(path)


func read(path: String) -> FileContent:
	var content: FileContent = FileContent.new()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		content.error = FileAccess.get_open_error()
		return content
	content.bytes = file.get_buffer(file.get_length())
	if content.bytes.size() != file.get_length():
		content.error = ERR_FILE_CANT_READ
	file.close()
	return content


func write(path: String, bytes: PackedByteArray) -> Error:
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if directory_error != OK:
		return directory_error
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored: bool = file.store_buffer(bytes)
	# 磁碟已滿時，錯誤可能到清空緩衝才出現。
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error if stored or error != OK else ERR_FILE_CANT_WRITE


## 目標必須不存在。覆蓋既有檔案的行為各平台不同，呼叫端不可依賴。
func rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(from, to)


func remove(path: String) -> Error:
	return DirAccess.remove_absolute(path)


## 這個路徑所在磁碟的剩餘位元組。查不到時為 -1。
func free_space(path: String) -> int:
	var directory: DirAccess = DirAccess.open(path)
	return directory.get_space_left() if directory else -1
