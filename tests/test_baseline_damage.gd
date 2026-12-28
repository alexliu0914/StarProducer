extends BaselineCase
## 逐一改壞每一版樣本的每個欄位，接受與拒絕都必須與重構前相同。
## 檔案記下總數與各種拒絕的原因，以及仍被接受的項目與讀到的內容的指紋。


func test_every_damaged_field_gets_the_same_verdict() -> void:
	var actual: Dictionary = GoldenBaseline.new().judge_damage()
	compare("damaged", actual, GoldenBaseline.DAMAGED.size())
	var total: int = 0
	var accepted: int = 0
	var used: Dictionary[String, bool] = {}
	for name: String in actual:
		total += actual[name]["total"]
		accepted += actual[name]["accepted"].size()
		check_eq(actual[name]["accepted"].size() + actual[name]["rejected"].values().reduce(func(sum: int, count: int) -> int: return sum + count, 0), actual[name]["total"], "%s 的每一種都有結果" % name)
		for where: String in actual[name]["accepted"]:
			var kind: String = GoldenCases.classify(where)
			if check_that(kind != "", "%s 接受了沒有分類的 %s" % [name, where]):
				used[kind] = true
	check(total > 6000 and accepted > 500 and accepted < total / 4.0, "共 %d 種損壞，接受 %d 種" % [total, accepted])
	for rule: Array in GoldenCases.ACCEPTED:
		check(used.has(rule[0]), "分類「%s」仍然有對應的項目" % rule[0])


## 改壞之後會還原，每一項才只有一處不同，而且每一項都真的改變了內容。
func test_the_original_content_is_restored() -> void:
	for name: String in ["schema_10_rival_known_mu", "schema_10_report_yuan"]:
		var body: Dictionary = JSON.parse_string(Golden.sample_bytes(name).get_string_from_utf8())
		var before: String = JSON.stringify(body, "", false)
		var seen: Dictionary[String, bool] = {}
		GoldenCases.damage(body, true, func(where: String, changed: Dictionary) -> void:
			seen[where] = JSON.stringify(changed, "", false) != before)
		check_eq(JSON.stringify(body, "", false), before, "結束後內容與順序都不變")
		check(seen.values().all(func(is_changed: bool) -> bool: return is_changed), "每一項都真的改變了內容 %s" % [seen.keys().filter(func(where: String) -> bool: return not seen[where])])
		for where: String in ["/cash 移除", "/roster[0]/loyalty 改為負數", "/scouting/yuan/talks/moves[0]/kind 改為未知文字", "/scouting/mu/traits/+未知", "/rng_state 改為數字"]:
			check(seen.has(where), "包含 %s" % where)
