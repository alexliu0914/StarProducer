class_name PickyFiles
extends SaveFiles
## 只讓指定的檔案出錯，並記錄移除與寫入過哪些檔案。用來確認某個檔案從頭到尾沒有被碰過。

## 讀取這些檔案時回報錯誤，不回傳內容。
var unreadable: Array[String] = []
## 讀取這些檔案時回報錯誤，但內容正確。只比對內容的程式會誤以為成功。
var read_errors: Array[String] = []
## 移除這些檔案時回報錯誤，檔案留在原處。
var unremovable: Array[String] = []
## 寫入這些檔案時回報錯誤，不寫入任何內容。
var unwritable: Array[String] = []
var removed: Array[String] = []
var written: Array[String] = []
## 每一次讀取的檔名，依先後。用來確認同一個檔案沒有被多讀一次。
var reads: Array[String] = []
## 這些檔案被讀過一次之後，內容換成指定的位元組。模擬兩次讀取之間檔案被別人改掉。
var replaced_after_read: Dictionary[String, PackedByteArray] = {}
## 這些檔案被讀過一次之後就讀不到。
var unreadable_after_read: Array[String] = []


func read(path: String) -> FileContent:
	var content: FileContent = super(path)
	var name: String = path.get_file()
	reads.append(name)
	if name in unreadable:
		content = FileContent.new()
		content.error = ERR_FILE_CANT_READ
	elif name in read_errors:
		content.error = ERR_FILE_CANT_READ
	# 這一次讀到的內容不受影響，之後才改變。
	elif replaced_after_read.has(name):
		super.write(path, replaced_after_read[name])
		replaced_after_read.erase(name)
	elif name in unreadable_after_read:
		unreadable_after_read.erase(name)
		unreadable.append(name)
	return content


func write(path: String, bytes: PackedByteArray) -> Error:
	if path.get_file() in unwritable:
		return ERR_FILE_CANT_WRITE
	written.append(path.get_file())
	return super(path, bytes)


func remove(path: String) -> Error:
	if path.get_file() in unremovable:
		return ERR_FILE_CANT_WRITE
	removed.append(path.get_file())
	return super(path)
