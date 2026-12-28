class_name SaveMigrations
extends RefCounted
## 把舊格式的存檔內容逐版升級。只處理記憶體中的資料，不碰檔案。
##
## 新增版本時，在 released_steps 加入「來源版本 → 函式」。函式接收該版內容並回傳下一版內容，
## 無法升級時回傳空字典。
##
## 步驟描述的是已發布的舊格式，寫成後不再修改，也不讀取目前的遊戲內容。

const CURRENT_SCHEMA: int = 10
## 第 1 版只可能出現的兩位新人，以及各自試演會揭露的能力。
const SCHEMA_1_ABILITIES: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}
## 第 3 版發布時兩位新人認識玩家之前的關係數值。
const SCHEMA_2_START: Dictionary[String, Dictionary] = {
	"mu": {"trust": 25, "preference": 30, "respect": 35, "familiarity": 0, "affinity": 30, "wariness": 60},
	"yuan": {"trust": 30, "preference": 30, "respect": 30, "familiarity": 0, "affinity": 35, "wariness": 45},
}
## 第 2 版的每個探索標記換算成的熟悉度。
const SCHEMA_2_FAMILIARITY: Dictionary[String, int] = {"met": 5, "observed": 5, "talked": 10, "auditioned": 10}
## 第 2 版的標記代表已完成第 3 版的哪一段劇情，因此會從下一段接著進行。
const SCHEMA_2_CHAPTERS: Dictionary[String, String] = {"met": "first_end", "talked": "again_close", "auditioned": "audition_end"}
## 第 2 版交談時已經說過的事。
const SCHEMA_2_FACTS: Dictionary[String, String] = {"mu": "had_offer", "yuan": "credit_wish"}
## 第 3 版以前的合約一律是公司 40%。
const SCHEMA_3_SHARE: int = 40
## 第 4 版只有一套條款，公司 25% 到 60%。
const SCHEMA_4_TERMS: String = "trial"
## 第 4 版沒有忠誠度，已簽約的藝人一律從基準開始，不追溯讓利。
const SCHEMA_4_LOYALTY: int = 50
## 第 5 版以前每位新人固定的初始能力與個人上限。
const SCHEMA_5_START: Dictionary[String, Dictionary] = {"mu": {"sing": 320, "act": 180}, "yuan": {"sing": 180, "act": 320}}
const SCHEMA_5_CAPS: Dictionary[String, Dictionary] = {"mu": {"sing": 900, "act": 500}, "yuan": {"sing": 500, "act": 900}}
## 第 6 版發布時的產生規則，用來補上舊存檔沒有的能力、潛力與資質。之後調整 abilities.json 時，這裡不變。
const SCHEMA_5_ABILITIES: Dictionary = {
	"generation": 1,
	"grades": [],
	"aptitudes": [
		{"id": "ordinary", "name": "", "weight": 45, "rolls": 2, "keep": "lowest"},
		{"id": "promising", "name": "", "weight": 30, "rolls": 1, "keep": "highest"},
		{"id": "rising", "name": "", "weight": 15, "rolls": 2, "keep": "highest"},
		{"id": "genius", "name": "", "weight": 8, "rolls": 4, "keep": "highest"},
		{"id": "legend", "name": "", "weight": 2, "rolls": 9, "keep": "highest"},
	],
	"templates": [
		{"id": "mu", "name": "", "signature": [], "ranges": {
			"sing": {"start": [300, 340], "cap": [880, 1000]}, "act": {"start": [80, 200], "cap": [550, 850]},
			"dance": {"start": [100, 220], "cap": [600, 880]}, "charm": {"start": [220, 320], "cap": [750, 980]},
			"speech": {"start": [120, 240], "cap": [600, 900]}, "create": {"start": [310, 390], "cap": [900, 1000]},
		}},
		{"id": "yuan", "name": "", "signature": [], "ranges": {
			"sing": {"start": [80, 220], "cap": [550, 880]}, "act": {"start": [300, 340], "cap": [900, 1000]},
			"dance": {"start": [100, 250], "cap": [600, 900]}, "charm": {"start": [240, 340], "cap": [800, 990]},
			"speech": {"start": [240, 340], "cap": [800, 990]}, "create": {"start": [150, 280], "cap": [650, 950]},
		}},
	],
}
## 第 8 版在帳本新增的欄位。
const SCHEMA_8_FIELDS: Array[String] = ["formula", "gain", "stage", "condition"]
## 第 9 版的結算原因。
const SCHEMA_9_REASONS: Array[String] = ["planned", "exhausted", "no_cash", "rent", "locked", "capped"]
## 第 7 版只有這些行程與結算原因，租金的 action_id 為 rent、planned_id 為空字串。
const SCHEMA_7_ACTIONS: Array[String] = ["rest", "shift", "vocal", "drama", "rehearse", "joint", "rent", ""]
const SCHEMA_7_REASONS: Array[String] = ["planned", "exhausted", "no_cash", "rent"]
const SCHEMA_6_ABILITIES: Array[String] = ["sing", "act", "dance", "charm", "speech", "create"]
## 第 7 版發布時可抽取的天賦、互斥與每位人物的核心天賦，用來替舊存檔補上天賦。之後調整 traits.json 時，這裡不變。
const SCHEMA_6_CORES: Dictionary[String, Array] = {"mu": ["born_voice", "writing_spark"], "yuan": ["immersion", "quick_wit"]}
## 試演就會知道的核心天賦。
const SCHEMA_6_AUDITION: Dictionary[String, String] = {"mu": "born_voice", "yuan": "immersion"}
const SCHEMA_6_RARITIES: Dictionary[String, int] = {"common": 50, "fine": 30, "rare": 15, "epic": 4, "legendary": 1}
const SCHEMA_6_POSITIVES: Dictionary[String, Array] = {
	"common": ["adaptable", "camera_ease", "clear_diction", "diligent", "fluent", "good_memory", "ideas", "natural_face", "observant", "rhythm", "sensitive", "supple"],
	"fine": ["coordinated", "dance_sense", "friendly", "melodic", "mimic", "moving_voice", "quick_role", "stage_confident", "steady_pitch", "witty"],
	"rare": ["camera_love", "emotion_control", "fast_learner", "improviser", "many_voices", "musicality", "stage_charm", "writing_instinct"],
	"epic": ["absolute_pitch", "born_host", "chameleon", "dance_prodigy", "one_take", "photographic"],
	"legendary": ["all_rounder", "born_star", "heavenly_voice", "stage_king", "theatre_soul", "wellspring"],
}
## 負面特質與它不能搭配的天賦。
const SCHEMA_6_NEGATIVES: Dictionary[String, Array] = {
	"camera_shy": ["camera_ease", "friendly", "camera_love"],
	"distracted": ["one_take"],
	"insecure": ["stage_confident", "born_star"],
	"nervous": ["good_memory", "stage_confident"],
	"one_track": ["adaptable"],
	"perfectionist": [],
	"shaky_pitch": ["born_voice", "sensitive", "steady_pitch", "absolute_pitch", "heavenly_voice"],
	"slow_starter": ["good_memory"],
	"stage_fright": ["immersion", "stage_confident", "stage_charm", "stage_king"],
	"stiff": ["supple", "dance_sense", "dance_prodigy"],
	"tongue_tied": ["quick_wit", "fluent", "witty", "born_host"],
	"uninspired": ["writing_spark", "ideas", "writing_instinct", "wellspring"],
}

var _steps: Dictionary[int, Callable]


func _init(steps: Dictionary[int, Callable] = released_steps()) -> void:
	_steps = steps


## 正式發布過的格式所需的步驟。
static func released_steps() -> Dictionary[int, Callable]:
	return {1: _add_scouting, 2: _add_relationships, 3: _add_contracts, 4: _add_terms, 5: _add_potential, 6: _add_traits, 7: _add_courses, 8: _add_crossed_stages, 9: _add_weekly_limit}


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


## 第 2 版沒有準備期日期、關係數值與情報。視為全部發生在第 1 天，從關係起點開始，
## 並依已完成的探索補上熟悉度、對應的新章節與當時已說過的情報。標記、揭露與選擇都不變，不必重做。
static func _add_relationships(body: Dictionary) -> Dictionary:
	var scouting: Variant = body.get("scouting")
	var story: Variant = body.get("story")
	if not scouting is Dictionary or not story is Dictionary or not (story as Dictionary).get("read") is Array:
		return {}
	var read: Dictionary = {}
	for node: Variant in story["read"]:
		read[str(node)] = 1
	for id: String in SCHEMA_2_START:
		var record: Variant = scouting.get(id)
		if not record is Dictionary or not record.get("marks") is Array:
			return {}
		var start: Dictionary = SCHEMA_2_START[id].duplicate()
		var facts: Array = []
		for mark: Variant in record["marks"]:
			start["familiarity"] += SCHEMA_2_FAMILIARITY.get(str(mark), 0)
			if SCHEMA_2_CHAPTERS.has(str(mark)):
				read["%s_%s" % [id, SCHEMA_2_CHAPTERS[str(mark)]]] = 1
			if str(mark) == "talked":
				facts.append(SCHEMA_2_FACTS[id])
		record["visits"] = [1] if "met" in record["marks"] else []
		record["facts"] = facts
		record["relationship"] = {"start": start, "events": []}
	story["read"] = read
	story["skipped"] = []
	body["prep_day"] = 1
	return body


## 第 3 版沒有談判與合約內容。已簽約的藝人維持公司 40%，帳本原封不動，也不必重新簽約。
## 未簽約的保留全部探索成果，談判從頭開始。
static func _add_contracts(body: Dictionary) -> Dictionary:
	var roster: Variant = body.get("roster")
	var scouting: Variant = body.get("scouting")
	if not roster is Array or not scouting is Dictionary:
		return {}
	for artist: Variant in roster:
		if not artist is Dictionary:
			return {}
		artist["contract"] = {"company_share": SCHEMA_3_SHARE, "signed_day": body.get("prep_day"), "promises": []}
	for id: Variant in scouting:
		if not scouting[id] is Dictionary:
			return {}
		scouting[id]["talks"] = {"moves": [], "basis": 0}
	return body


## 第 4 版沒有條款與忠誠度。已簽下的合約與進行中的談判都標記為當時的條款，分成、經過與剩餘次數完全不變。
## 還沒談過的不標記，之後直接使用新的條款。
static func _add_terms(body: Dictionary) -> Dictionary:
	var roster: Variant = body.get("roster")
	var scouting: Variant = body.get("scouting")
	if not roster is Array or not scouting is Dictionary:
		return {}
	for artist: Variant in roster:
		if not artist is Dictionary or not artist.get("contract") is Dictionary:
			return {}
		artist["contract"]["terms"] = SCHEMA_4_TERMS
		artist["loyalty"] = SCHEMA_4_LOYALTY
	for id: Variant in scouting:
		if not scouting[id] is Dictionary or not scouting[id].get("talks") is Dictionary or not scouting[id]["talks"].get("moves") is Array:
			return {}
		scouting[id]["talks"]["terms"] = "" if (scouting[id]["talks"]["moves"] as Array).is_empty() else SCHEMA_4_TERMS
	return body


## 第 5 版只有歌藝與演技，而且每一局都相同。兩項的初始值、目前數值與個人上限都不變。
## 其餘四項、它們的上限與資質，由存檔自己的種子以第 1 版產生規則決定，因此每次讀檔都得到同樣的結果。
## 已簽約的藝人還沒有練過新的四項，目前數值等於初始值。
static func _add_potential(body: Dictionary) -> Dictionary:
	var roster: Variant = body.get("roster")
	var scouting: Variant = body.get("scouting")
	var random: SeededRng = SeededRng.from_save(body)
	if not roster is Array or not scouting is Dictionary or random == null:
		return {}
	var rules: Abilities = Abilities.from_data(SCHEMA_5_ABILITIES)
	for id: String in SCHEMA_5_START:
		if not scouting.get(id) is Dictionary or scouting[id].has("potential"):
			return {}
		var potential: Potential = AbilityRules.generate(rules, id, (body["seed"] as String).to_int(), id)
		var start: Dictionary = potential.start.duplicate()
		var caps: Dictionary = potential.caps.duplicate()
		start.merge(SCHEMA_5_START[id], true)
		caps.merge(SCHEMA_5_CAPS[id], true)
		for artist: Variant in roster:
			if not artist is Dictionary:
				return {}
			if artist.get("id") is String and artist["id"] == id:
				for ability: String in start:
					# 第 5 版只有歌藝與演技。缺少或多出能力的內容不合法，不可默默補成正常的存檔。
					if artist.has(ability) != SCHEMA_5_START[id].has(ability):
						return {}
				for ability: String in SCHEMA_5_CAPS[id]:
					if artist[ability] is float:
						caps[ability] = maxi(caps[ability], int(artist[ability]))
				artist.merge(start)
		scouting[id]["potential"] = {"generation": Potential.FROM_OLD_SAVE, "aptitude": potential.aptitude, "start": start, "caps": caps}
	return body


## 第 6 版沒有天賦與成長的零頭。天賦由存檔自己的種子以第 1 版產生規則決定，因此每次讀檔都相同。
## 已簽約的知道兩項核心天賦，試演過的知道一項。帳本的能力變化原封不動，舊的訓練記為 100%，零頭從 0 開始。
static func _add_traits(body: Dictionary) -> Dictionary:
	var roster: Variant = body.get("roster")
	var scouting: Variant = body.get("scouting")
	var random: SeededRng = SeededRng.from_save(body)
	if not roster is Array or not scouting is Dictionary or not body.get("ledger") is Array or random == null:
		return {}
	var signed: String = ""
	for artist: Variant in roster:
		if not artist is Dictionary or not artist.get("id") is String or artist.has("rests"):
			return {}
		signed = artist["id"]
		artist["rests"] = {}
		for ability: String in SCHEMA_6_ABILITIES:
			artist["rests"][ability] = 0
	var rules: Traits = _schema_6_traits()
	for id: String in SCHEMA_6_CORES:
		if not scouting.get(id) is Dictionary or scouting[id].has("traits") or not scouting[id].get("marks") is Array:
			return {}
		var cores: Array[String] = []
		cores.assign(SCHEMA_6_CORES[id])
		var traits: TraitSet = TraitRules.generate(rules, cores, (body["seed"] as String).to_int(), id)
		var known: Array[String] = []
		if id == signed or "auditioned" in scouting[id]["marks"]:
			known.append(SCHEMA_6_AUDITION[id])
		if id == signed:
			known.append_array(cores.filter(func(core: String) -> bool: return not core in known))
		scouting[id]["traits"] = {"generation": TraitSet.FROM_OLD_SAVE, "cores": cores, "positives": traits.positives, "negative": traits.negative, "known": known, "progress": {}}
	for entry: Variant in body["ledger"]:
		if not entry is Dictionary or entry.has("effect") or entry.has("rest"):
			return {}
		entry["effect"] = 100 if entry.get("stat") is String and entry["stat"] else 0
		entry["rest"] = 0
	return body


## 只包含抽取需要的內容。
static func _schema_6_traits() -> Traits:
	var rules: Traits = Traits.new()
	rules.generation = 1
	for id: String in SCHEMA_6_RARITIES:
		var rarity: Traits.Rarity = Traits.Rarity.new()
		rarity.id = id
		rarity.weight = SCHEMA_6_RARITIES[id]
		rules.rarities.append(rarity)
		for item: String in SCHEMA_6_POSITIVES[id]:
			_add_schema_6_trait(rules, item, Traits.Kind.POSITIVE, id)
	for item: String in SCHEMA_6_NEGATIVES:
		_add_schema_6_trait(rules, item, Traits.Kind.NEGATIVE, "")
		for other: String in SCHEMA_6_NEGATIVES[item]:
			rules.forbid(item, other)
	return rules


static func _add_schema_6_trait(rules: Traits, id: String, kind: Traits.Kind, rarity: String) -> void:
	rules.all[id] = Traits.Trait.new()
	rules.all[id].id = id
	rules.all[id].kind = kind
	rules.all[id].rarity = rarity


## 第 7 版的零頭只到百分之一點，換算成百萬分之一點，數值完全相同。過去的課程標示為舊公式，結果原封不動。
## 課程 ID 沒有改變，因此行程不必轉換。
static func _add_courses(body: Dictionary) -> Dictionary:
	if not body.get("roster") is Array or not body.get("ledger") is Array or not body.get("plan") is Dictionary \
			or not (body["plan"] as Dictionary).values().all(func(action: Variant) -> bool: return _is_one_of(action, SCHEMA_7_ACTIONS)):
		return {}
	for artist: Variant in body["roster"]:
		if not artist is Dictionary or not artist.get("rests") is Dictionary:
			return {}
		for ability: Variant in artist["rests"]:
			if not _is_number(artist["rests"][ability]):
				return {}
			artist["rests"][ability] *= 10000
	for entry: Variant in body["ledger"]:
		# 這些欄位第 8 版才出現。即使是 0 也不屬於第 7 版，因此拒絕，不當作沒看到。
		if not entry is Dictionary or SCHEMA_8_FIELDS.any(func(field: String) -> bool: return entry.has(field)) \
				or not _is_one_of(entry.get("reason"), SCHEMA_7_REASONS) or not _is_one_of(entry.get("planned_id"), SCHEMA_7_ACTIONS) or not _is_one_of(entry.get("action_id"), SCHEMA_7_ACTIONS) \
				or not _is_number(entry.get("rest")) or not entry.get("stat") is String:
			return {}
		entry["rest"] *= 10000
		entry["formula"] = "legacy" if entry["stat"] else ""
		entry.merge({"gain": 0, "stage": 0, "condition": 0})
	return body


## 第 8 版的課程整堂只使用一個能力階段，因此沒有跨過任何階段。公式名稱與結果原封不動。
static func _add_crossed_stages(body: Dictionary) -> Dictionary:
	if not body.get("ledger") is Array:
		return {}
	for entry: Variant in body["ledger"]:
		if not entry is Dictionary or entry.has("crossed") or not _is_one_of(entry.get("formula"), ["", "legacy", "staged"]):
			return {}
		entry["crossed"] = []
	return body


## 第 9 版沒有每週堂數的限制，也沒有這種停課原因。內容完全不變：已經結算的週次不重算，
## 尚未執行的行程即使超過也保留，執行時才依新規則處理。
static func _add_weekly_limit(body: Dictionary) -> Dictionary:
	if not body.get("ledger") is Array:
		return {}
	for entry: Variant in body["ledger"]:
		if not entry is Dictionary or not _is_one_of(entry.get("reason"), SCHEMA_9_REASONS):
			return {}
	return body


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## 型別化清單拿非文字比對會讓引擎報錯，因此先確認型別。
static func _is_one_of(value: Variant, allowed: Array[String]) -> bool:
	return value is String and value in allowed
