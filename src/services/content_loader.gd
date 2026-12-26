class_name ContentLoader
extends RefCounted
## 讀取靜態內容。errors 不為空時 catalog 為 null。

const OPENING_PATH: String = "res://data/opening.json"

var catalog: Catalog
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
		result.catalog = Catalog.from_data(json.data)
	return result
