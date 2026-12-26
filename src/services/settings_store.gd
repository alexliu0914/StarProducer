class_name SettingsStore
extends RefCounted
## 裝置端設定。檔案遺失或損壞時退回預設值，不阻擋啟動。

const DEFAULT_PATH: String = "user://settings.json"
## 名稱與每秒字數。0 代表整句直接顯示。
const TEXT_SPEEDS: Array[Array] = [["慢", 18.0], ["標準", 32.0], ["快", 64.0], ["立即", 0.0]]
const DEFAULT_SPEED: int = 1

var large_text: bool = false
var fullscreen: bool = false
## TEXT_SPEEDS 的索引。
var text_speed: int = DEFAULT_SPEED
## 轉場效果。為 false 時立即切換。
var soft_transitions: bool = true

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
	var speed: Variant = saved.get("text_speed")
	if speed is float and speed == floorf(speed) and speed >= 0 and speed < TEXT_SPEEDS.size():
		text_speed = int(speed)
	if saved.get("soft_transitions") is bool:
		soft_transitions = saved["soft_transitions"]


func save_settings() -> Error:
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"large_text": large_text, "fullscreen": fullscreen, "text_speed": text_speed, "soft_transitions": soft_transitions,
	}))
	return file.get_error()
