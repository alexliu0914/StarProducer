class_name ContentLoader
extends RefCounted
## 讀取靜態內容。data 只有在 errors 為空時才可使用。

const OPENING_PATH: String = "res://data/opening.json"

var data: Dictionary = {}
var errors: PackedStringArray = []


static func load_catalog(path: String = OPENING_PATH) -> ContentLoader:
	var result: ContentLoader = ContentLoader.new()
	if not FileAccess.file_exists(path):
		result.errors.append("找不到檔案 %s" % path)
		return result
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		result.errors.append("JSON 第 %d 行錯誤：%s" % [json.get_error_line(), json.get_error_message()])
		return result
	result.errors = ContentValidator.validate(json.data)
	if result.errors.is_empty():
		result.data = json.data
	return result
