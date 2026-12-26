class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 新增版本時，在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。
##
## 步驟描述的是已發布的舊格式，寫成後不再修改，也不讀取目前的遊戲內容。

const CURRENT_SCHEMA: int = 3
## 第 1 版只可能出現的兩位新人，以及各自試演會揭露的能力。
const SCHEMA_1_ABILITIES: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}
## 第 3 版發布時兩位新人認識玩家之前的關係數值。
const SCHEMA_2_START: Dictionary[String, Dictionary] = {
	"mu": {"trust": 25, "preference": 30, "respect": 35, "familiarity": 0, "affinity": 30, "wariness": 60},
	"yuan": {"trust": 30, "preference": 30, "respect": 30, "familiarity": 0, "affinity": 35, "wariness": 45},
}
## 第 2 版的每個探索標記換算成的熟悉度。
const SCHEMA_2_FAMILIARITY: Dictionary[String, int] = {"met": 5, "observed": 5, "talked": 10, "auditioned": 10}

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {1: _add_scouting, 2: _add_relationships}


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
## 不檢查內容是否合法，升級後會經過與新存檔相同的完整驗證。
static func _add_scouting(body: Dictionary) -> Dictionary:
	var signed: String = ""
	var roster: Variant = body.get("roster")
	if roster is Array and not (roster as Array).is_empty() and roster[0] is Dictionary:
		signed = str(roster[0].get("id", ""))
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


## 第 2 版沒有關係數值。從起點開始，並依已完成的探索補上熟悉度，標記、揭露與劇情紀錄都不變。
static func _add_relationships(body: Dictionary) -> Dictionary:
	var scouting: Variant = body.get("scouting")
	if not scouting is Dictionary or not body.get("story") is Dictionary:
		return {}
	body["story"]["skipped"] = []
	for id: String in SCHEMA_2_START:
		var record: Variant = scouting.get(id)
		if not record is Dictionary or not record.get("marks") is Array:
			return {}
		var start: Dictionary = SCHEMA_2_START[id].duplicate()
		for mark: Variant in record["marks"]:
			start["familiarity"] += SCHEMA_2_FAMILIARITY.get(str(mark), 0)
		record["revisits"] = 0
		record["facts"] = []
		record["relationship"] = {"start": start, "events": []}
	return body
