class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 第 10 版是最低支援的版本：第 1 到 9 版的升級步驟已於 2026-12-29 退役，那些存檔會被辨識為不再支援的舊版並受到保護，
## 見 docs/SAVE_SYSTEM.md。目前沒有任何步驟。
##
## 新增版本時，把 CURRENT_SCHEMA 加 1，並在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。步驟描述的是已發布的舊格式，寫成後不再修改，也不讀取目前的遊戲內容。

const CURRENT_SCHEMA: int = 10

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過、而且仍然支援的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {}


## 由這個版本到目前的版本，每一步都有。沒有的版本不再支援，內容不會被解讀。
func can_upgrade(from_schema: int) -> bool:
	for version: int in range(from_schema, CURRENT_SCHEMA):
		if not _steps.has(version):
			return false
	return true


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
