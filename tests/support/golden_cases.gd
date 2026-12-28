class_name GoldenCases
extends RefCounted
## 少見但合法、以及不合法的存檔內容。只有輸入，結果由凍結時的正式程式決定。
##
## 每一項為 [名稱, 性質, 原始樣本, 修改]。修改依序執行，每一步為 ["set", 路徑, 值]、["erase", 路徑] 或 ["append", 路徑, 值]。
## 直接修改原始樣本的內容，不經過任何遊戲程式。

## 相容性規格：合法的內容，之後的版本必須繼續接受。
const RARE: String = "少見但合法"
## 不合理的內容，之後的版本必須繼續拒絕。
const ILLEGAL: String = "不合法"
## 規則不會產生，但核准的計畫要求維持接受，否則會鎖住既有的存檔。
const TOLERATED: String = "規則不會產生但必須接受"
## 規則不會產生，但目前沒有拒絕。這是已知的檢查缺口，不是規格。沒有另外決定之前，接受與否都維持不變。
const GAP: String = "已知缺口"

const SIGNED: String = "schema_10_signed_mu"
const KNOWN: String = "schema_10_rival_known_mu"
const REPORT: String = "schema_10_report_mu"


static func all() -> Array[Array]:
	var cases: Array[Array] = []
	var mu: Array = ["scouting", "mu"]
	var yuan: Array = ["scouting", "yuan"]
	cases.append_array([
		["忠誠度 0", TOLERATED, SIGNED, [["set", ["roster", 0, "loyalty"], 0]]],
		["忠誠度 100", TOLERATED, SIGNED, [["set", ["roster", 0, "loyalty"], 100]]],
		["忠誠度 101", ILLEGAL, SIGNED, [["set", ["roster", 0, "loyalty"], 101]]],
		["旗下的已知天賦為空", TOLERATED, SIGNED, [["set", mu + ["traits", "known"], []]]],
		["對手帶有天賦進度", TOLERATED, KNOWN, [["set", yuan + ["traits", "progress"], {"@negative": 1}]]],
		["對手沒試演就揭露能力", GAP, SIGNED, [["set", yuan + ["revealed"], ["create"]]]],
		["初始值等於上限", RARE, KNOWN, [["copy", yuan + ["potential", "caps", "sing"], yuan + ["potential", "start", "sing"]]]],
		["初始值高於上限", ILLEGAL, KNOWN, [["set", yuan + ["potential", "caps", "sing"], 1]]],
		["已移除的情報", RARE, KNOWN, [["append", yuan + ["facts"], "removed_fact"]]],
		["已移除的約定", RARE, SIGNED, [["append", ["roster", 0, "contract", "promises"], "removed_promise"]]],
		["已移除的劇情節點", RARE, KNOWN, [["set", ["story", "read", "removed_node"], 1], ["set", ["story", "choices", "removed_node"], "gone"]]],
		["沒有談判紀錄的 40% 合約", RARE, SIGNED, [["set", mu + ["talks"], {"terms": "", "basis": 0, "moves": []}], ["set", ["roster", 0, "contract", "company_share"], 40], ["set", ["roster", 0, "contract", "terms"], "trial"], ["set", ["roster", 0, "loyalty"], 50]]],
		["沒有談判紀錄卻是 70%", ILLEGAL, SIGNED, [["set", mu + ["talks"], {"terms": "", "basis": 0, "moves": []}], ["set", ["roster", 0, "contract", "company_share"], 70]]],
		["對手的談判還開著", RARE, "schema_10_rival_open_mu", []],
		["對手的談判破裂", RARE, KNOWN, []],
		["聽完開價就簽約", RARE, "schema_10_signed_at_opening", []],
		["最後一次提案被回絕後簽約", RARE, "schema_10_signed_after_refusal", []],
		["主亂數不在初始狀態", RARE, "schema_10_random_moved_planning_mu", []],
		["任意的主亂數狀態", RARE, SIGNED, [["set", ["rng_state"], "-9223372036854775808"]]],
		["主亂數狀態超出範圍", ILLEGAL, SIGNED, [["set", ["rng_state"], "9223372036854775808"]]],
		["主亂數狀態為數字", ILLEGAL, SIGNED, [["set", ["rng_state"], 5]]],
		["種子不同", RARE, SIGNED, [["set", ["seed"], "7"]]],
		["兩筆 roster", ILLEGAL, SIGNED, [["append_copy", ["roster"], ["roster", 0]]]],
		["roster 沒有人但已開始", ILLEGAL, SIGNED, [["set", ["roster"], []]]],
		["未知的藝人", ILLEGAL, SIGNED, [["set", ["roster", 0, "id"], "nobody"]]],
		["對手是自己", ILLEGAL, SIGNED, [["set", ["rival_id"], "mu"]]],
		["沒有對手", ILLEGAL, SIGNED, [["set", ["rival_id"], ""]]],
		["未知的對手", ILLEGAL, SIGNED, [["set", ["rival_id"], "nobody"]]],
		["探索階段有對手", ILLEGAL, "schema_10_talks_mu", [["set", ["rival_id"], "yuan"]]],
		["探索階段的現金不同", ILLEGAL, "schema_10_talks_mu", [["set", ["cash"], 59999]]],
		["探索階段已有負債週數", ILLEGAL, "schema_10_talks_mu", [["set", ["debt_weeks"], 1]]],
		["探索階段已有行程", ILLEGAL, "schema_10_talks_mu", [["set", ["plan", "0"], "shift"]]],
		["剛簽約能力加 1", ILLEGAL, SIGNED, [["add", ["roster", 0, "sing"], 1]]],
		["剛簽約就有疲勞", ILLEGAL, SIGNED, [["set", ["roster", 0, "fatigue"], 5]]],
		["剛簽約就有零頭", ILLEGAL, SIGNED, [["set", ["roster", 0, "rests", "sing"], 1]]],
		["剛簽約的現金不同", ILLEGAL, SIGNED, [["add", ["cash"], 1]]],
		["剛簽約就有負債週數", ILLEGAL, SIGNED, [["set", ["debt_weeks"], 1]]],
		["簽約日期不是今天", ILLEGAL, SIGNED, [["add", ["roster", 0, "contract", "signed_day"], -1]]],
		["合約分成與談判不同", ILLEGAL, SIGNED, [["set", ["roster", 0, "contract", "company_share"], 85]]],
		["旗下的談判已結束", ILLEGAL, SIGNED, [["append_copy", mu + ["talks", "moves"], mu + ["talks", "moves", -1]], ["set", mu + ["talks", "moves", -1, "kind"], "ended"], ["set", mu + ["talks", "moves", -1, "asked"], 0]]],
		["沒有談判紀錄，也沒有試演", ILLEGAL, SIGNED, [["set", mu + ["marks"], ["met", "talked"]], ["set", mu + ["talks"], {"terms": "", "basis": 0, "moves": []}], ["set", ["roster", 0, "contract", "company_share"], 40], ["set", ["roster", 0, "contract", "terms"], "trial"]]],
		["對方暫時拒絕", RARE, "schema_10_refused_mu", []],
		["旗下沒有試演", ILLEGAL, SIGNED, [["set", mu + ["marks"], ["met", "talked"]]]],
		["缺少一位新人", ILLEGAL, SIGNED, [["erase", yuan]]],
		["多出一位新人", ILLEGAL, SIGNED, [["copy", yuan, ["scouting", "nobody"]]]],
		["已知別人的天賦", ILLEGAL, SIGNED, [["append", yuan + ["traits", "known"], "born_voice"]]],
		["已知的天賦仍有進度", ILLEGAL, SIGNED, [["set", mu + ["traits", "progress"], {"born_voice": 1}]]],
		["資質不存在", ILLEGAL, SIGNED, [["set", yuan + ["potential", "aptitude"], "nothing"]]],
		["產生版本較新", ILLEGAL, SIGNED, [["set", yuan + ["potential", "generation"], 2]]],
		["拜訪日期晚於今天", ILLEGAL, SIGNED, [["append", yuan + ["visits"], 99]]],
		["關係超出範圍", ILLEGAL, SIGNED, [["set", yuan + ["relationship", "start", "trust"], 101]]],
		["重複的事件", ILLEGAL, KNOWN, [["append_copy", yuan + ["relationship", "events"], yuan + ["relationship", "events", 0]]]],
		["帳本少一筆", ILLEGAL, REPORT, [["erase", ["ledger", 3]]]],
		["帳本兩筆對調", ILLEGAL, REPORT, [["swap", ["ledger"], 0, 1]]],
		["帳本現金改變", ILLEGAL, REPORT, [["add", ["ledger", 4, "cash_after"], 1]]],
		["帳本的藝人收入改變", GAP, REPORT, [["add", ["ledger", 0, "artist_income"], 1]]],
		["帳本收入與之後的現金一起改變", GAP, REPORT, [["raise_income", 0, 1000]]],
		["帳本費用與之後的現金一起改變", GAP, REPORT, [["raise_expense", 1, 777]]],
		["租金與之後的現金一起改變", GAP, REPORT, [["raise_expense", 21, 777]]],
		["最後一格的疲勞與目前的疲勞一起改變", GAP, REPORT, [["set", ["ledger", 20, "fatigue_after"], 0], ["set", ["roster", 0, "fatigue"], 0]]],
		["旗下還沒發現的天賦全部已知", GAP, SIGNED, [["set", mu + ["traits", "progress"], {}], ["know_everything", "mu"]]],
		["對手還沒發現的天賦全部已知", GAP, KNOWN, [["set", yuan + ["traits", "progress"], {}], ["know_everything", "yuan"]]],
		["天賦進度遠超過揭露需要的次數", GAP, KNOWN, [["set", yuan + ["traits", "progress"], {"@negative": 99999}]]],
		["少了一次拜訪", GAP, KNOWN, [["erase", yuan + ["visits", 0]]]],
		["少了一件關係事件", GAP, KNOWN, [["erase", yuan + ["relationship", "events", -1]]]],
		["少了一項情報", GAP, KNOWN, [["erase", yuan + ["facts", 0]]]],
		["帳本倍率改變", ILLEGAL, REPORT, [["add", ["ledger", 1, "effect"], 1]]],
		["週報階段的行程與帳本不同", ILLEGAL, REPORT, [["set", ["plan", "0"], "rehearse"]]],
		["破產後仍在排程", ILLEGAL, "schema_10_bankrupt_mu", [["set", ["phase"], "planning"]]],
		["提早結束", ILLEGAL, REPORT, [["set", ["phase"], "finished"]]],
		["內容版本不同", ILLEGAL, SIGNED, [["set", ["catalog"], 2]]],
		["排程已違反每週打工次數", ILLEGAL, SIGNED, [["set", ["plan"], {"0": "shift", "1": "shift", "2": "shift", "3": "shift", "4": "shift", "5": "shift", "6": "shift"}]]],
		["未執行的超額課程", RARE, SIGNED, [["set", ["plan"], {"0": "vocal", "1": "vocal", "2": "vocal", "3": "vocal", "4": "vocal"}]]],
	])
	# 舊版存檔。第 1 到 3 版沒有的內容不適用，因此只列出該版已經有的欄位。
	for sample: String in ["schema_1_signed", "schema_2", "schema_3_signed", "schema_4_signed", "schema_5_planning", "schema_6_planning_mu", "schema_7_planning_mu", "schema_8_planning_mu", "schema_9_overfull_mu"]:
		cases.append_array([
			["%s：主亂數不在初始狀態" % sample, RARE, sample, [["set", ["rng_state"], "1234567890123456789"]]],
			["%s：兩筆 roster" % sample, ILLEGAL, sample, [["append_copy", ["roster"], ["roster", 0]]]],
			["%s：現金不符" % sample, ILLEGAL, sample, [["add", ["cash"], 1]]],
			["%s：多出未知欄位" % sample, ILLEGAL, sample, [["set", ["unknown"], 1]]],
			["%s：能力多 1" % sample, ILLEGAL, sample, [["add", ["roster", 0, "sing"], 1]]],
		])
		if sample != "schema_1_signed":
			cases.append(["%s：對手是自己" % sample, ILLEGAL, sample, [["copy", ["roster", 0, "id"], ["rival_id"]]]])
	# 舊版存檔帶有之後的版本才有的內容。升級時不可覆蓋或略過。
	cases.append_array([
		["第 5 版已有先天條件", ILLEGAL, "schema_5_planning", [["set", mu + ["potential"], {}]]],
		["第 6 版已有天賦", ILLEGAL, "schema_6_planning_mu", [["set", mu + ["traits"], {}]]],
		["第 7 版已有公式", ILLEGAL, "schema_7_planning_mu", [["set", ["ledger", 0, "formula"], ""]]],
		["第 8 版已有跨過的階段", ILLEGAL, "schema_8_planning_mu", [["set", ["ledger", 0, "crossed"], []]]],
	])
	# 對手保有完整了解的舊版內容。舊樣本都沒有這種情況，因此由同一版「還沒簽約」的樣本移植過來。
	for pair: Array in [["schema_3_signed", "schema_3", "mu"], ["schema_4_signed_60", "schema_4_talks", "mu"], ["schema_5_report", "schema_5_talks", "yuan"], ["schema_6_planning_mu", "schema_6_talks", "yuan"], ["schema_7_planning_mu", "schema_7_talks", "yuan"], ["schema_8_planning_mu", "schema_8_talks", "yuan"], ["schema_9_mixed", "schema_9_talks", "yuan"]]:
		var steps: Array = [["set", ["prep_day"], 13], ["set", ["roster", 0, "contract", "signed_day"], 13]]
		if pair[0] == "schema_3_signed":
			steps.pop_back()
		for field: String in ["marks", "revealed", "visits", "facts", "relationship", "talks"]:
			# 第 3 版還沒有談判。
			if field != "talks" or pair[0] != "schema_3_signed":
				steps.append(["from", pair[1], ["scouting", pair[2], field]])
		if not pair[0].substr(7, 1) in ["3", "4", "5", "6"]:
			# 第 7 版起記錄已知的天賦，試演過就會知道這一項。
			steps.append(["set", ["scouting", pair[2], "traits", "known"], ["immersion"]])
		cases.append(["%s：對手保有完整了解" % pair[0], RARE, pair[0], steps])
	return cases


## 修改之後的內容與它的格式版本。
static func build(case: Array) -> Dictionary:
	var envelope: Dictionary = JSON.parse_string(Golden.sample_bytes(case[2]).get_string_from_utf8())
	var schema: int = int(envelope["schema"])
	envelope.erase("schema")
	envelope.erase("checksum")
	for step: Array in case[3]:
		_apply(envelope, step)
	return {"schema": schema, "body": envelope}


static func _apply(body: Dictionary, step: Array) -> void:
	match step[0]:
		"set":
			_put(body, step[1], Golden.normalized(_named(body, step[2])))
		"add":
			_put(body, step[1], _at(body, step[1]) + step[2])
		"erase":
			var parent: Variant = _at(body, step[1].slice(0, -1))
			if parent is Array:
				parent.remove_at(posmod(step[1][-1], parent.size()))
			else:
				parent.erase(step[1][-1])
		"append":
			_at(body, step[1]).append(step[2])
		"append_copy":
			_at(body, step[1]).append(_at(body, step[2]).duplicate(true))
		"copy":
			var value: Variant = _at(body, step[1])
			_put(body, step[2], value.duplicate(true) if value is Dictionary or value is Array else value)
		"swap":
			var list: Array = _at(body, step[1])
			var first: Variant = list[step[2]]
			list[step[2]] = list[step[3]]
			list[step[3]] = first
		"raise_income":
			for index: int in range(step[1], body["ledger"].size()):
				body["ledger"][index]["cash_after"] += step[2]
			body["ledger"][step[1]]["income"] += step[2]
			body["cash"] += step[2]
		"raise_expense":
			for index: int in range(step[1], body["ledger"].size()):
				body["ledger"][index]["cash_after"] -= step[2]
			body["ledger"][step[1]]["expense"] += step[2]
			body["cash"] -= step[2]
		"know_everything":
			var traits: Dictionary = body["scouting"][step[1]]["traits"]
			traits["known"] = traits["cores"] + traits["positives"] + [traits["negative"]]
		"from":
			var other: Dictionary = JSON.parse_string(Golden.sample_bytes(step[1]).get_string_from_utf8())
			_put(body, step[2], _at(other, step[2]))


## 天賦因存檔而異，因此以 @negative 代表這位對手的負面特質。
static func _named(body: Dictionary, value: Variant) -> Variant:
	return {body["scouting"]["yuan"]["traits"]["negative"]: value["@negative"]} if value is Dictionary and value.has("@negative") else value


static func _at(body: Variant, path: Array) -> Variant:
	for key: Variant in path:
		body = body[key]
	return body


static func _put(body: Dictionary, path: Array, value: Variant) -> void:
	_at(body, path.slice(0, -1))[path[-1]] = value


## 自動改壞每一個欄位：移除、換成別的型別、換成負數、在每個物件加入未知欄位。
## 長清單只取第一筆，thorough 為真時再加上最後一筆。逐一交給 visit(說明, 內容)，結束後內容不變。
static func damage(body: Dictionary, thorough: bool, visit: Callable) -> void:
	_damage(body, body, "", thorough, visit)


static func _damage(root: Dictionary, node: Variant, path: String, thorough: bool, visit: Callable) -> void:
	if node is Dictionary:
		node["zz_unknown"] = 1.0
		visit.call("%s/+未知" % path, root)
		node.erase("zz_unknown")
		for key: Variant in node.keys():
			var kept: Variant = node[key]
			var order: Array = node.keys()
			node.erase(key)
			visit.call("%s/%s 移除" % [path, key], root)
			for changed: Array in _replacements(kept):
				node[key] = changed[1]
				visit.call("%s/%s %s" % [path, key, changed[0]], root)
			node[key] = kept
			_restore_order(node, order)
			_damage(root, kept, "%s/%s" % [path, key], thorough, visit)
	elif node is Array:
		for index: int in ([0, node.size() - 1] if thorough and node.size() > 1 else range(mini(node.size(), 1))):
			var kept: Variant = node[index]
			for changed: Array in _replacements(kept):
				node[index] = changed[1]
				visit.call("%s[%d] %s" % [path, index, changed[0]], root)
			node[index] = kept
			_damage(root, kept, "%s[%d]" % [path, index], thorough, visit)


static func _replacements(value: Variant) -> Array:
	if value is float:
		return [["改為文字", "x"], ["改為負數", -1.0 if value != -1.0 else -2.0]]
	if value is String:
		return [["改為數字", 1.0], ["改為未知文字", "zz_unknown"]]
	if value is bool:
		return [["改為文字", "x"], ["相反", not value]]
	return [["改為文字", "x"], ["改為 null", null]]


static func _restore_order(node: Dictionary, order: Array) -> void:
	for key: Variant in order:
		var value: Variant = node[key]
		node.erase(key)
		node[key] = value


## 自動改壞之後仍然接受的位置，依性質分類。每一項都必須符合其中一種，新的接受項目才不會混進來。
## 說明見 docs/BASELINE.md。順序有意義，先符合的優先。
const ACCEPTED: Array[Array] = [
	["遊戲版本只供顯示", RARE, "^/game_version "],
	["劇情、情報、做法、來源與約定可以已從資料移除", RARE, "( 改為未知文字|^/story/read/\\+未知)$"],
	["無法發現少了一筆劇情或天賦進度", GAP, "^(/story/|/scouting/\\w+/traits/progress/).* 移除$"],
	["關係事件的變化只檢查範圍", GAP, "/relationship/events\\[\\d+\\]/.* (移除|改為負數|相反)$"],
	["第 2 版的已讀清單會把數字轉成文字", GAP, "^/story/read\\[0\\] 改為數字$"],
]


## 這個接受項目屬於哪一種。不屬於任何一種時為空字串。
static func classify(where: String) -> String:
	for rule: Array in ACCEPTED:
		if RegEx.create_from_string(rule[2]).search(where):
			return rule[0]
	return ""
