class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 新增版本時，在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。第 1 版是首個格式，因此目前沒有任何步驟。

const CURRENT_SCHEMA: int = 1

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {}


## 缺少步驟或任何一步失敗時回傳空字典。不修改傳入的內容。
func upgrade(body: Dictionary, from_schema: int, to_schema: int = CURRENT_SCHEMA) -> Dictionary:
	var result: Dictionary = body.duplicate(true)
	for version: int in range(from_schema, to_schema):
		if not _steps.has(version):
			return {}
		result = _steps[version].call(result)
		if result.is_empty():
			return {}
	return result
