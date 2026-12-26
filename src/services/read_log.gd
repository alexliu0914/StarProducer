class_name ReadLog
extends RefCounted
## 這台裝置讀過的台詞，跨越每一局遊戲，只用來判斷能不能快轉。不影響任何遊戲狀態。
##
## 以節點與文字內容一起記錄，因此台詞改寫後會重新視為未讀。檔案遺失或損壞時當作都沒讀過。

const DEFAULT_PATH: String = "user://read_log.json"

var _path: String
var _seen: Dictionary[String, bool] = {}
var _is_dirty: bool = false


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	if not FileAccess.file_exists(_path):
		return
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(_path)) == OK and json.data is Array:
		for key: Variant in json.data:
			if key is String:
				_seen[key] = true


func has(step: Story.Step) -> bool:
	return _seen.has(_key(step))


func add(step: Story.Step) -> void:
	_is_dirty = _is_dirty or not has(step)
	_seen[_key(step)] = true


## 寫入失敗時只是下次不能快轉，因此不打斷玩家。
func save() -> void:
	if not _is_dirty:
		return
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		push_warning("已讀紀錄無法寫入：%s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(_seen.keys()))
	_is_dirty = false


static func _key(step: Story.Step) -> String:
	return "%s:%d" % [step.id, step.text.hash()]
