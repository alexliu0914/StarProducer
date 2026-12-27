class_name StoryValidator
extends RefCounted
## 檢查 data/story.json：結構、唯一 ID、參照、白名單條件與效果，以及每條路線都會結束。

const VERSION: int = 1
const SCENE_FIELDS: Array[String] = ["id", "artist", "action", "daily", "when", "place", "next_scene", "nodes"]
const IMPRESSION_FIELDS: Array[String] = ["artist", "when", "text"]
const NODE_FIELDS: Array[String] = ["id", "speaker", "expression", "name", "offstage", "text", "when", "effects", "once", "choices", "next", "exit"]
const CHOICE_FIELDS: Array[String] = ["id", "label", "when", "next", "exit", "effects"]
## 每種條件與效果除了 type 以外的必要欄位。條件另可加上 is。
const CONDITION_FIELDS: Dictionary[String, Array] = {
	"mark": ["artist", "mark"],
	"chose": ["node", "option"],
	"read": ["node"],
	"signed": ["artist"],
	"rival": ["artist"],
	"did": ["artist", "approach"],
	"order": ["artist", "first", "then"],
	"setback": ["artist"],
	"repaired": ["artist"],
	"relation": ["artist", "axis", "at_least"],
	"fact": ["artist", "fact"],
	"visits": ["artist", "at_least"],
	"passed": ["node", "at_least"],
	"away": ["artist", "at_least"],
	"hurt_by": ["artist", "approach"],
	"refused": ["artist"],
	"can_start_over": ["artist"],
	"offer": ["artist", "at_least"],
	"asked": ["artist", "at_least"],
	"last_move": ["artist", "move"],
	"talks": ["artist", "state"],
	"loyalty": ["artist", "at_least"],
}
const EFFECT_FIELDS: Dictionary[String, Array] = {
	"mark": ["artist", "mark"],
	"reveal": ["artist", "ability"],
	"act": ["artist", "approach"],
	"learn": ["artist", "fact"],
	"start_over": ["artist"],
}
## 台詞中可用的代換文字。另有 {ago:節點}，換成讀到該節點是多久以前。
const PLACEHOLDERS: Array[String] = ["age", "rival", "other", "sing", "act", "dance", "charm", "speech", "create"]
## 談判中的分成。開始談之前沒有意義，因此只能用在這些行動。
const SHARE_WORDS: Array[String] = [SpokenText.OFFER, SpokenText.THEIRS]
const TALKS_ACTIONS: Array[String] = [Story.TERMS, Story.CONCERN, Story.DIRECTION, Story.REPLY, Story.PAUSE, Story.END_TALKS]
const TABLE: String = "table"
const MAX_CHOICES: int = 4
## 畫面提供這些行動時，必定成立的條件。
const REQUIRED: Dictionary[String, Dictionary] = {
	Story.MEET: {"type": "mark", "mark": "met", "is": false},
	Story.AUDITION: {"type": "mark", "mark": "talked"},
	Story.INVITE: {"type": "mark", "mark": "auditioned"},
	Story.SIGNED: {"type": "signed"},
	Story.REFUSE: {"type": "refused"},
}
## 工作室與 data/world.json 的地點。
const PLACES: Array[String] = [Story.STUDIO, "riverside", "theatre"]

var _errors: PackedStringArray = []
var _catalog: Catalog
## 節點 ID 對應它的選項 ID。
var _nodes: Dictionary[String, Array] = {}
var _scenes: Dictionary[String, Dictionary] = {}
## 節點 ID 對應它所在的場景。
var _scene_of: Dictionary[String, Dictionary] = {}


## 回傳所有錯誤，空陣列代表通過。
static func validate(content: Variant, catalog: Catalog) -> PackedStringArray:
	var validator: StoryValidator = StoryValidator.new()
	validator._catalog = catalog
	validator._check_root(content)
	return validator._errors


func _check_root(content: Variant) -> void:
	if not content is Dictionary or not (content as Dictionary).get("scenes") is Array:
		_errors.append("根節點必須是物件，且包含 scenes 清單")
		return
	_unknown(content, ["version", "scenes", "impressions", "stances"], "根節點")
	var version: Variant = content.get("version")
	if not (version is int or version is float) or version != VERSION:
		_errors.append("version 必須是 %d" % VERSION)
	# 先收集所有 ID，條件才能指向後面的節點。
	for scene: Variant in content["scenes"]:
		if _collect(scene):
			_scenes[scene["id"]] = scene
	if not _errors.is_empty():
		return
	for scene: Dictionary in _scenes.values():
		_check_scene(scene)
	if _errors.is_empty():
		for scene: Dictionary in _scenes.values():
			_check_remembered(scene)
		_check_remarks(content.get("impressions", []), "impressions", ["relation", "offer"])
		_check_remarks(content.get("stances", []), "stances", [])
		for artist: String in _catalog.artists:
			if not (content.get("stances", []) as Array).any(func(stance: Variant) -> bool: return stance is Dictionary and stance.get("artist") == artist and not stance.has("when")):
				_errors.append("%s 的 stances 需要一個沒有條件的說法" % artist)
		_check_scene_chains()
		_check_actions()
	# 接續的場景沒有循環時，才能一路走到最後。
	if _errors.is_empty():
		for scene: Dictionary in _scenes.values():
			_check_way_back(scene)


func _collect(scene: Variant) -> bool:
	if not scene is Dictionary or not _is_text(scene.get("id")):
		_errors.append("每個場景都必須是有 id 的物件")
		return false
	if _scenes.has(scene["id"]):
		_errors.append("場景 ID 重複 %s" % scene["id"])
	if not scene.get("nodes") is Array or (scene["nodes"] as Array).is_empty():
		_errors.append("%s：nodes 必須是非空清單" % scene["id"])
		return false
	for node: Variant in scene["nodes"]:
		if not node is Dictionary or not _is_text(node.get("id")):
			_errors.append("%s：每個節點都必須是有 id 的物件" % scene["id"])
			return false
		if _nodes.has(node["id"]) or node["id"] == Story.END:
			_errors.append("節點 ID 重複或不可使用 %s" % node["id"])
		var options: Array = []
		if node.has("choices"):
			if not node["choices"] is Array or (node["choices"] as Array).size() < 2 or (node["choices"] as Array).size() > MAX_CHOICES:
				_errors.append("%s：choices 必須有 2 到 %d 個選項" % [node["id"], MAX_CHOICES])
				return false
			for choice: Variant in node["choices"]:
				if not choice is Dictionary or not _is_text(choice.get("id")) or choice["id"] in options:
					_errors.append("%s：選項必須有不重複的 id" % node["id"])
					return false
				options.append(choice["id"])
		_nodes[node["id"]] = options
		_scene_of[node["id"]] = scene
	return true


func _check_scene(scene: Dictionary) -> void:
	var label: String = scene["id"]
	_unknown(scene, SCENE_FIELDS, label)
	_check_artist(scene, label)
	if not scene.get("action") is String or not scene["action"] in Story.ACTIONS:
		_errors.append("%s：不支援的 action %s" % [label, scene.get("action")])
	if scene.has("next_scene"):
		if not scene["next_scene"] is String or not _scenes.has(scene["next_scene"]):
			_errors.append("%s：next_scene 指向不存在的場景 %s" % [label, scene["next_scene"]])
		elif str(_scenes[scene["next_scene"]].get("artist")) != str(scene.get("artist")):
			_errors.append("%s：next_scene 必須是同一位新人" % label)
	_check_conditions(scene, label)
	if str(scene.get("action")) == Story.CHAINED and scene.has("when"):
		_errors.append("%s：接續的場景一定會播放，不可設定 when" % label)
	if scene.has("daily") and not scene["daily"] is bool:
		_errors.append("%s：daily 必須是布林值" % label)
	if scene.has("place") and (not scene["place"] is String or not scene["place"] in PLACES):
		_errors.append("%s：不存在的地點 %s" % [label, scene["place"]])
	if scene["nodes"].all(func(node: Dictionary) -> bool: return node.has("when") or node.has("once")):
		_errors.append("%s：至少要有一個沒有條件的節點，否則可能沒有任何台詞" % label)
	var order: Array = scene["nodes"].map(func(node: Dictionary) -> String: return node["id"])
	for index: int in order.size():
		_check_node(scene["nodes"][index], index, order, scene)


func _check_node(node: Dictionary, index: int, order: Array, scene: Dictionary) -> void:
	var label: String = node["id"]
	_unknown(node, NODE_FIELDS, label)
	if not node.get("speaker") is String or not node["speaker"] in [Story.NARRATOR, Story.PLAYER, Story.GUEST, str(scene.get("artist"))]:
		_errors.append("%s：speaker 必須是 %s、%s、%s 或場景的新人" % [label, Story.NARRATOR, Story.PLAYER, Story.GUEST])
	if node.has("name") != (str(node.get("speaker")) == Story.GUEST) or (node.has("name") and not _is_text(node["name"])):
		_errors.append("%s：客串角色必須有 name，其他說話者不可有" % label)
	if node.has("offstage") and not node["offstage"] is bool:
		_errors.append("%s：offstage 必須是布林值" % label)
	if not node.get("expression") is String or not node["expression"] in Story.EXPRESSIONS:
		_errors.append("%s：不支援的 expression %s" % [label, node.get("expression")])
	if not _is_text(node.get("text")):
		_errors.append("%s：text 必須是非空文字" % label)
	else:
		for found: RegExMatch in RegEx.create_from_string("\\{([^}]*)\\}").search_all(node["text"]):
			var key: String = found.get_string(1)
			if key in SHARE_WORDS or key == SpokenText.ASKED:
				if not _can_mention_share(scene, node, key):
					_errors.append("%s：還沒談過分成，不可使用 {%s}" % [label, key])
			elif not key in PLACEHOLDERS and not (key.begins_with("ago:") and _nodes.has(key.trim_prefix("ago:"))):
				_errors.append("%s：未知的代換文字 {%s}" % [label, key])
			elif key.begins_with("ago:") and not _requires_reading(scene, node, key.trim_prefix("ago:")):
				_errors.append("%s：使用 {%s} 時，必須以 read 或 passed 條件確認讀過" % [label, key])
	if node.has("choices") and node.has("once"):
		_errors.append("%s：有選項的節點不可設定 once，重看時會走錯路線" % label)
	if node.has("choices") and node.has("exit"):
		_errors.append("%s：有選項的節點不可設定 exit，請寫在選項上" % label)
	if node.has("once") and not node["once"] is bool:
		_errors.append("%s：once 必須是布林值" % label)
	_check_conditions(node, label)
	_check_effects(node, label)
	_check_target(node, index, order, label)
	var acts: Array = [_count_acts(node)] + node.get("choices", []).map(_count_acts)
	# 關係變化以節點為單位只計算一次，因此第二個會默默失效。
	if acts.any(func(count: int) -> bool: return count > 1) or (acts[0] > 0 and acts.slice(1).any(func(count: int) -> bool: return count > 0)):
		_errors.append("%s：同一個節點只能有一次 act" % label)
	for choice: Dictionary in node.get("choices", []):
		var choice_label: String = "%s.%s" % [label, choice["id"]]
		_unknown(choice, CHOICE_FIELDS, choice_label)
		if not _is_text(choice.get("label")):
			_errors.append("%s：label 必須是非空文字" % choice_label)
		elif (choice["label"] as String).contains("{"):
			_errors.append("%s：label 不支援代換文字" % choice_label)
		_check_effects(choice, choice_label)
		_check_conditions(choice, choice_label)
		_check_target(choice, index, order, choice_label)
	if node.has("choices") and node["choices"].filter(func(choice: Dictionary) -> bool: return not choice.has("when")).size() < 2:
		_errors.append("%s：至少要有兩個沒有條件的選項" % label)
	# 前面的檢查都通過時，欄位才一定齊全。
	if _errors.is_empty():
		_check_breach(node, label)


## 只能往後跳，因此任何路線都不會循環。
func _check_target(record: Dictionary, index: int, order: Array, label: String) -> void:
	if record.has("next") and record.has("exit"):
		_errors.append("%s：next 與 exit 只能擇一" % label)
	if record.has("next") and record["next"] is String and record["next"] != Story.END:
		if order.find(record["next"]) <= index:
			_errors.append("%s：next 必須指向同一場景中後面的節點 %s" % [label, record["next"]])
	elif record.has("next") and not record["next"] is String:
		_errors.append("%s：next 必須是文字" % label)
	if record.has("exit") and (not _is_text(record["exit"]) or not record["exit"] in Story.EXITS):
		_errors.append("%s：不支援的 exit %s" % [label, record["exit"]])


func _check_conditions(record: Dictionary, label: String) -> void:
	for condition: Dictionary in _typed_list(record, "when", CONDITION_FIELDS, ["is"], label):
		if condition.has("is") and not condition["is"] is bool:
			_errors.append("%s：is 必須是布林值" % label)
		if condition.has("node") and (not condition["node"] is String or not _nodes.has(condition["node"])):
			_errors.append("%s：條件指向不存在的節點 %s" % [label, condition["node"]])
		elif condition.has("node") and condition.has("option") and not condition["option"] in _nodes[condition["node"]]:
			_errors.append("%s：條件指向不存在的選項 %s" % [label, condition["option"]])


func _check_effects(record: Dictionary, label: String) -> void:
	for effect: Dictionary in _typed_list(record, "effects", EFFECT_FIELDS, [], label):
		if effect.has("ability") and (not effect["ability"] is String or not effect["ability"] in Abilities.IDS):
			_errors.append("%s：不存在的能力 %s" % [label, effect["ability"]])


## 沒有承諾過就不可能違反承諾，因此這種節點必須以「曾經承諾」為條件。
func _check_breach(node: Dictionary, label: String) -> void:
	var promised: Array[String] = []
	for condition: Dictionary in node.get("when", []):
		if condition["type"] == "did" and condition.get("is", true) and _catalog.people.has_tag(condition["approach"], People.PROMISE):
			promised.append(condition["artist"])
	for record: Dictionary in [node] + node.get("choices", []):
		for effect: Dictionary in record.get("effects", []):
			if effect["type"] == "act" and _catalog.people.has_tag(effect["approach"], People.BREACH) and not effect["artist"] in promised:
				_errors.append("%s：違反承諾之前必須以 did 確認承諾過" % label)


## 會留下記憶的場景只發生一次，因此不可依賴之後還能改變的事，也不可讓某條路線從此走不下去。
func _check_remembered(scene: Dictionary) -> void:
	# 節點的效果只在第一次讀到時執行，會留下記憶的選擇也只有一次，因此只能放在一般場景的選項。
	var starts_over: Callable = func(record: Dictionary) -> bool:
		return record.get("effects", []).any(func(effect: Dictionary) -> bool: return effect["type"] == "start_over")
	if scene["nodes"].any(starts_over) or (_is_remembered(scene) and _choices_of(scene).any(starts_over)):
		_errors.append("%s：start_over 只能放在一般場景的選項" % scene["id"])
	if not _is_remembered(scene):
		return
	for record: Dictionary in [scene] + scene["nodes"] + _choices_of(scene):
		for condition: Dictionary in record.get("when", []):
			if condition["type"] == "chose" and not _is_remembered(_scene_of[condition["node"]]):
				_errors.append("%s：會留下記憶的場景不可用可重選的 %s 當條件" % [record["id"], condition["node"]])
	var outcomes: Array[String] = _outcomes(scene["nodes"])
	if outcomes.size() > 1:
		_errors.append("%s：會留下記憶的場景，每條路線的 exit 與 mark 必須相同，實際有 %s。可以反悔的問題請放在接續的一般場景" % [scene["id"], "、".join(outcomes)])


## 場景所有可能的結果，每一種為離開的畫面加上得到的標記。跳轉只能往後，因此由後往前推算。
func _outcomes(nodes: Array) -> Array[String]:
	var order: Array = nodes.map(func(node: Dictionary) -> String: return node["id"])
	var results: Array[Dictionary] = []
	results.resize(nodes.size())
	for index: int in range(nodes.size() - 1, -1, -1):
		var node: Dictionary = nodes[index]
		var after: Callable = func(record: Dictionary) -> Array:
			var source: Dictionary = record if record.has("next") or record.has("exit") else node
			if source.has("exit"):
				return [[source["exit"], []]]
			var target: int = order.find(source["next"]) if source.has("next") else index + 1
			return results[target].values() if target >= 0 and target < nodes.size() else [["", []]]
		var found: Dictionary = {}
		for record: Dictionary in node.get("choices", [node]):
			for outcome: Array in after.call(record):
				var marks: Array = outcome[1].duplicate()
				for effect: Dictionary in node.get("effects", []) + (record.get("effects", []) if record != node else []):
					if effect["type"] == "mark" and not effect["artist"] + "." + effect["mark"] in marks:
						marks.append(effect["artist"] + "." + effect["mark"])
				marks.sort()
				found[str([outcome[0], marks])] = [outcome[0], marks]
		if node.has("when") or node.has("once"):
			for outcome: Array in after.call(node):
				found[str(outcome)] = outcome
		results[index] = found
	var texts: Array[String] = []
	texts.assign(results[0].keys())
	return texts


func _choices_of(scene: Dictionary) -> Array:
	return scene["nodes"].reduce(func(all: Array, node: Dictionary) -> Array: return all + node.get("choices", []), [])


func _is_remembered(scene: Dictionary) -> bool:
	return scene["nodes"].any(func(node: Dictionary) -> bool:
		return ([node] + node.get("choices", [])).any(func(record: Dictionary) -> bool:
			return record.get("effects", []).any(func(effect: Dictionary) -> bool: return effect["type"] in ["act", "learn"])))


## 必須確定已經開始談。{asked} 只有回應提案時才有意義。
func _can_mention_share(scene: Dictionary, node: Dictionary, key: String) -> bool:
	if key == SpokenText.ASKED:
		return scene["action"] == Story.REPLY
	return scene["action"] in TALKS_ACTIONS or [scene, node].any(func(record: Dictionary) -> bool:
		return record.get("when") is Array and (record["when"] as Array).any(func(condition: Variant) -> bool:
			return condition is Dictionary and condition.get("is", true) and (condition.get("type") in ["offer", "last_move"] or condition.get("state") in ["started", "open"])))


## 談判中的對話結束後必須回到談判桌，玩家才不會按了一個按鈕就被帶離談判。
func _check_way_back(scene: Dictionary) -> void:
	var last: Dictionary = scene
	# 次數有上限，即使接續的場景互相循環也會結束。
	for hop: int in _scenes.size():
		last = _scenes[last.get("next_scene", last["id"])]
	var returns: bool = _outcomes(last["nodes"]).all(func(outcome: String) -> bool: return outcome.begins_with("[\"%s\"" % TABLE))
	var broke: bool = scene.get("when", []).any(func(condition: Dictionary) -> bool: return condition["type"] == "last_move" and condition["move"] == ContractTalks.KIND_IDS[ContractTalks.Kind.BROKE])
	if scene["action"] in Story.TABLE_ACTIONS and returns == broke:
		_errors.append("%s：%s" % [scene["id"], "談判破裂後不可回到談判桌" if broke else "每條路線都必須以 exit 回到談判桌"])
	if not scene["action"] in Story.TABLE_ACTIONS and str(_outcomes(scene["nodes"])).contains(TABLE):
		_errors.append("%s：這種行動不可直接前往談判桌" % scene["id"])


func _count_acts(record: Dictionary) -> int:
	var effects: Variant = record.get("effects")
	return (effects as Array).filter(func(effect: Variant) -> bool:
		return effect is Dictionary and effect.get("type") is String and effect["type"] == "act").size() if effects is Array else 0


## 取出條件或效果，並檢查類型在白名單內、欄位完整、藝人與標記存在。
func _typed_list(record: Dictionary, field: String, kinds: Dictionary[String, Array], optional: Array, label: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not record.has(field):
		return result
	if not record[field] is Array:
		_errors.append("%s：%s 必須是清單" % [label, field])
		return result
	for item: Variant in record[field]:
		if not item is Dictionary or not item.get("type") is String or not kinds.has(item["type"]):
			_errors.append("%s：%s 有不支援的類型 %s" % [label, field, item])
			continue
		var required: Array = kinds[item["type"]]
		_unknown(item, ["type"] + required + optional, label)
		if not (item as Dictionary).has_all(required):
			_errors.append("%s：%s 缺少必要欄位 %s" % [label, item["type"], required])
			continue
		if "artist" in required:
			_check_artist(item, label)
		if "mark" in required and (not item["mark"] is String or not item["mark"] in CandidateState.MARK_IDS.values()):
			_errors.append("%s：不存在的標記 %s" % [label, item["mark"]])
		_check_people_fields(item, label)
		result.append(item)
	return result


## 做法、數值與情報必須存在於人格資料。
func _check_people_fields(item: Dictionary, label: String) -> void:
	for field: String in ["approach", "first", "then"]:
		if item.has(field) and (not item[field] is String or not _catalog.people.approaches.has(item[field])):
			_errors.append("%s：不存在的做法 %s" % [label, item[field]])
	if item.has("axis") and (not item["axis"] is String or not item["axis"] in People.AXES):
		_errors.append("%s：不存在的關係數值 %s" % [label, item["axis"]])
	if item.has("fact") and (not item["fact"] is String or not item["artist"] is String \
			or not _catalog.people.persons.has(item["artist"]) or not _catalog.people.persons[item["artist"]].facts.has(item["fact"])):
		_errors.append("%s：不存在的情報 %s" % [label, item["fact"]])
	if item.has("move") and (not item["move"] is String or not item["move"] in ContractTalks.KIND_IDS.values()):
		_errors.append("%s：不存在的談判步驟 %s" % [label, item["move"]])
	if item.has("state") and (not item["state"] is String or not Story.TALKS_IDS.has(item["state"])):
		_errors.append("%s：不存在的談判狀態 %s" % [label, item["state"]])
	if item.has("at_least"):
		var value: Variant = item["at_least"]
		if not (value is int or value is float) or value != floorf(value) or value < 1 or value > People.AXIS_MAX:
			_errors.append("%s：at_least 必須是 1 到 %d 的整數" % [label, People.AXIS_MAX])


## 場景或節點本身的條件已保證讀過這個節點。
func _requires_reading(scene: Dictionary, node: Dictionary, target: String) -> bool:
	for record: Dictionary in [scene, node]:
		if record.get("when") is Array and (record["when"] as Array).any(func(condition: Variant) -> bool:
				return condition is Dictionary and condition.get("type") in ["read", "passed"] and condition.get("node") == target and condition.get("is", true)):
			return true
	return false


## 不屬於場景的單句。forbidden 為會洩漏隱藏數值，或那時還沒有意義的條件。
func _check_remarks(value: Variant, field: String, forbidden: Array) -> void:
	if not value is Array:
		_errors.append("%s 必須是清單" % field)
		return
	for impression: Variant in value:
		if not impression is Dictionary or not _is_text((impression as Dictionary).get("text")):
			_errors.append("%s 的每一項都必須是有 text 的物件" % field)
			continue
		var label: String = field + "「%s」" % str(impression["text"]).left(12)
		_unknown(impression, IMPRESSION_FIELDS, label)
		_check_artist(impression, label)
		_check_conditions(impression, label)
		if impression.get("when") is Array and (impression["when"] as Array).any(func(condition: Variant) -> bool: return condition is Dictionary and condition.get("type") in forbidden):
			_errors.append("%s：不可使用 %s 條件，會洩漏隱藏數值" % [label, "、".join(forbidden)])


func _check_scene_chains() -> void:
	for start: String in _scenes:
		var seen: Array[String] = []
		var current: String = start
		while current:
			if current in seen:
				_errors.append("%s：next_scene 形成循環" % start)
				break
			seen.append(current)
			current = _scenes[current].get("next_scene", "")


## 每位新人的每種行動都要有場景，玩家才不會按了沒有反應。
func _check_actions() -> void:
	for artist: String in _catalog.artists:
		for action: String in Story.ACTIONS:
			if action != Story.CHAINED and not _scenes.values().any(func(scene: Dictionary) -> bool:
					return scene["artist"] == artist and scene["action"] == action):
				_errors.append("%s 沒有 %s 的場景" % [artist, action])
		# 觀察與交談可以一直重複，因此必須有隨時成立的場景。
		for action: String in [Story.OBSERVE, Story.TALK]:
			if not _scenes.values().any(func(scene: Dictionary) -> bool:
					return scene["artist"] == artist and scene["action"] == action and not scene.has("when") and not scene.get("daily", false)):
				_errors.append("%s 的 %s 需要一個沒有條件、也不限每天一次的場景" % [artist, action])
		# 其他行動的按鈕只看這些標記，出現時一定要有場景可以播放。
		for action: String in REQUIRED:
			if not _scenes.values().any(func(scene: Dictionary) -> bool:
					return scene["artist"] == artist and scene["action"] == action and _is_always_available(scene, action)):
				_errors.append("%s 的 %s 需要一個只要能進行就會成立的場景" % [artist, action])
		for action: String in [Story.TERMS, Story.CONCERN, Story.DIRECTION, Story.PAUSE, Story.END_TALKS]:
			if not _scenes.values().any(func(scene: Dictionary) -> bool: return scene["artist"] == artist and scene["action"] == action and not scene.has("when") and not scene.get("daily", false)):
				_errors.append("%s 的 %s 需要一個沒有條件的場景" % [artist, action])
		for kind: ContractTalks.Kind in ContractTalks.REPLIES:
			var only: Array = [{"type": "last_move", "artist": artist, "move": ContractTalks.KIND_IDS[kind]}]
			if not _scenes.values().any(func(scene: Dictionary) -> bool: return scene["artist"] == artist and scene["action"] == Story.REPLY and scene.get("when") == only):
				_errors.append("%s 沒有回應「%s」的場景" % [artist, ContractTalks.KIND_IDS[kind]])


func _is_always_available(scene: Dictionary, action: String) -> bool:
	var allowed: Dictionary = REQUIRED[action]
	return (action == Story.MEET or not scene.get("daily", false)) and scene.get("when", []).all(func(condition: Dictionary) -> bool:
		return condition.get("artist") == scene["artist"] and condition.get("type") == allowed["type"] \
			and condition.get("mark", "") == allowed.get("mark", "") and condition.get("is", true) == allowed.get("is", true))


func _check_artist(record: Dictionary, label: String) -> void:
	if not record.get("artist") is String or not _catalog.artists.has(record["artist"]):
		_errors.append("%s：不存在的新人 %s" % [label, record.get("artist")])


func _unknown(record: Dictionary, known: Array, label: String) -> void:
	for field: Variant in record:
		if not field in known:
			_errors.append("%s：未知欄位 %s" % [label, field])


func _is_text(value: Variant) -> bool:
	return value is String and not (value as String).strip_edges().is_empty()
