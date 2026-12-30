extends TestCase
## 已發布的持久化 ID（SAVE-005A）。存檔以這些 ID 記錄內容，移除、改名或改變屬性會讓既有的存檔讀不出來，或悄悄得到不同的結果。
##
## 清單在 tests/fixtures/published_ids.json，以人工維護，沒有重新產生的工具：
## * 新增內容時，把新的 ID 加進清單。
## * 這裡的測試失敗時，**不可為了通過而直接修改清單或提高內容版本**。見 docs/SAVE_SYSTEM.md 的「已發布的持久化 ID」。

const LIST: String = "res://tests/fixtures/published_ids.json"
const SAMPLES: String = "res://tests/fixtures/saves"
const HOW: String = "已發布的 ID 不可移除、改名或改變屬性，見 docs/SAVE_SYSTEM.md 的「已發布的持久化 ID」"

## 清單建立之前就已經不在資料中的選項，只存在於由第 2 版轉換而來的一份樣本（schema_10_from_2）。
## 讀檔不檢查選項是否仍然存在，因此這份樣本可以讀取；這些選項不再有任何作用。**這份名單不可增加**：
## 清單建立之後才消失的 ID 屬於破壞性修改，不是歷史。
const GONE_BEFORE_LISTING: Array[String] = ["mu_audition_ask/cover", "mu_dream_ask/keep", "mu_talk_ask/own_song"]

## 同一份樣本讀過、而清單建立之前就已經不在資料中的節點。同樣不可增加。
const NODES_GONE_BEFORE_LISTING: Array[String] = [
	"mu_audition_ask", "mu_audition_cover", "mu_audition_cover_turn", "mu_audition_result",
	"mu_dream_ask", "mu_dream_keep", "mu_dream_offer", "mu_dream_refuse",
	"mu_dream_wish", "mu_meet_chorus", "mu_meet_crowd", "mu_meet_last",
	"mu_meet_name", "mu_observe_own", "mu_review_cover", "mu_review_nervous",
	"mu_review_potential", "mu_review_score", "mu_review_thanks", "mu_talk_age",
	"mu_talk_ask", "mu_talk_closed", "mu_talk_notice", "mu_talk_own",
	"yuan_meet_audience", "yuan_meet_bow", "yuan_meet_name", "yuan_meet_notice",
]

var published: Dictionary = _json(LIST)
var current: Dictionary = current_ids()


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## 由目前的遊戲資料整理出同樣形狀的內容。直接讀取資料檔，不經過規則的程式，兩者才是互相獨立的。
static func current_ids(directory: String = "res://data") -> Dictionary:
	var opening: Dictionary = _json(directory.path_join("opening.json"))
	var people: Dictionary = _json(directory.path_join("people.json"))
	var story: Dictionary = _json(directory.path_join("story.json"))
	var ids: Dictionary = {
		"artists": _ids(opening["artists"]),
		"abilities": Array(Abilities.IDS),
		"actions": _ids(opening["actions"]),
		"courses": _by_id(_json(directory.path_join("courses.json"))["courses"], "ability"),
		"contract_terms": {},
		"aptitudes": _ids(_json(directory.path_join("abilities.json"))["aptitudes"]),
		"traits": _by_id(_json(directory.path_join("traits.json"))["traits"], "kind"),
		"approaches": _ids(people["approaches"]),
		"facts": {},
		"story_nodes": [],
		"story_choices": {},
	}
	for terms: Dictionary in people["contract_terms"]:
		var shares: Array = []
		for band: Dictionary in terms["share_bands"]:
			if band["company_share"] > 0:
				shares.append(band["company_share"])
		shares.sort()
		ids["contract_terms"][terms["id"]] = shares
	for person: Dictionary in people["people"]:
		ids["facts"][person["artist"]] = _ids(person["facts"])
	var referenced: Dictionary[String, bool] = {}
	for scene: Dictionary in story["scenes"]:
		_collect(scene, referenced)
		for node: Dictionary in scene["nodes"]:
			_collect(node, referenced)
			for choice: Dictionary in node.get("choices", []):
				_collect(choice, referenced)
	for record: Dictionary in story["impressions"] + story["stances"]:
		_collect(record, referenced)
	for scene: Dictionary in story["scenes"]:
		for node: Dictionary in scene["nodes"]:
			if node.has("effects") or node.has("choices") or node.get("once", false) or referenced.has(node["id"]):
				ids["story_nodes"].append(node["id"])
			if node.has("choices"):
				ids["story_choices"][node["id"]] = _ids(node["choices"])
	return ids


static func _ids(records: Array) -> Array:
	return records.map(func(record: Dictionary) -> String: return record["id"])


static func _by_id(records: Array, field: String) -> Dictionary:
	var result: Dictionary = {}
	for record: Dictionary in records:
		result[record["id"]] = record[field]
	return result


## 條件會查詢的節點：讀過、選過、經過幾次。
static func _collect(record: Dictionary, referenced: Dictionary[String, bool]) -> void:
	for condition: Dictionary in record.get("when", []):
		if condition["type"] in ["read", "chose", "passed"]:
			referenced[condition["node"]] = true


## 清單中有、資料中沒有或不同的項目。空白代表全部都在。
static func missing(listed: Dictionary, data: Dictionary) -> PackedStringArray:
	var problems: PackedStringArray = []
	for kind: String in listed:
		var have: Variant = data.get(kind)
		if listed[kind] is Array:
			for id: Variant in listed[kind]:
				if not (have is Array and id in have):
					problems.append("%s 的 %s 不見了" % [kind, id])
			continue
		for id: String in listed[kind]:
			var was: Variant = listed[kind][id]
			if not (have is Dictionary and have.has(id)):
				problems.append("%s 的 %s 不見了" % [kind, id])
			elif was is Array:
				for each: Variant in was:
					if not each in have[id]:
						problems.append("%s 的 %s 少了 %s" % [kind, id, each])
			elif have[id] != was:
				problems.append("%s 的 %s 由 %s 變成 %s" % [kind, id, was, have[id]])
	return problems


func test_every_published_id_still_exists_with_the_same_meaning() -> void:
	check_eq(missing(published, current), PackedStringArray(), HOW)
	check(published["story_nodes"].size() > 100 and published["traits"].size() > 50, "清單沒有被清空")


## 新的 ID 一旦出現在資料中就會進入存檔，因此必須同時登記，之後才受到保護。
func test_every_id_in_the_data_is_listed() -> void:
	check_eq(missing(current, published), PackedStringArray(), "新增的 ID 要加進 tests/fixtures/published_ids.json")


func test_the_list_covers_every_kind() -> void:
	check_eq(published.keys(), current.keys(), "清單的類別與順序")
	for kind: String in published:
		check(not published[kind].is_empty(), "%s 不是空的" % kind)
		if published[kind] is Array:
			var unique: Dictionary = {}
			for id: Variant in published[kind]:
				unique[id] = true
			check_eq(unique.size(), published[kind].size(), "%s 沒有重複" % kind)


## 凍結的樣本是獨立的依據：它們由實際遊玩產生，並由 SHA256SUMS 保護。樣本用到的 ID 必須都在清單中，
## 因此不能靠同時修改資料與清單來移除一個已經進入存檔的 ID。
func test_every_id_used_by_the_frozen_saves_is_listed() -> void:
	var used: Dictionary = {"artists": {}, "actions": {}, "courses": {}, "contract_terms": {}, "aptitudes": {}, "traits": {},
		"approaches": {}, "facts": {}, "story_nodes": {}, "story_choices": {}, "abilities": {}}
	var samples: int = 0
	for file: String in DirAccess.get_files_at(SAMPLES):
		if not (file.begins_with("schema_10_") and file.ends_with(".json")):
			continue
		samples += 1
		var body: Dictionary = _json(SAMPLES.path_join(file))
		used["artists"][body["rival_id"]] = true
		for id: String in body["plan"].values():
			used["actions"][id] = true
		for entry: Dictionary in body["ledger"]:
			# 租金那一筆的代號是存檔程式的常數，不是資料中的行程。
			if entry["reason"] == "rent":
				continue
			for id: String in [entry["planned_id"], entry["action_id"]]:
				used["actions"][id] = true
			if entry["stat"]:
				used["courses"][entry["action_id"]] = entry["stat"]
				used["abilities"][entry["stat"]] = true
		for member: Dictionary in body["roster"]:
			used["artists"][member["id"]] = true
			_use_contract(member["contract"], used)
			for approach: String in member["contract"].get("promises", []):
				used["approaches"][approach] = true
		for artist: String in body["scouting"]:
			var record: Dictionary = body["scouting"][artist]
			used["artists"][artist] = true
			if record["potential"]["aptitude"]:
				used["aptitudes"][record["potential"]["aptitude"]] = true
			for group: String in ["cores", "positives", "known"]:
				for id: String in record["traits"][group]:
					used["traits"][id] = true
			used["traits"][record["traits"]["negative"]] = true
			for id: String in record["traits"]["progress"]:
				used["traits"][id] = true
			for fact: String in record["facts"]:
				used["facts"]["%s/%s" % [artist, fact]] = true
			for event: Dictionary in record["relationship"]["events"]:
				# 重新拿出誠意是規則的常數，不在做法的資料表中。
				if event["approach"] != People.START_OVER:
					used["approaches"][event["approach"]] = true
			_use_contract(record["talks"], used)
		for node: String in body["story"]["choices"]:
			used["story_choices"]["%s/%s" % [node, body["story"]["choices"][node]]] = true
		for node: String in body["story"]["read"].keys() + body["story"]["skipped"] + body["story"]["choices"].keys():
			used["story_nodes"][node] = true
	check_eq(samples, 95, "凍結樣本的數量")
	var all_nodes: Dictionary[String, bool] = {}
	for scene: Dictionary in _json("res://data/story.json")["scenes"]:
		for node: Dictionary in scene["nodes"]:
			all_nodes[node["id"]] = true
	var problems: PackedStringArray = []
	for kind: String in used:
		for id: String in used[kind]:
			if id.is_empty():
				continue
			var listed: Variant = published[kind]
			var found: bool
			if kind in ["facts", "story_choices"]:
				found = listed.has(id.get_slice("/", 0)) and id.get_slice("/", 1) in listed[id.get_slice("/", 0)]
			elif kind == "courses":
				# 行程與課程共用帳本的欄位，只有訓練能力的才是課程。
				found = listed.get(id) == used[kind][id]
			elif kind == "actions":
				found = id in listed or published["courses"].has(id)
			elif kind == "story_nodes":
				# 清單只收改名會改變結果的節點。樣本讀過的其餘節點只要還在資料中就不算問題；
				# 兩邊都找不到的，就是被移除或改名了。
				found = id in listed or all_nodes.has(id)
			elif kind == "contract_terms":
				found = listed.has(id.get_slice("/", 0)) and (not id.contains("/") or float(id.get_slice("/", 1)) in listed[id.get_slice("/", 0)])
			else:
				found = (listed.has(id) if listed is Dictionary else id in listed)
			if not found:
				problems.append("%s 的 %s" % [kind, id])
	var gone: PackedStringArray = []
	for id: String in NODES_GONE_BEFORE_LISTING:
		gone.append("story_nodes 的 %s" % id)
	for id: String in GONE_BEFORE_LISTING:
		gone.append("story_choices 的 %s" % id)
	problems.sort()
	gone.sort()
	check_eq(problems, gone, "凍結樣本用到、清單與資料卻都沒有的 ID，只能是清單建立前就消失的那些")
	var covered: int = 0
	for id: String in published["story_nodes"]:
		covered += int(used["story_nodes"].has(id))
	check(covered >= 160, "樣本讀過清單中大部分的節點，這項檢查不是空的：%d 個" % covered)
	for kind: String in ["artists", "actions", "courses", "contract_terms", "aptitudes", "traits", "approaches", "facts", "story_nodes", "story_choices"]:
		check(not used[kind].is_empty(), "樣本確實用到 %s，這項檢查不是空的" % kind)


func _use_contract(record: Dictionary, used: Dictionary) -> void:
	if record.get("terms", ""):
		used["contract_terms"][record["terms"]] = true
		if record.get("company_share", 0):
			used["contract_terms"]["%s/%d" % [record["terms"], record["company_share"]]] = true


## 以下逐類確認檢查真的會發現移除、改名與屬性改變，而新增不受影響。資料是記憶體中的副本。

func _changed(change: Callable) -> PackedStringArray:
	var data: Dictionary = current.duplicate(true)
	change.call(data)
	return missing(published, data)


func test_removing_any_kind_of_id_is_noticed() -> void:
	for kind: String in published:
		var problems: PackedStringArray = _changed(func(data: Dictionary) -> void:
			if data[kind] is Array:
				data[kind].remove_at(0)
			else:
				data[kind].erase(data[kind].keys()[0]))
		check_eq(problems.size(), 1, "%s 移除一個：%s" % [kind, problems])


func test_renaming_any_kind_of_id_is_noticed() -> void:
	for kind: String in published:
		var problems: PackedStringArray = _changed(func(data: Dictionary) -> void:
			if data[kind] is Array:
				data[kind][0] = "%s_renamed" % data[kind][0]
			else:
				var id: String = data[kind].keys()[0]
				data[kind]["%s_renamed" % id] = data[kind][id]
				data[kind].erase(id))
		check_eq(problems.size(), 1, "%s 改名一個：%s" % [kind, problems])


func test_changing_what_an_id_means_is_noticed() -> void:
	var changes: Dictionary[String, Callable] = {
		"課程改為訓練另一項能力": func(data: Dictionary) -> void: data["courses"]["vocal"] = "dance",
		"天賦改變種類": func(data: Dictionary) -> void: data["traits"]["born_voice"] = "negative",
		"條款少了一種分成": func(data: Dictionary) -> void: data["contract_terms"]["rookie"].erase(70.0),
		"選擇少了一個選項": func(data: Dictionary) -> void: data["story_choices"]["mu_first_ask"].erase("song"),
		"情報換到另一個人身上": func(data: Dictionary) -> void:
			data["facts"]["yuan"].append(data["facts"]["mu"].pop_front()),
	}
	for label: String in changes:
		check_eq(_changed(changes[label]).size(), 1, label)


func test_adding_new_ids_is_allowed() -> void:
	var problems: PackedStringArray = _changed(func(data: Dictionary) -> void:
		data["artists"].append("third")
		data["actions"].append("new_action")
		data["courses"]["new_course"] = "sing"
		data["traits"]["new_trait"] = "positive"
		data["aptitudes"].append("new_aptitude")
		data["approaches"].append("new_approach")
		data["facts"]["mu"].append("new_fact")
		data["facts"]["third"] = ["a_fact"]
		data["contract_terms"]["rookie"].append(90.0)
		data["contract_terms"]["veteran"] = [40.0]
		data["story_nodes"].append("new_node")
		data["story_choices"]["mu_first_ask"].append("new_option")
		data["story_choices"]["new_node"] = ["a", "b"])
	check_eq(problems, PackedStringArray(), "新增不影響已發布的 ID")
