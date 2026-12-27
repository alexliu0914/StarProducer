class_name TraitsValidator
extends RefCounted
## 檢查 data/traits.json：每項天賦完整、效果在範圍內、稀有度合計 100%、互斥合理，而且任何情況都抽得到。

const VERSION: int = 1
const ROOT_FIELDS: Array[String] = ["version", "generation", "lowest", "highest", "rarities", "traits"]
const TRAIT_FIELDS: Array[String] = ["id", "name", "kind", "rarity", "category", "icon", "text", "effects", "reveal", "conflicts", "improvable"]
const LAST_GENERATION: int = 1000
## 單項效果的範圍。負面特質不可超過 20%，否則會讓人物難以使用。
const MAX_BONUS: int = 40
const MAX_PENALTY: int = 20
const WHEN_FIELDS: Dictionary[String, String] = {"lesson_from": "count", "lesson_until": "count", "below": "value", "above": "value"}

var _errors: PackedStringArray = []


## 回傳所有錯誤，空陣列代表通過。cores 為每位人物的核心天賦清單。
static func validate(content: Variant, cores: Array) -> PackedStringArray:
	var validator: TraitsValidator = TraitsValidator.new()
	validator._check_root(content)
	# 結構正確才能進一步檢查抽取，否則後面的錯誤沒有意義。
	if validator._errors.is_empty():
		validator._check_draws(Traits.from_data(content), cores)
	return validator._errors


func _check_root(content: Variant) -> void:
	if not _has_fields(content, ROOT_FIELDS, "traits 根節點"):
		return
	_check_int(content["version"], VERSION, VERSION, "version")
	_check_int(content["generation"], TraitSet.FROM_OLD_SAVE + 1, LAST_GENERATION, "generation")
	_check_int(content["lowest"], 1, TraitRules.FULL_PERCENT, "lowest")
	_check_int(content["highest"], TraitRules.FULL_PERCENT, 1000, "highest")
	var rarities: Array[String] = []
	var total: int = 0
	for rarity: Variant in _list(content["rarities"], "rarities"):
		if not _has_fields(rarity, ["id", "name", "weight"] as Array[String], "rarities"):
			return
		_check_id(rarity["id"], rarities, "rarities")
		_check(rarity["name"] is String and rarity["name"], "rarities 的 name 必須是文字")
		if _check_int(rarity["weight"], 1, 100, "rarities 的 weight"):
			total += int(rarity["weight"])
	_check(total == 100, "稀有度機率的總和必須是 100，實際 %d" % total)
	var ids: Array[String] = []
	for item: Variant in _list(content["traits"], "traits"):
		if _has_fields(item, TRAIT_FIELDS, "traits"):
			_check_id(item["id"], ids, "traits")
			_check_trait(item, rarities)
	for item: Variant in _list(content["traits"], "traits"):
		if item is Dictionary and item.get("id") is String and item.get("conflicts") is Array:
			for other: Variant in item["conflicts"]:
				_check(other is String and other in ids and other != item.get("id"), "%s 的互斥天賦 %s 不存在" % [str(item.get("id")), str(other)])


func _check_trait(item: Dictionary, rarities: Array[String]) -> void:
	var label: String = str(item["id"])
	for field: String in ["name", "text", "icon"]:
		_check(item[field] is String and item[field], "%s 的 %s 必須是文字" % [label, field])
	if not _check(item["kind"] is String and Traits.KINDS.has(item["kind"]), "%s 的 kind 不正確" % label):
		return
	var is_random: bool = item["kind"] == "positive"
	_check(item["rarity"] is String and (item["rarity"] in rarities if is_random else item["rarity"] == ""), "%s 的 rarity 不正確" % label)
	_check(item["category"] is String and Traits.CATEGORIES.has(item["category"]), "%s 的 category 不正確" % label)
	_check(item["improvable"] is bool and (not item["improvable"] or item["kind"] == "negative"), "%s 的 improvable 只適用於負面特質" % label)
	_check(item["conflicts"] is Array, "%s 的 conflicts 必須是清單" % label)
	for effect: Variant in _list(item["effects"], "%s 的 effects" % label):
		_check_effect(effect, item["kind"] == "negative", label)
	var reveal: Variant = item["reveal"]
	if not _check(reveal is Dictionary and reveal.get("type") is String and Traits.REVEALS.has(reveal["type"]), "%s 的 reveal 不正確" % label):
		return
	_check((reveal["type"] == "lessons") == (item["kind"] != "core"), "%s：核心天賦由試演或簽約揭露，其餘由訓練揭露" % label)
	if reveal["type"] == "lessons":
		_check_int(reveal.get("count"), 1, 100, "%s 的揭露次數" % label)


func _check_effect(effect: Variant, is_negative: bool, label: String) -> void:
	if not _has_fields(effect, ["abilities", "percent", "when"] as Array[String], "%s 的效果" % label):
		return
	var seen: Array = []
	for ability: Variant in _list(effect["abilities"], "%s 的能力" % label):
		_check(ability is String and ability in Abilities.IDS and not ability in seen, "%s 的能力 %s 不正確" % [label, str(ability)])
		seen.append(ability)
	if is_negative:
		_check_int(effect["percent"], -MAX_PENALTY, -1, "%s 的負面效果" % label)
	else:
		_check_int(effect["percent"], 1, MAX_BONUS, "%s 的效果" % label)
	var when: Variant = effect["when"]
	if _check(when is Dictionary and when.get("type") is String and Traits.WHENS.has(when["type"]), "%s 的生效條件不正確" % label):
		if WHEN_FIELDS.has(when["type"]):
			_check_int(when.get(WHEN_FIELDS[when["type"]]), 1, Abilities.MAXIMUM, "%s 的生效條件" % label)
		_check(when.size() == (2 if WHEN_FIELDS.has(when["type"]) else 1), "%s 的生效條件有多餘的欄位" % label)


## 以最壞的情況估計剩下的選擇，因此任何人物、任何抽取結果都不會無法產生。
func _check_draws(rules: Traits, cores: Array) -> void:
	for owned: Array in cores:
		var core: Array[String] = []
		core.assign(owned)
		if not _check(core.size() == TraitSet.CORES and core[0] != core[1] and core.all(func(id: String) -> bool: return rules.all.has(id) and rules.all[id].kind == Traits.Kind.CORE),
				"核心天賦 %s 必須是 %d 項不同的核心天賦" % [", ".join(core), TraitSet.CORES]):
			continue
		_check(not rules.are_conflicting(core[0], core[1]), "核心天賦 %s 彼此互斥" % ", ".join(core))
		_check(core.filter(func(id: String) -> bool: return rules.all[id].reveal == Traits.Reveal.AUDITION).size() == 1, "核心天賦 %s 必須一項由試演揭露，一項由簽約揭露" % ", ".join(core))
		for rarity: Traits.Rarity in rules.rarities:
			var worst: int = _most_conflicts(rules, Traits.Kind.POSITIVE, Traits.Kind.POSITIVE)
			_check(TraitRules.candidates(rules, Traits.Kind.POSITIVE, rarity.id, core).size() > 1 + worst, "核心為 %s 時，稀有度 %s 可能沒有可抽的天賦" % [", ".join(core), rarity.name])
		var negatives: int = TraitRules.candidates(rules, Traits.Kind.NEGATIVE, "", core).size()
		_check(negatives > TraitSet.POSITIVES * _most_conflicts(rules, Traits.Kind.POSITIVE, Traits.Kind.NEGATIVE), "核心為 %s 時，可能沒有可抽的負面特質" % ", ".join(core))
	for item: Traits.Trait in rules.all.values():
		if item.kind != Traits.Kind.NEGATIVE:
			continue
		for other: Traits.Trait in rules.all.values():
			_check(other.kind == Traits.Kind.NEGATIVE or not _is_opposite(item, other) or rules.are_conflicting(item.id, other.id), "%s 與 %s 的效果相反，必須互斥" % [item.name, other.name])


## 一項 kind 的天賦最多與幾項 against 互斥。
func _most_conflicts(rules: Traits, kind: Traits.Kind, against: Traits.Kind) -> int:
	var most: int = 0
	for item: Traits.Trait in rules.all.values():
		if item.kind == kind and rules.conflicts.has(item.id):
			most = maxi(most, rules.conflicts[item.id].filter(func(id: String) -> bool: return rules.all[id].kind == against).size())
	return most


## 兩者都一直生效，而且只針對同一項能力。
func _is_opposite(first: Traits.Trait, second: Traits.Trait) -> bool:
	return [first, second].all(func(item: Traits.Trait) -> bool: return item.effects.size() == 1 and item.effects[0].when == Traits.When.ALWAYS and item.effects[0].abilities.size() == 1) \
		and first.effects[0].abilities == second.effects[0].abilities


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
