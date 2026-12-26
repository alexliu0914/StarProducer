class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 新增版本時，在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。
##
## 步驟描述的是已發布的舊格式，寫成後不再修改，也不讀取目前的遊戲內容。

const CURRENT_SCHEMA: int = 2
## 第 1 版只可能出現的兩位新人，以及各自試演會揭露的能力。
const SCHEMA_1_ABILITIES: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {1: _add_scouting}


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


## 第 1 版沒有探索紀錄與競爭公司。未簽約的遊戲從頭探索。
## 已簽約的遊戲視為看過那位藝人的試演，另一位見過面並已加入對手，因此不必重新簽約。
static func _add_scouting(body: Dictionary) -> Dictionary:
	var signed: String = ""
	var roster: Variant = body.get("roster")
	if roster is Array and not (roster as Array).is_empty() and roster[0] is Dictionary:
		signed = str(roster[0].get("id", ""))
		if not SCHEMA_1_ABILITIES.has(signed):
			return {}
	var scouting: Dictionary = {}
	body["rival_id"] = ""
	for id: String in SCHEMA_1_ABILITIES:
		scouting[id] = {"marks": [], "revealed": []}
		if id == signed:
			scouting[id] = {"marks": ["met", "observed", "talked", "auditioned"], "revealed": [SCHEMA_1_ABILITIES[id]]}
		elif signed:
			scouting[id]["marks"] = ["met"]
			body["rival_id"] = id
	body["scouting"] = scouting
	body["story"] = {"read": [], "choices": {}}
	return body
