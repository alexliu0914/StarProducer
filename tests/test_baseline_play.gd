extends BaselineCase
## 正式經營、舊存檔接著玩、開新遊戲與亂數，都必須與重構前逐欄相同。

const RUNS: int = 54
const CONTINUATIONS: int = 139

var _base: GoldenBaseline = GoldenBaseline.new()


## 兩位人物、八種分成，各以三種方式經營四週，另外各走一次現金邊界。
func test_every_deal_and_plan_gives_the_same_month() -> void:
	var actual: Dictionary = {}
	var names: Dictionary[String, Array] = GoldenBaseline.run_names()
	for name: String in names:
		actual[name] = _base.run.callv(names[name])
	compare("runs", actual, RUNS)
	_check_nothing_leaked(actual)
	for step: Dictionary in steps_of(actual, "signed"):
		check(step["after"]["phase"] == "PLANNING" and step["after"]["signed"] != null, "真的簽約了")
	var reasons: Dictionary = {}
	for step: Dictionary in steps_of(actual, "week"):
		for row: String in step["report"]["entries"]:
			reasons[row.get_slice("|", 2)] = true
	check(reasons.has_all(["PLANNED", "EXHAUSTED", "NO_CASH", "RENT", "LOCKED", "WEEKLY_LIMIT"]), "涵蓋的停課原因 %s" % [reasons.keys()])
	var edge: Array = ["mu_70_edge", "yuan_70_edge"].map(func(name: String) -> Dictionary: return steps_of({name: actual[name]}, "week")[2]["after"])
	check_eq(edge.map(func(after: Dictionary) -> Array: return [after["cash"], after["debt_weeks"]]), [[0, 0], [1500, 0]], "現金剛好 0 元不算負債，另一位剛好付得起一堂課")
	var last: Array = steps_of({"edge": actual["yuan_70_edge"]}, "week")[3]["report"]["entries"]
	check_eq([last[0].get_slice("|", 2), last[3].get_slice("|", 2)], ["PLANNED", "NO_CASH"], "剛好付得起的一堂，以及下一堂")
	var ends: Array = steps_of(actual, "end").map(func(step: Dictionary) -> bool: return step["after"]["bankrupt"])
	# 只上最貴的課時，第三週就破產並提早結束，也實際上了高階課程。
	var lavish: Dictionary = {"mu": actual["mu_50_lavish"]}
	var early: Dictionary = steps_of(lavish, "end")[0]["after"]
	check_eq([early["phase"], early["week"], early["bankrupt"], steps_of(lavish, "week").size()], ["FINISHED", 3, true, 3], "提早破產")
	check(steps_of(lavish, "week").any(func(step: Dictionary) -> bool: return step["report"]["entries"].any(func(row: String) -> bool: return row.get_slice("|", 4) == "songwriting")), "上過高階課程")
	# 輪流拜訪時，兩位隔幾天沒去各自計算。
	for id: String in GoldenBaseline.PEOPLE:
		var days: Array = steps_of({id: actual["%s_alternate" % id]}, "day")
		var other: String = "yuan" if id == "mu" else "mu"
		check_eq([days.size(), days[5]["people"][id]["record"]["queries"]["days_since_visit"], days[5]["people"][other]["record"]["queries"]["days_since_visit"]], [7, 5, 1], "隔幾天沒去看 %s" % id)
	var debts: Dictionary = {}
	for key: String in actual:
		var weeks: Array = steps_of({key: actual[key]}, "week").map(func(step: Dictionary) -> int: return step["after"]["debt_weeks"])
		for index: int in range(1, weeks.size()):
			debts["%d 到 %d" % [weeks[index - 1], weeks[index]]] = true
	check(debts.has_all(["0 到 0", "0 到 1", "1 到 2"]), "負債週數的變化 %s" % [debts.keys()])
	check(ends.count(true) >= 8 and ends.count(false) >= 24, "破產 %d 場，正常結束 %d 場" % [ends.count(true), ends.count(false)])


## 每一份舊樣本都走到結束。探索中的樣本對兩位人物各走一次談判、簽約與經營。
func test_every_sample_continues_to_the_same_end() -> void:
	var actual: Dictionary = {}
	for name: String in GoldenBaseline.continued_samples():
		actual.merge(_base.continuations(name))
	compare("continuations", actual, CONTINUATIONS)
	var scouting: int = GoldenBaseline.continued_samples().filter(func(name: String) -> bool:
		return JSON.parse_string(Golden.sample_bytes(name).get_string_from_utf8())["phase"] == "scouting").size()
	check(steps_of(actual, "try_early").any(func(step: Dictionary) -> bool: return step["outcomes"]["is_refused"] and step["outcomes"]["can_start_over"]), "包含對方暫時拒絕的情況")
	check(scouting > 25, "探索中的樣本 %d 份" % scouting)
	_check_nothing_leaked(actual)
	check(steps_of(actual, "end").all(func(step: Dictionary) -> bool: return step["after"]["phase"] == "FINISHED"), "全部走到結束")
	check_eq(steps_of(actual, "sign").filter(func(step: Dictionary) -> bool: return step["outcome"] == "OK").size(), scouting * GoldenBaseline.PEOPLE.size(), "%d 份探索中的樣本，對兩位人物都真的簽約" % scouting)
	check_eq(steps_of(actual, "week").filter(_is_idle).size(), 2, "除了刻意什麼都不做的兩場，每一週都真的有行程")
	check_eq(["schema_10_debt_mu:rescue", "schema_10_debt_yuan:rescue", "schema_10_debt_mu:idle", "schema_10_debt_yuan:idle"].map(func(key: String) -> int: return steps_of({key: actual[key]}, "end")[0]["after"]["debt_weeks"]), [0, 0, 2, 2], "負債後救回與破產")
	var capped: bool = steps_of(actual, "week").any(func(step: Dictionary) -> bool: return step["report"]["entries"].any(func(row: String) -> bool: return row.get_slice("|", 2) == "CAPPED"))
	check(capped, "涵蓋沒有成長空間的停課")
	# 到達上限的那一堂只成長到上限為止，而且不留零頭。
	var trimmed: Array = steps_of({"capped": actual["schema_10_capped"]}, "week")[0]["report"]["entries"].filter(func(row: String) -> bool: return row.get_slice("|", 9) == "sing")
	check(trimmed.size() >= 2 and trimmed[-1].get_slice("|", 18) == "0" and int(trimmed[-1].get_slice("|", 11)) - int(trimmed[-1].get_slice("|", 10)) < int(trimmed[0].get_slice("|", 11)) - int(trimmed[0].get_slice("|", 10)), "成長被個人上限截斷 %s" % [trimmed])


static func _is_idle(step: Dictionary) -> bool:
	return step["report"]["entries"].all(func(row: String) -> bool: return row.get_slice("|", 3) in ["rest", ""])


## 查詢與預覽不改變內容或亂數，預覽等於結算，讀回之後完全相同，結束之後不能再改變。
func _check_nothing_leaked(actual: Dictionary) -> void:
	for step: Dictionary in steps_of(actual, "week"):
		check(step["queries_changed"].is_empty() and step["preview_differs"].is_empty() and step["reload_differs"].is_empty() and step["outcome"] == "OK",
			"第 %d 週：%s %s %s" % [step["week"], step["queries_changed"], step["preview_differs"], step["reload_differs"]])
	for kind: String in ["try_everything", "try_invalid", "try_early", "try_in_report"]:
		for step: Dictionary in steps_of(actual, kind):
			check(step["changed"].is_empty(), "%s 改變了 %s" % [kind, step["changed"]])
	for step: Dictionary in steps_of(actual, "try_early") + steps_of(actual, "try_in_report"):
		check(not JSON.stringify(step["outcomes"]).contains('"OK"'), "探索階段與看週報時不合法的指令 %s" % [step["outcomes"]])
	# 自動存檔在發出訊號時進行，那時必須已經換好階段、歸屬、週次與日期。被拒絕的指令不發出訊號。
	for step: Dictionary in steps_of(actual, "sign"):
		check(step["signals"].size() == 1 and (step["signals"][0] as String).begins_with("progressed PLANNING ") and not (step["signals"][0] as String).contains(" - "), "簽約的訊號 %s" % [step["signals"]])
	for step: Dictionary in steps_of(actual, "week"):
		check(step["signals"].size() == 1 and (step["signals"][0] as String).begins_with("progressed REPORT "), "結算的訊號 %s" % [step["signals"]])
	for step: Dictionary in steps_of(actual, "close_report"):
		check(step["signals"].size() == 1 and not (step["signals"][0] as String).contains("REPORT"), "看完週報的訊號 %s" % [step["signals"]])
	for kind: String in ["try_everything", "try_invalid", "try_early", "try_in_report"]:
		for step: Dictionary in steps_of(actual, kind):
			check(step["signals"].is_empty(), "%s 發出了 %s" % [kind, step["signals"]])
	# 不合法的指令一種也沒有成功。
	for step: Dictionary in steps_of(actual, "try_invalid"):
		check(not JSON.stringify(step["outcomes"]).contains('"OK"') and step["outcomes"].size() == 8, "不合法的指令 %s" % [step["outcomes"]])
	# 主亂數從讀檔到結束都沒有前進。
	for key: String in actual:
		var states: Dictionary = {}
		for step: Dictionary in actual[key]:
			if step.get("after") is Dictionary:
				states[JSON.stringify(step["after"]["random"])] = true
		check_eq(states.size(), 1, "%s 的主亂數" % key)


func test_new_games_start_the_same() -> void:
	var actual: Dictionary = {}
	for seed_value: int in GoldenBaseline.SEEDS:
		actual[str(seed_value)] = _base.new_game(seed_value)
	compare("new_games", actual, GoldenBaseline.SEEDS.size())
	var states: Dictionary = {}
	for key: String in actual:
		states[actual[key]["random"]["state"]] = true
		check_eq(actual[key]["random"]["seed"], key, "種子")
	check_eq(states.size(), GoldenBaseline.SEEDS.size(), "每個種子的主亂數不同")


## 正式流程的主亂數永遠停在初始狀態，因此讀檔時遺失狀態也看不出來。這幾份樣本的主亂數已經前進過。
func test_a_moved_random_state_continues_after_loading() -> void:
	for name: String in ["schema_10_random_moved_scouting_mu", "schema_10_random_moved_scouting_yuan", "schema_10_random_moved_planning_mu", "schema_10_random_moved_planning_yuan"]:
		var unbroken: SeededRng = SeededRng.new(21)
		var fresh: String = unbroken.to_save()["rng_state"]
		for roll: int in 5:
			unbroken.roll(1, 6)
		var session: GameSession = _base.load_sample(name).session
		check(session.rng.to_save()["rng_state"] != fresh, "%s 不在初始狀態" % name)
		check_eq(session.rng.to_save()["seed"], "21", "種子")
		check_eq(GoldenCapture.random(session.rng), GoldenCapture.random(unbroken), "%s 接續原本的結果" % name)
		check_eq(range(5).map(func(_index: int) -> int: return session.rng.roll(1, 1000000)), range(5).map(func(_index: int) -> int: return unbroken.roll(1, 1000000)), "%s 正式抽取的結果" % name)


## 在副本上走完探索、簽約與四週，原本的遊戲完全不變。預覽與查詢都依賴這一點。
func test_playing_a_copy_never_changes_the_original() -> void:
	for sample: Array in [["schema_10_talks_every_kind_yuan_1", "mu"], ["schema_10_talks_every_kind_mu_1", "mu"], ["schema_10_planning_yuan", ""]]:
		var original: GameSession = _base.load_sample(sample[0]).session
		var before: Dictionary = GoldenCapture.full(original)
		var copy: GoldenScript = GoldenScript.new(GameSession.new(original.catalog, original.state.copy(), SeededRng.from_save(original.rng.to_save())), _base.content.story)
		if sample[1]:
			copy.court_and_sign(sample[1])
		copy.manage("varied", true)
		check(copy.session.state.phase == GameState.Phase.FINISHED, "%s 的副本走到結束" % sample[0])
		same(Golden.normalized(before), GoldenCapture.full(original), "%s 的原本內容" % sample[0])
