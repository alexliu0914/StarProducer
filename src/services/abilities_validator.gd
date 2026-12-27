class_name AbilitiesValidator
extends RefCounted
## 檢查 data/abilities.json：等級門檻、資質機率，以及每一種能力模板是否完整且保有招牌能力。

const VERSION: int = 1
const ROOT_FIELDS: Array[String] = ["version", "generation", "grades", "aptitudes", "templates"]
const APTITUDE_FIELDS: Array[String] = ["id", "name", "weight", "rolls", "keep"]
const TEMPLATE_FIELDS: Array[String] = ["id", "name", "signature", "ranges"]
const LAST_GENERATION: int = 1000
const MAX_ROLLS: int = 20

var _errors: PackedStringArray = []


## 回傳所有錯誤，空陣列代表通過。used 為 opening.json 的人物指定的模板。
static func validate(content: Variant, used: Array) -> PackedStringArray:
	var validator: AbilitiesValidator = AbilitiesValidator.new()
	validator._check_root(content, used)
	return validator._errors


func _check_root(content: Variant, used: Array) -> void:
	if not _has_fields(content, ROOT_FIELDS, "abilities 根節點"):
		return
	_check_int(content["version"], VERSION, VERSION, "version")
	_check_int(content["generation"], Potential.FROM_OLD_SAVE + 1, LAST_GENERATION, "generation")
	_check_grades(content["grades"])
	_check_aptitudes(content["aptitudes"])
	var known: Array[String] = []
	for template: Variant in _list(content["templates"], "templates"):
		if _has_fields(template, TEMPLATE_FIELDS, "templates"):
			_check_id(template["id"], known, "templates")
			_check_template(template)
	for id: Variant in used:
		_check(id is String and id in known, "不存在的能力模板 %s" % str(id))


## 由 0 開始遞增，因此每一個能力值都剛好屬於一個等級。
func _check_grades(value: Variant) -> void:
	var known: Array[String] = []
	var previous: int = -1
	for grade: Variant in _list(value, "grades"):
		if not _has_fields(grade, ["id", "from"] as Array[String], "grades"):
			return
		_check_id(grade["id"], known, "grades")
		if _check_int(grade["from"], 0, Abilities.MAXIMUM, "grades 的 from"):
			_check(int(grade["from"]) > previous and (previous >= 0 or int(grade["from"]) == 0), "grades 必須由 0 開始遞增")
			previous = int(grade["from"])


func _check_aptitudes(value: Variant) -> void:
	var known: Array[String] = []
	var total: int = 0
	for aptitude: Variant in _list(value, "aptitudes"):
		if not _has_fields(aptitude, APTITUDE_FIELDS, "aptitudes"):
			return
		_check_id(aptitude["id"], known, "aptitudes")
		_check(aptitude["name"] is String and aptitude["name"], "aptitudes 的 name 必須是文字")
		_check_int(aptitude["rolls"], 1, MAX_ROLLS, "aptitudes 的 rolls")
		_check(aptitude["keep"] is String and aptitude["keep"] in [Abilities.LOWEST, Abilities.HIGHEST], "aptitudes 的 keep 不正確")
		if _check_int(aptitude["weight"], 1, 100, "aptitudes 的 weight"):
			total += int(aptitude["weight"])
	_check(total == 100, "資質機率的總和必須是 100，實際 %d" % total)


func _check_template(template: Dictionary) -> void:
	var label: String = "模板 %s" % str(template["id"])
	_check(template["name"] is String and template["name"], "%s 的 name 必須是文字" % label)
	if not _has_fields(template["ranges"], Abilities.IDS, "%s 的 ranges" % label):
		return
	var lowest: Dictionary[String, Array] = {}
	for ability: String in Abilities.IDS:
		var span: Variant = template["ranges"][ability]
		var name: String = "%s 的 %s" % [label, ability]
		if not _has_fields(span, ["start", "cap"] as Array[String], name) or not _check_range(span["start"], name + " start") or not _check_range(span["cap"], name + " cap"):
			return
		_check(span["start"][1] <= span["cap"][0], "%s 的初始值可能超過潛力上限" % name)
		lowest[ability] = [int(span["start"][0]), int(span["cap"][0])]
	var signature: Array = _list(template["signature"], "%s 的 signature" % label)
	for ability: Variant in signature:
		if not _check(ability is String and ability in Abilities.IDS, "%s 的招牌能力 %s 不存在" % [label, str(ability)]):
			return
	for ability: String in signature:
		for other: String in Abilities.IDS:
			_check(other in signature or lowest[ability][0] >= lowest[other][0] and lowest[ability][1] >= lowest[other][1], "%s 的招牌能力 %s 保證不了高於 %s 的下限" % [label, ability, other])


func _check_range(value: Variant, label: String) -> bool:
	if not _check(value is Array and (value as Array).size() == 2, "%s 必須是兩個整數" % label):
		return false
	if not _check_int(value[0], 0, Abilities.MAXIMUM, label) or not _check_int(value[1], 0, Abilities.MAXIMUM, label):
		return false
	return _check(value[0] <= value[1], "%s 的範圍顛倒" % label)


func _check_id(value: Variant, known: Array[String], label: String) -> void:
	if _check(value is String and value, "%s 的 id 必須是文字" % label):
		_check(not value in known, "%s 的 id 重複 %s" % [label, value])
		known.append(value)


func _list(value: Variant, label: String) -> Array:
	return value if _check(value is Array and not (value as Array).is_empty(), "%s 必須是非空清單" % label) else []


func _has_fields(value: Variant, fields: Array[String], label: String) -> bool:
	if not _check(value is Dictionary, "%s 必須是物件" % label):
		return false
	return _check((value as Dictionary).has_all(fields) and (value as Dictionary).size() == fields.size(), "%s 的欄位應為 %s，實際 %s" % [label, ", ".join(fields), str((value as Dictionary).keys())])


func _check_int(value: Variant, minimum: int, maximum: int, label: String) -> bool:
	return _check((value is int or value is float and value == floorf(value)) and value >= minimum and value <= maximum, "%s 必須是 %d 到 %d 的整數" % [label, minimum, maximum])


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_errors.append(message)
	return condition
