class_name ContentValidator
extends RefCounted
## 檢查 data/opening.json 的結構、型別、範圍、唯一 ID 與外鍵。

const SUPPORTED_VERSION: int = 1
const ABILITIES: Array[String] = ["sing", "act"]
## 強制休息與空格都會使用這個動作。
const FALLBACK_ACTION: String = "rest"

const MONEY_MAX: int = 1_000_000_000
const ABILITY_MAX: int = 1000
const LAST_WEEK: int = 520

## 整數欄位的 [最小值, 最大值]。
const ROOT_INTS: Dictionary[String, Array] = {
	"version": [SUPPORTED_VERSION, SUPPORTED_VERSION],
	"cash": [0, MONEY_MAX],
	"rent": [0, MONEY_MAX],
	"share_percent": [0, 100],
}
const ROOT_LISTS: Array[String] = ["artists", "actions", "auditions"]
const ARTIST_INTS: Dictionary[String, Array] = {
	"age": [18, 120],
	"sing": [0, ABILITY_MAX],
	"act": [0, ABILITY_MAX],
	"cap_sing": [0, ABILITY_MAX],
	"cap_act": [0, ABILITY_MAX],
}
const ACTION_INTS: Dictionary[String, Array] = {
	"cost": [0, MONEY_MAX],
	"fatigue": [-100, 100],
}
const ACTION_OPTIONAL_INTS: Dictionary[String, Array] = {
	"gross": [0, MONEY_MAX],
	"gain": [1, ABILITY_MAX],
}
const AUDITION_INTS: Dictionary[String, Array] = {
	"week": [1, LAST_WEEK],
	"rival": [0, MONEY_MAX],
	"gross": [0, MONEY_MAX],
}

var _errors: PackedStringArray = []


## 回傳所有錯誤，空陣列代表通過。
static func validate(content: Variant) -> PackedStringArray:
	var validator: ContentValidator = ContentValidator.new()
	validator._check_root(content)
	return validator._errors


func _check_root(content: Variant) -> void:
	if not content is Dictionary:
		_errors.append("根節點必須是物件")
		return
	var root: Dictionary = content
	_check_unknown_fields(root, ROOT_INTS.keys() + ROOT_LISTS, "根節點")
	_check_ints(root, ROOT_INTS, "根節點")
	for artist: Dictionary in _records(root, "artists"):
		_check_artist(artist)
	var actions: Array[Dictionary] = _records(root, "actions")
	for action: Dictionary in actions:
		_check_action(action)
	_check_fallback_action(actions)
	for audition: Dictionary in _records(root, "auditions"):
		var label: String = _label("auditions", audition)
		_check_unknown_fields(audition, ["id"] + AUDITION_INTS.keys(), label)
		_check_ints(audition, AUDITION_INTS, label)


func _check_artist(artist: Dictionary) -> void:
	var label: String = _label("artists", artist)
	_check_unknown_fields(artist, ["id", "name"] + ARTIST_INTS.keys(), label)
	_check_text(artist, "name", label)
	_check_ints(artist, ARTIST_INTS, label)
	for ability: String in ABILITIES:
		var value: Variant = artist.get(ability)
		var cap: Variant = artist.get("cap_" + ability)
		if _is_integer(value) and _is_integer(cap) and value > cap:
			_errors.append("%s：%s 超過上限 cap_%s" % [label, ability, ability])


func _check_action(action: Dictionary) -> void:
	var label: String = _label("actions", action)
	var known: Array = ["id", "stat"] + ACTION_INTS.keys() + ACTION_OPTIONAL_INTS.keys()
	_check_unknown_fields(action, known, label)
	_check_ints(action, ACTION_INTS, label)
	for field: String in ACTION_OPTIONAL_INTS:
		if action.has(field):
			_check_ints(action, {field: ACTION_OPTIONAL_INTS[field]}, label)
	if action.has("stat") != action.has("gain"):
		_errors.append("%s：stat 與 gain 必須同時存在" % label)
	if action.has("stat") and not action["stat"] in ABILITIES:
		_errors.append("%s：stat 指向不存在的能力 %s" % [label, action["stat"]])


func _check_fallback_action(actions: Array[Dictionary]) -> void:
	for action: Dictionary in actions:
		if action.get("id") == FALLBACK_ACTION:
			if action.get("cost") != 0:
				_errors.append("actions[%s]：cost 必須為 0" % FALLBACK_ACTION)
			return
	_errors.append("actions：缺少必要動作 %s" % FALLBACK_ACTION)


## 取出清單內的物件，並檢查清單型別與 ID 唯一。
func _records(root: Dictionary, list_name: String) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var list: Variant = root.get(list_name)
	if not list is Array or (list as Array).is_empty():
		_errors.append("%s：必須是非空陣列" % list_name)
		return records
	var seen: Dictionary[String, bool] = {}
	for item: Variant in list:
		if not item is Dictionary:
			_errors.append("%s：每一筆都必須是物件" % list_name)
			continue
		var record: Dictionary = item
		records.append(record)
		if _check_text(record, "id", list_name):
			var id: String = record["id"]
			if seen.has(id):
				_errors.append("%s：ID 重複 %s" % [list_name, id])
			seen[id] = true
	return records


func _check_text(record: Dictionary, field: String, label: String) -> bool:
	var value: Variant = record.get(field)
	if value is String and not (value as String).strip_edges().is_empty():
		return true
	_errors.append("%s：%s 必須是非空字串" % [label, field])
	return false


func _check_ints(record: Dictionary, limits: Dictionary, label: String) -> void:
	for field: String in limits:
		var value: Variant = record.get(field)
		var minimum: int = limits[field][0]
		var maximum: int = limits[field][1]
		if not _is_integer(value):
			_errors.append("%s：%s 必須是整數" % [label, field])
		elif value < minimum or value > maximum:
			_errors.append("%s：%s 必須介於 %d 到 %d" % [label, field, minimum, maximum])


func _check_unknown_fields(record: Dictionary, known: Array, label: String) -> void:
	for field: Variant in record:
		if not field in known:
			_errors.append("%s：未知欄位 %s" % [label, field])


## Godot 的 JSON 解析器會把數字讀成浮點數。
func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


func _label(list_name: String, record: Dictionary) -> String:
	return "%s[%s]" % [list_name, record.get("id", "?")]
