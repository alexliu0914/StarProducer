class_name PickyFiles
extends SaveFiles
## 只讓指定的檔案出錯，並記錄移除與寫入過哪些檔案。用來確認某個檔案從頭到尾沒有被碰過。

## 讀取這些檔案時回報錯誤，不回傳內容。
var unreadable: Array[String] = []
## 讀取這些檔案時回報錯誤，但內容正確。只比對內容的程式會誤以為成功。
var read_errors: Array[String] = []
## 移除這些檔案時回報錯誤，檔案留在原處。
var unremovable: Array[String] = []
var removed: Array[String] = []
var written: Array[String] = []


func read(path: String) -> FileContent:
	var content: FileContent = super(path)
	if path.get_file() in unreadable:
		content = FileContent.new()
		content.error = ERR_FILE_CANT_READ
	elif path.get_file() in read_errors:
		content.error = ERR_FILE_CANT_READ
	return content


func write(path: String, bytes: PackedByteArray) -> Error:
	written.append(path.get_file())
	return super(path, bytes)


func remove(path: String) -> Error:
	if path.get_file() in unremovable:
		return ERR_FILE_CANT_WRITE
	removed.append(path.get_file())
	return super(path)
