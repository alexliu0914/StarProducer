class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 第 10 版是最低支援的版本：第 1 到 9 版的升級步驟已於 2026-12-29 退役，那些存檔會被辨識為不再支援的舊版並受到保護，
## 見 docs/SAVE_SYSTEM.md。目前只有第 10 版到第 11 版一步。
##
## 新增版本時，把 CURRENT_SCHEMA 加 1，並在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。步驟描述的是已發布的舊格式，寫成後不再修改，也不讀取目前的遊戲內容。

const CURRENT_SCHEMA: int = 11
## 第 10 版的每一局都以這三個值開始。第 10 版的存檔沒有記錄它們，升級時補上。
## 這是已發布的舊格式的事實，不可改為讀取目前的遊戲資料，也不可由存檔的現金或帳本推算：
## 那會讓被改過金額的內容得到與自己相符的開局現金，通過原本通不過的檢查。
const SCHEMA_10_FRAME: Dictionary[String, int] = {"starting_cash": 60000, "final_week": 4, "debt_grace_weeks": 1}

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過、而且仍然支援的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {10: _add_frame}


## 第 10 版到第 11 版：加入這一局的前提，其餘內容不變。第 10 版不應該有這個欄位，已經有的話不升級。
static func _add_frame(body: Dictionary) -> Dictionary:
	if body.has("frame"):
		return {}
	var result: Dictionary = body.duplicate()
	result["frame"] = SCHEMA_10_FRAME.duplicate()
	return result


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
