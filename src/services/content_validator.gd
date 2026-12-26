class_name ContentValidator
extends RefCounted
## 檢查 data/opening.json 的結構、型別、範圍、唯一 ID 與外鍵。

const SUPPORTED_VERSION: int = 1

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
const ROOT_LISTS: Array[String] = ["artists", "actions", "auditions", "events"]
const RULE_INTS: Dictionary[String, Array] = {
	"final_week": [1, LAST_WEEK],
	"debt_grace_weeks": [0, LAST_WEEK],
	"exhausted_fatigue": [1, 100],
	"tired_fatigue": [1, 100],
}
const AUDITION_RULE_INTS: Dictionary[String, Array] = {
	"prep_bonus": [0, ABILITY_MAX],
	"prep_max": [0, WeekPlan.SLOT_COUNT],
	"fatigue_divisor": [1, 100],
	"win_fans": [0, MONEY_MAX],
}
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
	"gain_tired": [0, ABILITY_MAX],
	"weekly_limit": [1, WeekPlan.SLOT_COUNT],
}
const TRAINING_FIELDS: Array[String] = ["stat", "gain", "gain_tired"]
const AUDITION_INTS: Dictionary[String, Array] = {
	"week": [1, LAST_WEEK],
	"rival": [0, MONEY_MAX],
	"gross": [0, MONEY_MAX],
}
const EVENT_TRIGGERS: Array[String] = ["week_end"]
const EVENT_CONDITION_INTS: Dictionary[String, Array] = {"week": [1, LAST_WEEK]}
## 允許的事件效果與各自的整數欄位。清單外的效果一律拒絕。
const EFFECT_INTS: Dictionary[String, Dictionary] = {
	"lock_slots": {"week": [1, LAST_WEEK]},
	"audition_bonus": {
		"week": [1, LAST_WEEK],
		"value": [0, ABILITY_MAX],
		"count": [1, WeekPlan.SLOT_COUNT],
	},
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
	_check_unknown_fields(root, ROOT_INTS.keys() + ROOT_LISTS + ["rules"], "根節點")
	_check_ints(root, ROOT_INTS, "根節點")
	for artist: Dictionary in _records(root, "artists"):
		_check_artist(artist)
	var actions: Array[Dictionary] = _records(root, "actions")
	for action: Dictionary in actions:
		_check_action(action)
	_check_rest_action(actions)
	_check_rules(root.get("rules"), actions)
	for audition: Dictionary in _records(root, "auditions"):
		var label: String = _label("auditions", audition)
		_check_unknown_fields(audition, ["id"] + AUDITION_INTS.keys(), label)
		_check_ints(audition, AUDITION_INTS, label)
	for event: Dictionary in _records(root, "events"):
		_check_event(event, actions)


func _check_rules(value: Variant, actions: Array[Dictionary]) -> void:
	if not value is Dictionary or not (value as Dictionary).get("audition") is Dictionary:
		_errors.append("rules：必須是物件，且包含 audition 物件")
		return
	var rules: Dictionary = value
	_check_unknown_fields(rules, ["audition"] + RULE_INTS.keys(), "rules")
	_check_ints(rules, RULE_INTS, "rules")
	var audition: Dictionary = rules["audition"]
	_check_unknown_fields(audition, ["prep_action"] + AUDITION_RULE_INTS.keys(), "rules.audition")
	_check_ints(audition, AUDITION_RULE_INTS, "rules.audition")
	_check_action_reference(audition, "prep_action", actions, "rules.audition")


func _check_artist(artist: Dictionary) -> void:
	var label: String = _label("artists", artist)
	_check_unknown_fields(artist, ["id", "name"] + ARTIST_INTS.keys(), label)
	_check_text(artist, "name", label)
	_check_ints(artist, ARTIST_INTS, label)
	for ability: String in Catalog.ABILITIES:
		var value: Variant = artist.get(ability)
		var cap: Variant = artist.get("cap_" + ability)
		if _is_integer(value) and _is_integer(cap) and value > cap:
			_errors.append("%s：%s 超過上限 cap_%s" % [label, ability, ability])


func _check_action(action: Dictionary) -> void:
	var label: String = _label("actions", action)
	var known: Array = ["id", "stat", "event_only"] + ACTION_INTS.keys() + ACTION_OPTIONAL_INTS.keys()
	_check_unknown_fields(action, known, label)
	_check_ints(action, ACTION_INTS, label)
	for field: String in ACTION_OPTIONAL_INTS:
		if action.has(field):
			_check_ints(action, {field: ACTION_OPTIONAL_INTS[field]}, label)
	if action.has("event_only") and not action["event_only"] is bool:
		_errors.append("%s：event_only 必須是布林值" % label)
	if not action.has_all(TRAINING_FIELDS):
		if TRAINING_FIELDS.any(func(field: String) -> bool: return action.has(field)):
			_errors.append("%s：stat、gain、gain_tired 必須同時存在" % label)
		return
	if not _is_one_of(action["stat"], Catalog.ABILITIES):
		_errors.append("%s：stat 指向不存在的能力 %s" % [label, action["stat"]])
	if _is_integer(action["gain"]) and _is_integer(action["gain_tired"]) and action["gain_tired"] > action["gain"]:
		_errors.append("%s：gain_tired 不可高於 gain" % label)


## 休息是疲勞過高與錢不足時的退路，必須免費、不受限制並能恢復疲勞，否則會永遠卡在強制休息。
func _check_rest_action(actions: Array[Dictionary]) -> void:
	var rest: Dictionary = _find(actions, Catalog.REST)
	if rest.is_empty():
		_errors.append("actions：缺少必要動作 %s" % Catalog.REST)
		return
	var label: String = _label("actions", rest)
	if _is_integer(rest.get("cost")) and rest["cost"] != 0:
		_errors.append("%s：cost 必須為 0" % label)
	if _is_integer(rest.get("fatigue")) and rest["fatigue"] >= 0:
		_errors.append("%s：fatigue 必須小於 0" % label)
	for field: String in ["gross", "weekly_limit", "event_only"] + TRAINING_FIELDS:
		if rest.has(field):
			_errors.append("%s：不可設定 %s" % [label, field])


func _check_event(event: Dictionary, actions: Array[Dictionary]) -> void:
	var label: String = _label("events", event)
	_check_unknown_fields(event, ["id", "trigger", "conditions", "once", "text", "choices"], label)
	_check_text(event, "text", label)
	if not _is_one_of(event.get("trigger"), EVENT_TRIGGERS):
		_errors.append("%s：不支援的 trigger %s" % [label, event.get("trigger")])
	if not event.get("once") is bool:
		_errors.append("%s：once 必須是布林值" % label)
	var conditions: Variant = event.get("conditions")
	if conditions is Dictionary:
		_check_unknown_fields(conditions, EVENT_CONDITION_INTS.keys(), label + ".conditions")
		_check_ints(conditions, EVENT_CONDITION_INTS, label + ".conditions")
	else:
		_errors.append("%s：conditions 必須是物件" % label)
	for choice: Dictionary in _records(event, "choices"):
		var choice_label: String = "%s.%s" % [label, _label("choices", choice)]
		_check_unknown_fields(choice, ["id", "label", "effects"], choice_label)
		_check_text(choice, "label", choice_label)
		if not choice.get("effects") is Array:
			_errors.append("%s：effects 必須是陣列" % choice_label)
			continue
		for effect: Variant in choice["effects"]:
			_check_effect(effect, actions, choice_label)


func _check_effect(value: Variant, actions: Array[Dictionary], label: String) -> void:
	if not value is Dictionary or not _is_one_of((value as Dictionary).get("type"), EFFECT_INTS.keys()):
		_errors.append("%s：不支援的效果 %s" % [label, value])
		return
	var effect: Dictionary = value
	var type: String = effect["type"]
	var known: Array = ["type", "action"] + EFFECT_INTS[type].keys()
	_check_ints(effect, EFFECT_INTS[type], label)
	_check_action_reference(effect, "action", actions, label)
	if type == "lock_slots":
		known.append("slots")
		_check_slots(effect.get("slots"), label)
	_check_unknown_fields(effect, known, label)


func _check_slots(value: Variant, label: String) -> void:
	var slots: Array = value if value is Array else []
	var seen: Dictionary[int, bool] = {}
	for slot: Variant in slots:
		if _is_integer(slot) and slot >= 0 and slot < WeekPlan.SLOT_COUNT:
			seen[int(slot)] = true
	if slots.is_empty() or seen.size() != slots.size():
		_errors.append("%s：slots 必須是 0 到 %d 的不重複格子" % [label, WeekPlan.SLOT_COUNT - 1])


func _check_action_reference(record: Dictionary, field: String, actions: Array[Dictionary], label: String) -> void:
	if _find(actions, record.get(field)).is_empty():
		_errors.append("%s：%s 指向不存在的動作 %s" % [label, field, record.get(field)])


## 找不到時回傳空物件。
func _find(records: Array[Dictionary], id: Variant) -> Dictionary:
	for record: Dictionary in records:
		if id is String and record.get("id") is String and record["id"] == id:
			return record
	return {}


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


## 型別化陣列拿非字串比對會讓引擎報錯，因此先確認型別。
func _is_one_of(value: Variant, allowed: Array) -> bool:
	return value is String and value in allowed


## Godot 的 JSON 解析器會把數字讀成浮點數。
func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


func _label(list_name: String, record: Dictionary) -> String:
	return "%s[%s]" % [list_name, record.get("id", "?")]
