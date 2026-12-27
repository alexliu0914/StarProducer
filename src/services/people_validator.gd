class_name PeopleValidator
extends RefCounted
## 檢查 data/people.json：權重、合約條款、忠誠度、做法清單，以及每位新人的人格是否完整。

const VERSION: int = 1
const ROOT_FIELDS: Array[String] = ["version", "score_weights", "repeat_percent", "taper_room", "repair_percent", "setback_trust", "start_over", "talks", "current_terms", "contract_terms", "loyalty", "approaches", "people"]
const PERSON_FIELDS: Array[String] = ["artist", "initial", "profile", "facts", "reactions", "promises"]
const TALKS_FIELDS: Array[String] = ["counters", "second_chance", "patience"]
const TERMS_FIELDS: Array[String] = ["id", "label", "share_bands", "talk_styles"]
const STYLE_FIELDS: Array[String] = ["gaps", "open_axis", "open_until", "meet_step", "meet_step_planned", "plan_step", "vague_strain", "greedy_over"]
const REACTION_FIELDS: Array[String] = ["after", "setback", "change"]
## 單次互動的最大變化，避免一句話就決定整段關係。
const MAX_CHANGE: int = 30
const SHARE_STEP: int = 5
## 一次誠意最多增加的評價。
const MAX_START_OVER: int = 10
## 雙方都要分得到。
const SHARE_MIN: int = 5
const SHARE_MAX: int = 95

var _errors: PackedStringArray = []
var _approaches: Array[String] = []
## 帶有 promise 分類的做法。
var _promises: Array[String] = []


## 回傳所有錯誤，空陣列代表通過。artists 為 opening.json 的新人 ID。
static func validate(content: Variant, artists: Array[String]) -> PackedStringArray:
	var validator: PeopleValidator = PeopleValidator.new()
	validator._check_root(content, artists)
	return validator._errors


func _check_root(content: Variant, artists: Array[String]) -> void:
	if not _has_fields(content, ROOT_FIELDS, [], "people 根節點"):
		return
	var root: Dictionary = content
	_check_int(root["version"], VERSION, VERSION, "version")
	if _check_axes(root["score_weights"], 0, 100, true, "score_weights"):
		var total: int = 0
		for weight: float in root["score_weights"].values():
			total += int(weight)
		_check(total == 100, "score_weights 的總和必須是 100，實際 %d" % total)
	_check_repeat(root["repeat_percent"])
	_check_int(root["taper_room"], 1, People.AXIS_MAX, "taper_room")
	_check_int(root["repair_percent"], 0, 100, "repair_percent")
	_check_int(root["setback_trust"], 1, People.AXIS_MAX, "setback_trust")
	_check_start_over(root)
	if _has_fields(root["talks"], TALKS_FIELDS, [], "talks"):
		for field: String in TALKS_FIELDS:
			_check_int(root["talks"][field], 1, 10, "talks 的 %s" % field)
	_check_terms(root, artists)
	_check_loyalty(root["loyalty"])
	_check_approaches(root["approaches"])
	var found: Array[String] = []
	for person: Variant in _list(root["people"], "people"):
		if _has_fields(person, PERSON_FIELDS, [], "people"):
			_check(person["artist"] is String and person["artist"] in artists, "不存在的新人 %s" % str(person["artist"]))
			_check(not str(person["artist"]) in found, "%s 的人格重複" % str(person["artist"]))
			found.append(str(person["artist"]))
			_check_person(person)
	for artist: String in artists:
		_check(artist in found, "%s 沒有人格資料" % artist)


## 效果只能越來越弱，否則重複同一招會更划算。
func _check_repeat(value: Variant) -> void:
	var previous: int = 100
	for percent: Variant in _list(value, "repeat_percent"):
		if _check_int(percent, 0, 100, "repeat_percent"):
			_check(int(percent) <= previous, "repeat_percent 必須由大到小")
			previous = int(percent)


## 每一項都要變好，而且一次不可跨過超過一個分成門檻，否則得罪人再補救會比好好相處划算。
func _check_start_over(root: Dictionary) -> void:
	if not _check_axes(root["start_over"], -MAX_CHANGE, MAX_CHANGE, true, "start_over") or not root["score_weights"] is Dictionary:
		return
	var gain: int = 0
	for axis: String in People.AXES:
		var better: int = -int(root["start_over"][axis]) if axis == People.WARINESS else int(root["start_over"][axis])
		_check(better >= 0, "start_over 的 %s 必須變好" % axis)
		gain += better * int(root["score_weights"].get(axis, 0))
	_check(gain >= 100 and gain <= MAX_START_OVER * 100, "start_over 必須讓評價增加 1 到 %d 分" % MAX_START_OVER)


func _check_terms(root: Dictionary, artists: Array[String]) -> void:
	var found: Array[String] = []
	var refusals: Dictionary[int, bool] = {}
	for terms: Variant in _list(root["contract_terms"], "contract_terms"):
		if not _has_fields(terms, TERMS_FIELDS, [], "contract_terms") \
				or not _check(_is_text(terms["id"]) and _is_text(terms["label"]), "contract_terms 的 id 與 label 必須是文字"):
			continue
		_check(not terms["id"] in found, "條款重複 %s" % terms["id"])
		found.append(terms["id"])
		var willing: int = _check_bands(terms["share_bands"])
		refusals[willing] = true
		if _has_fields(terms["talk_styles"], artists, [], "%s 的 talk_styles" % terms["id"]):
			for artist: String in artists:
				_check_style(terms["talk_styles"][artist], root["talks"], "%s 的 %s" % [terms["id"], artist])
	_check(root["current_terms"] is String and root["current_terms"] in found, "current_terms 不存在 %s" % str(root["current_terms"]))
	# 改用新條款時，願意談的人才不會忽然變成拒絕。
	_check(refusals.size() <= 1, "每套條款開始願意談的評價必須相同")


## 讓利越多，忠誠度越高。必須包含沒有讓利的情況。
func _check_loyalty(value: Variant) -> void:
	if not _has_fields(value, ["initial", "concessions"], [], "loyalty") or not _check_int(value["initial"], 0, LoyaltyRules.MAXIMUM, "loyalty 的 initial"):
		return
	var gap: int = SHARE_MAX + 1
	var bonus: int = LoyaltyRules.MAXIMUM - int(value["initial"]) + 1
	for item: Variant in _list(value["concessions"], "concessions"):
		if not _has_fields(item, ["gap", "bonus"], [], "concessions") or not _check_int(item["gap"], 0, SHARE_MAX, "concessions 的 gap") \
				or not _check_int(item["bonus"], 0, LoyaltyRules.MAXIMUM, "concessions 的 bonus"):
			return
		_check(int(item["gap"]) < gap and int(item["bonus"]) < bonus, "concessions 必須由多到少，而且加上 initial 不可超過 %d" % LoyaltyRules.MAXIMUM)
		gap = int(item["gap"])
		bonus = int(item["bonus"])
	_check(gap == 0, "concessions 最後一項的 gap 必須是 0")


## 必須由高到低並包含 0 分，任何評價才都有結果。回傳開始願意談的評價。
func _check_bands(value: Variant) -> int:
	var score: int = People.AXIS_MAX + 1
	var share: int = SHARE_MAX + 1
	var willing: int = 0
	for band: Variant in _list(value, "share_bands"):
		if not _has_fields(band, ["score", "company_share"], [], "share_bands") \
				or not _check_int(band["score"], 0, People.AXIS_MAX, "share_bands 的 score") \
				or not _check_int(band["company_share"], 0, SHARE_MAX, "share_bands 的 company_share"):
			return willing
		var next: int = int(band["company_share"])
		_check(int(band["score"]) < score and next < share, "share_bands 必須由高到低")
		_check(next == People.REFUSED or (next >= SHARE_MIN and next % SHARE_STEP == 0),
			"分成 %d 必須是 0，或 %d 到 %d 之間 %d 的倍數" % [next, SHARE_MIN, SHARE_MAX, SHARE_STEP])
		score = int(band["score"])
		share = next
		if next != People.REFUSED:
			willing = score
	_check(score == 0, "share_bands 最後一項的 score 必須是 0")
	return willing


func _check_approaches(value: Variant) -> void:
	for approach: Variant in _list(value, "approaches"):
		if not _has_fields(approach, ["id", "label"], ["tags"], "approaches"):
			continue
		if not _check(_is_text(approach["id"]) and _is_text(approach["label"]), "approaches 的 id 與 label 必須是文字"):
			continue
		_check(not approach["id"] in _approaches, "做法重複 %s" % approach["id"])
		_approaches.append(approach["id"])
		if approach.has("tags"):
			for tag: Variant in _list(approach["tags"], "%s 的 tags" % approach["id"]):
				_check(tag is String and tag in People.TAGS, "%s：不存在的分類 %s" % [approach["id"], tag])
			if People.PROMISE in approach["tags"]:
				_promises.append(approach["id"])
	_check(People.OVERREACH in _approaches, "approaches 缺少談判破裂使用的 %s" % People.OVERREACH)


func _check_person(person: Dictionary) -> void:
	var label: String = str(person["artist"])
	_check_talks(person, label)
	_check_axes(person["initial"], 0, People.AXIS_MAX, true, "%s 的 initial" % label)
	if _has_fields(person["profile"], People.PROFILE_FIELDS, [], "%s 的 profile" % label):
		for field: String in People.PROFILE_FIELDS:
			for text: Variant in _list(person["profile"][field], "%s 的 %s" % [label, field]):
				_check(_is_text(text), "%s 的 %s 必須是文字" % [label, field])
	var facts: Array[String] = []
	for fact: Variant in _list(person["facts"], "%s 的 facts" % label):
		if _has_fields(fact, ["id", "text"], [], "%s 的 facts" % label) \
				and _check(_is_text(fact["id"]) and _is_text(fact["text"]), "%s 的情報必須是文字" % label):
			_check(not fact["id"] in facts, "%s 的情報重複 %s" % [label, fact["id"]])
			facts.append(fact["id"])
	if _has_fields(person["reactions"], _approaches, [], "%s 的 reactions" % label):
		for approach: String in _approaches:
			_check_reactions(person["reactions"][approach], "%s 對 %s" % [label, approach])


## 每一種承諾都要有寫在合約上的說法。
func _check_talks(person: Dictionary, label: String) -> void:
	if _has_fields(person["promises"], _promises, [], "%s 的 promises" % label):
		for approach: String in _promises:
			_check(_is_text(person["promises"][approach]), "%s 的 promises 必須是文字" % label)


## 開價離上限再遠，說明規劃之後也必須能在一輪的次數內談到上限。
func _check_style(value: Variant, talks: Variant, label: String) -> void:
	if not _has_fields(value, STYLE_FIELDS, [], label):
		return
	var style: Dictionary = value
	_check(style["open_axis"] is String and style["open_axis"] in People.AXES and style["open_axis"] != People.WARINESS, "%s 的 open_axis 必須是越高越好的關係數值" % label)
	_check_int(style["open_until"], 0, People.AXIS_MAX, "%s 的 open_until" % label)
	_check_steps(style["meet_step"], "%s 的 meet_step" % label)
	_check_steps(style["meet_step_planned"], "%s 的 meet_step_planned" % label)
	_check_steps(style["plan_step"], "%s 的 plan_step" % label)
	_check_int(style["vague_strain"], 0, 10, "%s 的 vague_strain" % label)
	_check_steps(style["greedy_over"], "%s 的 greedy_over" % label)
	var previous: int = 0
	for gap: Variant in _list(style["gaps"], "%s 的 gaps" % label):
		if _check_steps(gap, "%s 的 gaps" % label):
			_check(int(gap) >= previous, "%s 的 gaps 必須由小到大" % label)
			previous = int(gap)
	if _errors.is_empty():
		_check(previous <= int(style["plan_step"]) * int(talks["counters"]), "%s 說明規劃之後仍談不到上限" % label)


func _check_steps(value: Variant, label: String) -> bool:
	return _check_int(value, SHARE_STEP, SHARE_MAX, label) and _check(int(value) % SHARE_STEP == 0, "%s 必須是 %d 的倍數" % [label, SHARE_STEP])


func _check_reactions(value: Variant, label: String) -> void:
	var reactions: Array = _list(value, label)
	for index: int in reactions.size():
		var reaction: Variant = reactions[index]
		if not _has_fields(reaction, ["change"], REACTION_FIELDS, label):
			continue
		if _check_axes(reaction["change"], -MAX_CHANGE, MAX_CHANGE, false, "%s 的 change" % label):
			_check_offence(reaction["change"], label)
		if reaction.has("after"):
			for approach: Variant in _list(reaction["after"], "%s 的 after" % label):
				_check(approach is String and approach in _approaches, "%s：不存在的做法 %s" % [label, approach])
		_check(not reaction.has("setback") or reaction["setback"] is bool, "%s：setback 必須是布林值" % label)
		# 沒有條件的反應之後永遠用不到，而最後一項必須沒有條件，才保證一定有反應。
		var conditional: bool = (reaction as Dictionary).size() > 1
		_check(conditional == (index < reactions.size() - 1), "%s：只有最後一種反應不可有條件" % label)


## 讓人失望的反應不可同時帶來任何好處，否則得罪人會變成一種攻略。
func _check_offence(change: Dictionary, label: String) -> void:
	if change.get("trust", 0) >= 0:
		return
	for axis: String in change:
		_check(change[axis] > 0 if axis == People.WARINESS else change[axis] < 0, "%s：信任下降時 %s 不可變好" % [label, axis])


## complete 為真時，六項都必須填寫。
func _check_axes(value: Variant, minimum: int, maximum: int, complete: bool, label: String) -> bool:
	if not _has_fields(value, People.AXES if complete else [], People.AXES, label):
		return false
	var valid: bool = true
	for axis: String in value:
		valid = _check_int(value[axis], minimum, maximum, "%s 的 %s" % [label, axis]) and valid
	return valid


func _has_fields(value: Variant, required: Array, optional: Array, label: String) -> bool:
	if not _check(value is Dictionary, "%s 必須是物件" % label):
		return false
	var valid: bool = true
	for field: String in required:
		valid = _check((value as Dictionary).has(field), "%s 缺少 %s" % [label, field]) and valid
	for field: Variant in value:
		valid = _check(field in required or field in optional, "%s 有未知欄位 %s" % [label, field]) and valid
	return valid


func _list(value: Variant, label: String) -> Array:
	return value if _check(value is Array and not (value as Array).is_empty(), "%s 必須是非空清單" % label) else []


func _check_int(value: Variant, minimum: int, maximum: int, label: String) -> bool:
	return _check((value is int or value is float) and value == floorf(value) and value >= minimum and value <= maximum,
		"%s 必須是 %d 到 %d 的整數" % [label, minimum, maximum])


func _is_text(value: Variant) -> bool:
	return value is String and not (value as String).strip_edges().is_empty()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_errors.append(message)
	return condition
