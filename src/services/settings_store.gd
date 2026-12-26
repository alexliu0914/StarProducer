class_name SettingsStore
extends RefCounted
## 裝置端設定。檔案遺失或損壞時退回預設值，不阻擋啟動。

const DEFAULT_PATH: String = "user://settings.json"

var large_text: bool = false
var fullscreen: bool = false

var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


func load_settings() -> void:
	if not FileAccess.file_exists(_path):
		return
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(_path)) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	if saved.get("large_text") is bool:
		large_text = saved["large_text"]
	if saved.get("fullscreen") is bool:
		fullscreen = saved["fullscreen"]


func save_settings() -> Error:
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"large_text": large_text, "fullscreen": fullscreen}))
	return file.get_error()
