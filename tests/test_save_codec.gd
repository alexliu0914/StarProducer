extends SaveTestCase
## 遊戲狀態與存檔資料的轉換，以及內容檢查。


func _decode(body: Dictionary, content: Catalog = catalog()) -> LoadResult:
	return SaveCodec.decode(body, content)


func test_every_situation_survives_a_json_round_trip() -> void:
	var samples: Dictionary[String, GameSession] = sample_sessions()
	for label: String in samples:
		var original: GameSession = samples[label]
		var result: LoadResult = _decode(body_of(original), original.catalog)
		check_eq(result.errors, PackedStringArray(), label)
		check_same(result.session, original, label)


func test_samples_cover_every_phase_and_reason() -> void:
	var phases: Dictionary[int, bool] = {}
	var reasons: Dictionary[int, bool] = {}
	var samples: Dictionary[String, GameSession] = sample_sessions()
	for session: GameSession in samples.values():
		phases[session.state.phase] = true
		for page: Array in session.state.ledger.values():
			for entry: LedgerEntry in page:
				reasons[entry.reason] = true
	check_eq(phases.size(), GameState.Phase.size(), "涵蓋所有階段")
	check_eq(reasons.size(), LedgerEntry.Reason.size(), "涵蓋所有原因")
	check(samples["破產"].is_bankrupt(), "破產樣本")
	check(not samples["正常結束"].is_bankrupt(), "正常結束樣本")
	check_eq(samples["負債救援期"].state.debt_weeks, 1, "救援期樣本")
	check_eq(samples["負債救援期"].state.phase, GameState.Phase.PLANNING, "救援期仍可排程")


func test_saved_layout_uses_stable_text_ids() -> void:
	var session: GameSession = new_session()
	var yuan: CandidateState = session.state.candidates["yuan"]
	session.state.prep_day = 4
	yuan.visits = [1, 3]
	yuan.facts["saved_show"] = true
	RelationshipRules.act(session.catalog.people, "yuan", yuan.relationship, "pity", "node")
	session.set_slot(0, "shift")
	session.set_slot(20, "vocal")
	var body: Dictionary = SaveCodec.encode(session, 1700000000, "9.9.9")
	body.erase("rng_state")
	check_eq(body, {
		"catalog": 1, "game_version": "9.9.9", "saved_at": 1700000000, "seed": "42",
		"frame": {"starting_cash": 60000, "final_week": 4, "debt_grace_weeks": 1},
		"week": 1, "phase": "planning", "cash": 60000, "debt_weeks": 0,
		"roster": [{"id": "mu", "sing": 320, "act": 180, "dance": 160, "charm": 270, "speech": 180, "create": 350, "rests": {"sing": 0, "act": 0, "dance": 0, "charm": 0, "speech": 0, "create": 0}, "fatigue": 0, "contract": {"terms": "trial", "company_share": 40, "signed_day": 1, "promises": []}, "loyalty": 50}],
		"plan": {"0": "shift", "20": "vocal"}, "ledger": [],
		"rival_id": "yuan",
		"scouting": {
			"mu": {"potential": {"generation": 1, "aptitude": "promising", "start": {"sing": 320, "act": 180, "dance": 160, "charm": 270, "speech": 180, "create": 350}, "caps": {"sing": 900, "act": 500, "dance": 740, "charm": 865, "speech": 750, "create": 950}},
				"traits": {"generation": 1, "cores": ["writing_spark", "quick_wit"], "positives": ["ideas", "camera_ease"], "negative": "stiff", "known": ["writing_spark", "quick_wit"], "progress": {}},
				"marks": ["met", "talked", "auditioned"], "revealed": [], "visits": [], "facts": [], "relationship": {
				"start": {"trust": 100, "preference": 100, "respect": 100, "familiarity": 100, "affinity": 100, "wariness": 0}, "events": []},
				"talks": {"terms": "trial", "basis": 60, "moves": [{"day": 1, "kind": "opened", "asked": 0, "offer": 40}]}},
			"yuan": {"potential": {"generation": 1, "aptitude": "promising", "start": {"sing": 180, "act": 320, "dance": 170, "charm": 290, "speech": 290, "create": 215}, "caps": {"sing": 500, "act": 900, "dance": 750, "charm": 895, "speech": 895, "create": 800}},
				"traits": {"generation": 1, "cores": ["writing_spark", "quick_wit"], "positives": ["ideas", "camera_ease"], "negative": "stiff", "known": [], "progress": {}},
				"marks": [], "revealed": [], "visits": [1, 3], "facts": ["saved_show"], "relationship": {
				"start": {"trust": 30, "preference": 30, "respect": 30, "familiarity": 0, "affinity": 35, "wariness": 45},
				"events": [{"source": "node", "approach": "pity", "change": {"trust": -5, "preference": -6, "respect": -8, "affinity": -4, "wariness": 8}, "setback": true}]}, "talks": {"terms": "", "basis": 0, "moves": []}},
		},
		"story": {"read": {}, "choices": {}, "skipped": []}, "prep_day": 4,
	}, "存檔欄位")
	session.commit_week(session.state.plan)
	body = SaveCodec.encode(session, 0, "")
	check_eq(body["phase"], "report", "階段代號")
	check_eq(body["ledger"].size(), 22, "一週 22 筆")
	check_eq(body["ledger"][0], {
		"week": 1, "slot": 0, "reason": "planned", "planned_id": "shift", "action_id": "shift",
		"income": 2000, "artist_income": 3000, "expense": 0, "cash_after": 62000, "stat": "",
		"ability_before": 0, "ability_after": 0, "formula": "", "gain": 0, "stage": 0, "effect": 0, "condition": 0, "crossed": [], "rest": 0, "fatigue_before": 0, "fatigue_after": 12,
	}, "帳本欄位")
	check_eq([body["ledger"][21]["reason"], body["ledger"][21]["slot"]], ["rent", -1], "租金紀錄")


func test_rng_continues_exactly_where_it_stopped() -> void:
	for seed_value: int in [42, -5, 9223372036854775807]:
		var session: GameSession = Baseline.new_game(catalog(), seed_value)
		for count: int in 7:
			session.rng.roll(0, 1000000)
		var restored: GameSession = _decode(body_of(session)).session
		for count: int in 20:
			check_eq(restored.rng.roll(0, 1000000), session.rng.roll(0, 1000000), "種子 %d 第 %d 次" % [seed_value, count])


func test_restored_games_share_nothing() -> void:
	var original: GameSession = session_at(3)
	var before: Dictionary = dump_session(original)
	var body: Dictionary = SaveCodec.encode(original, 0, "")
	var first: GameSession = _decode(body).session
	var second: GameSession = _decode(body).session
	first.state.artist.abilities["sing"] = 1
	first.state.artist.fatigue = 99
	first.state.plan.slots[5] = "drama"
	first.state.cash = 1
	(first.state.ledger[1][0] as LedgerEntry).income = 1
	first.state.ledger.erase(2)
	first.rng.roll(0, 9)
	body["roster"][0]["sing"] = 2
	body["ledger"][0]["income"] = 2
	check_eq(dump_session(original), before, "原本的遊戲不變")
	check_eq(dump_session(second), before, "另一份讀出的遊戲不變")


func test_restored_reports_stay_isolated_from_the_ledger() -> void:
	var original: GameSession = session_at(3)
	var restored: GameSession = _decode(body_of(original)).session
	for week: int in [1, 2]:
		check(restored.state.ledger[week].is_read_only(), "第 %d 週帳本唯讀" % week)
		check_eq(dump(restored.report(week)), dump(original.report(week)), "第 %d 週週報" % week)
	var edited: WeekReport = restored.report(1)
	edited.entries[0].cash_after = -999
	edited.entries.clear()
	check_eq(dump(restored.report(1)), dump(original.report(1)), "修改週報後重新取得")


## 每一項都從合法存檔改壞一處。
func _event(change: Dictionary) -> Dictionary:
	return {"source": "a", "approach": "listen", "change": change, "setback": false}


## SAVE-005C 之前這三種都會讓整份存檔讀不出來。還沒執行的行程不符合排程限制不是存檔的錯誤，照常讀取並原樣保留。
func test_unsettled_plan_may_break_planning_limits() -> void:
	var planning: GameSession = session_at(3)
	planning.set_slot(0, "shift")
	var cases: Dictionary[String, Callable] = {
		"未知行程": func(b: Dictionary) -> void: b["plan"]["1"] = "fly",
		"事件專用行程": func(b: Dictionary) -> void: b["plan"]["1"] = "joint",
		"打工超過上限": func(b: Dictionary) -> void:
			for slot: int in 7:
				b["plan"][str(slot)] = "shift",
	}
	for name: String in cases:
		var body: Dictionary = body_of(planning)
		cases[name].call(body)
		var result: LoadResult = _decode(body)
		check_eq(result.status, LOADED, "%s：%s" % [name, "；".join(result.errors)])
		if result.session:
			check_eq(SaveCodec.encode(result.session, 0, "")["plan"], body["plan"], "%s：行程原樣保留" % name)
			check(result.session.check_plan(result.session.current_plan()) != GameSession.Outcome.OK, "%s：修正前不能結算" % name)
			check(not result.session.plan_problems(result.session.current_plan()).is_empty(), "%s：列出有問題的格子" % name)


func test_rejects_illegal_content() -> void:
	var planning: GameSession = session_at(3)
	planning.set_slot(0, "shift")
	var cases: Array[Array] = [
		["缺少 cash", func(b: Dictionary) -> void: b.erase("cash"), "缺少欄位 cash"],
		["未知欄位", func(b: Dictionary) -> void: b["extra"] = 1, "未知欄位 extra"],
		["現金為文字", func(b: Dictionary) -> void: b["cash"] = "62000", "cash"],
		["現金為小數", func(b: Dictionary) -> void: b["cash"] = 1.5, "cash"],
		["現金超過精度", func(b: Dictionary) -> void: b["cash"] = 9007199254740992.0, "cash"],
		["現金為無限大", func(b: Dictionary) -> void: b["cash"] = INF, "cash"],
		["現金為布林", func(b: Dictionary) -> void: b["cash"] = true, "cash"],
		["存檔時間為負", func(b: Dictionary) -> void: b["saved_at"] = -1.0, "saved_at"],
		["遊戲版本型別", func(b: Dictionary) -> void: b["game_version"] = 1.0, "game_version"],
		["種子為數字", func(b: Dictionary) -> void: b["seed"] = 42.0, "亂數"],
		["種子 20 位數", func(b: Dictionary) -> void: b["seed"] = "9".repeat(20), "亂數"],
		["種子超長", func(b: Dictionary) -> void: b["seed"] = "9".repeat(26), "亂數"],
		["亂數狀態超過 64 位元", func(b: Dictionary) -> void: b["rng_state"] = "9223372036854775808", "亂數"],
		["第 0 週", func(b: Dictionary) -> void: b["week"] = 0.0, "week"],
		["超過最後一週", func(b: Dictionary) -> void: b["week"] = 5.0, "week"],
		["週次比帳本多", func(b: Dictionary) -> void: b["week"] = 4.0, "帳本"],
		["週次比帳本少", func(b: Dictionary) -> void: b["week"] = 2.0, "帳本"],
		["未知階段", func(b: Dictionary) -> void: b["phase"] = "sleeping", "phase"],
		["階段為多層陣列", func(b: Dictionary) -> void: b["phase"] = JSON.parse_string("[".repeat(150) + "]".repeat(150)), "phase"],
		["階段為數字", func(b: Dictionary) -> void: b["phase"] = 1.0, "phase"],
		["尚未到期卻結束", func(b: Dictionary) -> void:
			b["phase"] = "finished"
			b["week"] = 2.0
			b["plan"] = {}, "結束"],
		["已簽約卻在探索", func(b: Dictionary) -> void: b["phase"] = "scouting", "探索"],
		["負債週數不符", func(b: Dictionary) -> void: b["debt_weeks"] = 1.0, "debt_weeks"],
		["名單型別", func(b: Dictionary) -> void: b["roster"] = {}, "roster"],
		["沒有藝人", func(b: Dictionary) -> void: b["roster"] = [], "roster"],
		["兩位藝人", func(b: Dictionary) -> void: b["roster"].append(b["roster"][0]), "roster"],
		["未知藝人", func(b: Dictionary) -> void: b["roster"][0]["id"] = "nobody", "未知藝人 nobody"],
		["藝人 ID 為空陣列", func(b: Dictionary) -> void: b["roster"][0]["id"] = [], "未知藝人"],
		["藝人 ID 為陣列", func(b: Dictionary) -> void: b["roster"][0]["id"] = [1.0, 2.0], "未知藝人"],
		["藝人 ID 為多層陣列", func(b: Dictionary) -> void: b["roster"][0]["id"] = JSON.parse_string("[".repeat(150) + "]".repeat(150)), "未知藝人"],
		["藝人缺欄位", func(b: Dictionary) -> void: b["roster"][0].erase("act"), "缺少欄位 act"],
		["能力超過上限", func(b: Dictionary) -> void: b["roster"][0]["sing"] = 901.0, "sing"],
		["能力為負", func(b: Dictionary) -> void: b["roster"][0]["sing"] = -1.0, "sing"],
		["能力與帳本不符", func(b: Dictionary) -> void: b["roster"][0]["sing"] = 400.0, "帳本"],
		["未訓練的能力改變", func(b: Dictionary) -> void: b["roster"][0]["act"] = 200.0, "帳本"],
		["疲勞超過 100", func(b: Dictionary) -> void: b["roster"][0]["fatigue"] = 101.0, "fatigue"],
		["疲勞與帳本不符", func(b: Dictionary) -> void: b["roster"][0]["fatigue"] = 50.0, "帳本"],
		["行程型別", func(b: Dictionary) -> void: b["plan"] = [], "plan"],
		["行程動作型別", func(b: Dictionary) -> void: b["plan"]["1"] = 5.0, "plan"],
		["格子超出範圍", func(b: Dictionary) -> void: b["plan"]["21"] = "vocal", "plan"],
		["格子超長", func(b: Dictionary) -> void: b["plan"]["9".repeat(26)] = "vocal", "plan"],
		["格子不是數字", func(b: Dictionary) -> void: b["plan"]["x"] = "vocal", "plan"],
		["格子寫法重複", func(b: Dictionary) -> void: b["plan"]["00"] = "vocal", "plan"],
		["行程是空字串", func(b: Dictionary) -> void: b["plan"]["1"] = "", "plan"],
		["行程過長", func(b: Dictionary) -> void: b["plan"]["1"] = "x".repeat(65), "plan"],
		["現金與帳本不符", func(b: Dictionary) -> void: b["cash"] = 62001.0, "現金"],
		["帳本型別", func(b: Dictionary) -> void: b["ledger"] = {}, "ledger"],
		["帳本少一筆", func(b: Dictionary) -> void: b["ledger"].pop_back(), "帳本"],
		["帳本中間少一筆", func(b: Dictionary) -> void: b["ledger"].remove_at(3), "帳本"],
		["帳本少一整週", func(b: Dictionary) -> void: b["ledger"] = b["ledger"].slice(22), "帳本"],
		["帳本整週重複", func(b: Dictionary) -> void: b["ledger"].append_array(b["ledger"].slice(22)), "帳本"],
		["同週取代另一週", func(b: Dictionary) -> void: b["ledger"] = b["ledger"].slice(0, 22) + b["ledger"].slice(0, 22), "帳本"],
		["帳本順序錯誤", func(b: Dictionary) -> void: b["ledger"].reverse(), "帳本"],
		["紀錄不是物件", func(b: Dictionary) -> void: b["ledger"][4] = 1.0, "帳本"],
		["紀錄缺欄位", func(b: Dictionary) -> void: b["ledger"][4].erase("stat"), "缺少欄位 stat"],
		["紀錄未知欄位", func(b: Dictionary) -> void: b["ledger"][4]["note"] = "", "未知欄位 note"],
		["紀錄未知動作", func(b: Dictionary) -> void:
			b["ledger"][0]["action_id"] = "fly"
			b["ledger"][0]["planned_id"] = "fly", "未知行程 fly"],
		["紀錄未知原因", func(b: Dictionary) -> void: b["ledger"][0]["reason"] = "luck", "reason"],
		["格子紀錄寫成租金", func(b: Dictionary) -> void: b["ledger"][0]["reason"] = "rent", "帳本"],
		["照排程卻執行別的動作", func(b: Dictionary) -> void: b["ledger"][0]["planned_id"] = "vocal", "帳本"],
		["紀錄金額被改", func(b: Dictionary) -> void: b["ledger"][0]["income"] = 9999.0, "現金"],
		["只有週次寫錯", func(b: Dictionary) -> void: b["ledger"][30]["week"] = 1.0, "week"],
		["只有格子寫錯", func(b: Dictionary) -> void: b["ledger"][3]["slot"] = 4.0, "slot"],
		["只有餘額寫錯", func(b: Dictionary) -> void: b["ledger"][5]["cash_after"] += 1.0, "現金"],
		["最後一次訓練能力倒退", func(b: Dictionary) -> void:
			b["ledger"][26]["ability_after"] = 320.0
			b["roster"][0]["sing"] = 320.0, "下降"],
		["紀錄金額為負", func(b: Dictionary) -> void: b["ledger"][0]["expense"] = -1.0, "expense"],
		["紀錄能力跳號", func(b: Dictionary) -> void: b["ledger"][1]["ability_before"] = 1.0, "帳本"],
		["紀錄能力倒退", func(b: Dictionary) -> void: b["ledger"][1]["ability_after"] = 1.0, "帳本"],
		["紀錄未知能力", func(b: Dictionary) -> void: b["ledger"][1]["stat"] = "dance", "帳本"],
		["主動休息寫成被迫休息", func(b: Dictionary) -> void: b["ledger"][2]["reason"] = "no_cash", "休息"],
		["休息卻有訓練", func(b: Dictionary) -> void:
			b["ledger"][2]["stat"] = "sing"
			b["ledger"][2]["ability_before"] = 332.0
			b["ledger"][2]["ability_after"] = 332.0, "訓練"],
		["對手不是另一位新人", func(b: Dictionary) -> void: b["rival_id"] = "mu", "rival_id"],
		["簽約後沒有對手", func(b: Dictionary) -> void: b["rival_id"] = "", "rival_id"],
		["對手型別", func(b: Dictionary) -> void: b["rival_id"] = 1.0, "rival_id"],
		["探索紀錄型別", func(b: Dictionary) -> void: b["scouting"] = [], "scouting"],
		["少了一位新人", func(b: Dictionary) -> void: b["scouting"].erase("yuan"), "缺少欄位 yuan"],
		["多了一位新人", func(b: Dictionary) -> void: b["scouting"]["nobody"] = {}, "未知欄位 nobody"],
		["新人紀錄型別", func(b: Dictionary) -> void: b["scouting"]["yuan"] = 1.0, "yuan"],
		["新人紀錄缺欄位", func(b: Dictionary) -> void: b["scouting"]["yuan"].erase("revealed"), "缺少欄位 revealed"],
		["未知標記", func(b: Dictionary) -> void: b["scouting"]["yuan"]["marks"] = ["married"], "married"],
		["標記重複", func(b: Dictionary) -> void: b["scouting"]["yuan"]["marks"] = ["met", "met"], "重複"],
		["標記型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["marks"] = [1.0], "marks"],
		["沒見過就交談", func(b: Dictionary) -> void: b["scouting"]["yuan"]["marks"] = ["talked"], "先前的步驟"],
		["已簽約卻沒試演", func(b: Dictionary) -> void: b["scouting"]["mu"]["marks"] = ["met", "talked"], "試演"],
		["拜訪日期在未來", func(b: Dictionary) -> void: b["scouting"]["yuan"]["visits"] = [2.0], "yuan 的 visits 有不正確的日期"],
		["拜訪日期重複", func(b: Dictionary) -> void: b["scouting"]["yuan"]["visits"] = [1.0, 1.0], "yuan 的 visits 有不正確的日期"],
		["拜訪日期型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["visits"] = 1.0, "visits 必須是清單"],
		["準備期日期為 0", func(b: Dictionary) -> void: b["prep_day"] = 0.0, "prep_day"],
		["缺少準備期日期", func(b: Dictionary) -> void: b.erase("prep_day"), "缺少欄位 prep_day"],
		["在未來讀過台詞", func(b: Dictionary) -> void: b["story"]["read"] = {"a": 2.0}, "a 必須是 1 到 1"],
		["情報重複", func(b: Dictionary) -> void: b["scouting"]["yuan"]["facts"] = ["a", "a"], "facts 重複"],
		["關係型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"] = [], "relationship"],
		["關係缺少起點", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"].erase("start"), "缺少欄位 start"],
		["缺少一項數值", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["start"].erase("trust"), "缺少欄位 trust"],
		["起點超出範圍", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["start"]["trust"] = 101.0, "trust"],
		["事件型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [1.0], "事件必須是物件"],
		["事件缺欄位", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [{"source": "a"}], "缺少欄位 approach"],
		["事件重複", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [_event({}), _event({})], "事件重複"],
		["事件有未知數值", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [_event({"love": 1.0})], "未知數值"],
		["事件的失望標示型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [{"source": "a", "approach": "listen", "change": {}, "setback": 1.0}], "內容不正確"],
		["事件超過上限", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [_event({"trust": 71.0})], "超出範圍"],
		["事件低於下限", func(b: Dictionary) -> void: b["scouting"]["yuan"]["relationship"]["events"] = [_event({"trust": -31.0})], "超出範圍"],
		["未知的揭露能力", func(b: Dictionary) -> void: b["scouting"]["yuan"]["revealed"] = ["luck"], "luck"],
		["缺少潛力", func(b: Dictionary) -> void: b["scouting"]["yuan"].erase("potential"), "potential"],
		["潛力型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"] = 1.0, "potential"],
		["潛力多出欄位", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["luck"] = 1.0, "luck"],
		["缺少一項上限", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["caps"].erase("dance"), "dance"],
		["缺少一項初始值", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["start"].erase("create"), "create"],
		["上限超過系統最大值", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["caps"]["act"] = 1001.0, "act"],
		["初始值高於上限", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["start"]["dance"] = 751.0, "dance"],
		["初始值為負", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["start"]["dance"] = -1.0, "dance"],
		["未知資質", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["aptitude"] = "god", "god"],
		["未來的產生版本", func(b: Dictionary) -> void: b["scouting"]["yuan"]["potential"]["generation"] = 2.0, "generation"],
		["缺少天賦", func(b: Dictionary) -> void: b["scouting"]["yuan"].erase("traits"), "traits"],
		["天賦型別", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"] = [], "traits"],
		["天賦多出欄位", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["luck"] = 1.0, "luck"],
		["不存在的天賦", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["positives"][0] = "flying", "flying"],
		["正面天賦放在核心", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["cores"][0] = "ideas", "ideas"],
		["天賦重複", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["positives"] = ["ideas", "ideas"], "重複"],
		["天賦太少", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["positives"] = ["ideas"], "數量"],
		["負面特質種類錯誤", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["negative"] = "ideas", "ideas"],
		["知道沒有的天賦", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["known"] = ["nervous"], "nervous"],
		["已知天賦還有進度", func(b: Dictionary) -> void: b["scouting"]["mu"]["traits"]["progress"] = {"quick_wit": 1.0}, "quick_wit"],
		["進度為零", func(b: Dictionary) -> void: b["scouting"]["mu"]["traits"]["progress"] = {"ideas": 0.0}, "ideas"],
		["未來的天賦版本", func(b: Dictionary) -> void: b["scouting"]["yuan"]["traits"]["generation"] = 2.0, "generation"],
		["缺少零頭", func(b: Dictionary) -> void: b["roster"][0].erase("rests"), "rests"],
		["零頭超過 1 點", func(b: Dictionary) -> void: b["roster"][0]["rests"]["sing"] = 1000000.0, "sing"],
		["到達上限仍有零頭", func(b: Dictionary) -> void:
			b["scouting"]["mu"]["potential"]["caps"]["sing"] = _lesson(b)["ability_after"]
			_lesson(b)["rest"] = 40.0
			b["roster"][0]["rests"]["sing"] = 40.0, "成長與紀錄的倍率不符"],
		["到達上限後仍有舊零頭", func(b: Dictionary) -> void:
			for entry: Dictionary in b["ledger"]:
				if entry["stat"]:
					entry.merge({"formula": "legacy", "gain": 0.0, "stage": 0.0, "condition": 0.0}, true)
			b["scouting"]["mu"]["potential"]["caps"]["sing"] = _lesson(b)["ability_after"]
			_lesson(b)["rest"] = 400000.0
			b["roster"][0]["rests"]["sing"] = 400000.0, "到達上限後"],
		["改大能力階段", func(b: Dictionary) -> void: _lesson(b)["stage"] = 200.0, "倍率不符"],
		["改大基礎成長", func(b: Dictionary) -> void: _lesson(b)["gain"] = 26.0, "倍率不符"],
		["改大天賦倍率", func(b: Dictionary) -> void: _lesson(b)["effect"] = 180.0, "倍率不符"],
		["改小疲勞倍率", func(b: Dictionary) -> void: _lesson(b)["condition"] = 50.0, "倍率不符"],
		["倍率為零", func(b: Dictionary) -> void:
			_lesson(b).merge({"stage": 0.0, "ability_after": _lesson(b)["ability_before"]}, true)
			b["roster"][0]["sing"] = _lesson(b)["ability_before"], "成長倍率"],
		["倍率過大", func(b: Dictionary) -> void: _lesson(b)["effect"] = 1001.0, "effect"],
		["未知公式", func(b: Dictionary) -> void: _lesson(b)["formula"] = "magic", "formula"],
		["課程沒有公式", func(b: Dictionary) -> void: _lesson(b)["formula"] = "", "公式版本"],
		["不是課程卻有公式", func(b: Dictionary) -> void: b["ledger"][0]["formula"] = "staged", "沒有訓練"],
		["不是課程卻有跨過的階段", func(b: Dictionary) -> void: b["ledger"][0]["crossed"] = [[400.0, 75.0]], "沒有訓練"],
		["缺少跨過的階段", func(b: Dictionary) -> void: _lesson(b).erase("crossed"), "crossed"],
		["舊公式帶有跨過的階段", func(b: Dictionary) -> void: b["ledger"][1].merge({"formula": "legacy", "gain": 0.0, "stage": 0.0, "condition": 0.0, "crossed": [[400.0, 75.0]]}, true), "舊公式的紀錄不正確"],
		["不是課程卻有階段", func(b: Dictionary) -> void: b["ledger"][0]["stage"] = 100.0, "沒有訓練"],
		["舊公式帶有新欄位", func(b: Dictionary) -> void: b["ledger"][1]["formula"] = "legacy", "舊公式的紀錄不正確"],
		["舊公式只多出基礎成長", func(b: Dictionary) -> void: b["ledger"][1].merge({"formula": "legacy", "gain": 12.0, "stage": 0.0, "condition": 0.0}, true), "舊公式的紀錄不正確"],
		["舊公式只多出能力階段", func(b: Dictionary) -> void: b["ledger"][1].merge({"formula": "legacy", "gain": 0.0, "stage": 100.0, "condition": 0.0}, true), "舊公式的紀錄不正確"],
		["舊公式只多出疲勞倍率", func(b: Dictionary) -> void: b["ledger"][1].merge({"formula": "legacy", "gain": 0.0, "stage": 0.0, "condition": 100.0}, true), "舊公式的紀錄不正確"],
		["舊公式的零頭太細", func(b: Dictionary) -> void:
			b["ledger"][1].merge({"formula": "legacy", "gain": 0.0, "stage": 0.0, "condition": 0.0, "rest": 1234.0}, true), "舊公式的紀錄不正確"],
		["舊公式出現在新公式之後", func(b: Dictionary) -> void: _lesson(b).merge({"formula": "legacy", "gain": 0.0, "stage": 0.0, "condition": 0.0}, true), "較舊公式的紀錄出現在新公式之後"],
		["能力憑空增加但數字自洽", func(b: Dictionary) -> void:
			_lesson(b)["ability_before"] += 5.0
			_lesson(b)["ability_after"] += 5.0
			b["roster"][0]["sing"] += 5.0, "能力與前一筆不連續"],
		["課程訓練了別的能力", func(b: Dictionary) -> void:
			b["roster"][0]["sing"] = _lesson(b)["ability_before"]
			b["roster"][0]["act"] = 192.0
			_lesson(b).merge({"stat": "act", "ability_before": 180.0, "ability_after": 192.0}, true), "訓練的能力與動作不同"],
		["還能成長卻標示到達上限", func(b: Dictionary) -> void:
			b["ledger"][2].merge({"reason": "capped", "planned_id": "vocal"}, true)
			b["plan"] = {}, "停課的原因與能力上限不符"],
		["沒上過課就用完每週堂數", func(b: Dictionary) -> void: b["ledger"][2].merge({"reason": "weekly_limit", "planned_id": "drama"}, true), "上限不一致"],
		["每週堂數用完之後又上課", func(b: Dictionary) -> void: b["ledger"][2].merge({"reason": "weekly_limit", "planned_id": "vocal"}, true), "之後又上了課"],
		["打工卻標示每週堂數用完", func(b: Dictionary) -> void: b["ledger"][2].merge({"reason": "weekly_limit", "planned_id": "shift"}, true), "只有課程會"],
		["已經到達上限卻標示每週堂數用完", func(b: Dictionary) -> void:
			b["scouting"]["mu"]["potential"]["caps"]["act"] = 180.0
			b["ledger"][2].merge({"reason": "weekly_limit", "planned_id": "drama"}, true), "停課的原因與能力上限不符"],
		["打工卻標示門檻不足", func(b: Dictionary) -> void: b["ledger"][2].merge({"reason": "locked", "planned_id": "shift"}, true), "只有課程會"],
		["排練卻標示到達上限", func(b: Dictionary) -> void: b["ledger"][2].merge({"reason": "capped", "planned_id": "rehearse"}, true), "只有課程會"],
		["已經到達上限卻標示門檻不足", func(b: Dictionary) -> void:
			b["scouting"]["mu"]["potential"]["caps"]["act"] = 180.0
			b["ledger"][2].merge({"reason": "locked", "planned_id": "scene_acting"}, true), "停課的原因與能力上限不符"],
		["零頭與帳本不同", func(b: Dictionary) -> void: b["roster"][0]["rests"]["sing"] = 40.0, "零頭"],
		["劇情紀錄型別", func(b: Dictionary) -> void: b["story"] = [], "story"],
		["已讀型別", func(b: Dictionary) -> void: b["story"]["read"] = [], "read"],
		["選擇型別", func(b: Dictionary) -> void: b["story"]["choices"] = [], "choices"],
		["選擇內容型別", func(b: Dictionary) -> void: b["story"]["choices"] = {"a": 1.0}, "choices"],
		["紀錄疲勞跳號", func(b: Dictionary) -> void: b["ledger"][5]["fatigue_before"] = 77.0, "帳本"],
	]
	for sample: Array in cases:
		var body: Dictionary = body_of(planning)
		(sample[1] as Callable).call(body)
		var result: LoadResult = _decode(body)
		check_eq(result.status, LoadResult.Status.DAMAGED, sample[0])
		check(result.session == null, "%s：不提供遊戲" % sample[0])
		check("；".join(result.errors).contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], "；".join(result.errors)])


func test_rejects_malformed_artist_before_signing() -> void:
	for artist: Dictionary in [{"id": []}, {"id": [1.0, 2.0], "junk": 1.0}, {"id": null}, {}]:
		var body: Dictionary = body_of(Baseline.new_game(catalog(), 42))
		body["roster"] = [artist]
		var result: LoadResult = _decode(body)
		check_eq(result.status, LoadResult.Status.DAMAGED, "探索階段的名單 %s" % artist)
		check("；".join(result.errors).contains("未知藝人"), "說明原因")


func test_rejects_a_game_that_continued_after_bankruptcy() -> void:
	# 放寬救援期，做出「連續負債兩週後才還清」的帳本。
	var generous: Catalog = catalog(5000)
	generous.debt_grace_weeks = 5
	var session: GameSession = new_session(generous)
	rest_one_week(session)
	rest_one_week(session)
	check_eq(session.state.debt_weeks, 2, "連續負債兩週")
	generous.actions["shift"].gross = 200000
	session.set_slot(0, "shift")
	session.commit_week(session.state.plan)
	check_eq(session.state.debt_weeks, 0, "第 3 週已還清")
	check_eq(_decode(body_of(session), generous).status, LOADED, "這一局的救援期是五週，合法")
	check_eq(_decode(body_of(session), catalog(5000)).status, LOADED, "資料的救援期不同也不影響這一局")
	# 同樣的帳本，若這一局的救援期只有一週，第 2 週就已經破產。
	var body: Dictionary = body_of(session)
	body["frame"]["debt_grace_weeks"] = 1
	var result: LoadResult = _decode(body, generous)
	check_eq(result.status, LoadResult.Status.DAMAGED, "救援期一週時第 2 週就已結束")
	check("；".join(result.errors).contains("破產"), "說明原因")


func test_rejects_a_report_whose_plan_was_not_executed() -> void:
	var session: GameSession = new_session()
	session.set_slot(0, "shift")
	session.commit_week(session.state.plan)
	var body: Dictionary = body_of(session)
	body["plan"] = {"0": "vocal"}
	check("；".join(_decode(body).errors).contains("plan"), "週報階段的行程需與帳本相同")


func test_other_catalog_version_is_incompatible_not_damaged() -> void:
	var body: Dictionary = body_of(new_session())
	body["catalog"] = 2.0
	body["roster"][0]["id"] = "someone_from_the_future"
	var result: LoadResult = _decode(body)
	check_eq(result.status, LoadResult.Status.INCOMPATIBLE_CATALOG, "內容版本不同")
	check(result.session == null, "不提供遊戲")


## 談判中的每一步都原樣保存，讀回來後次數、條件與狀態完全相同。
func test_talks_are_restored_at_every_step() -> void:
	var session: GameSession = Baseline.new_game(catalog(), 42)
	Scout.agree(session, "mu", 40)
	var talks: ContractTalks = session.state.candidates["mu"].talks
	var steps: Array[Callable] = [
		func() -> void: session.hear_terms("mu"), func() -> void: session.propose("mu", 45, talks.moves.size()),
		func() -> void: session.propose("mu", 35, talks.moves.size()), func() -> void: session.end_talks("mu"),
		func() -> void: session.end_day(), func() -> void: session.open_talks("mu"),
	]
	for step: Callable in steps:
		step.call()
		var restored: GameSession = _decode(body_of(session)).session
		var copy: ContractTalks = restored.state.candidates["mu"].talks
		check(copy.continues(talks) and talks.continues(copy), "每一步都相同")
		check_eq([copy.offer(), copy.opening(), copy.basis, copy.is_open(), restored.counters_left("mu")], [talks.offer(), talks.opening(), talks.basis, talks.is_open(), session.counters_left("mu")], "目前的條件與次數")
	for kind: ContractTalks.Kind in ContractTalks.Kind.values():
		check(ContractTalks.KIND_IDS.has(kind), "每一種步驟都有存檔代號")


func test_illegal_talks_and_contracts_are_refused() -> void:
	var talks: Callable = func(body: Dictionary) -> Dictionary: return body["scouting"]["mu"]["talks"]
	var broken: Dictionary[String, Callable] = {
		"沒有開價就接受": func(body: Dictionary) -> void: talks.call(body)["moves"][0].merge({"kind": "accepted", "asked": 40}, true),
		"未知步驟": func(body: Dictionary) -> void: talks.call(body)["moves"][0]["kind"] = "bribed",
		"分成不是 5 的倍數": func(body: Dictionary) -> void: talks.call(body)["moves"][0]["offer"] = 41; body["roster"][0]["contract"]["company_share"] = 41,
		"公司拿走全部": func(body: Dictionary) -> void: talks.call(body)["moves"][0]["offer"] = 100,
		"沒有提案卻有要求": func(body: Dictionary) -> void: talks.call(body)["moves"][0]["asked"] = 45,
		"日期在未來": func(body: Dictionary) -> void: talks.call(body)["moves"][0]["day"] = 9,
		"沒有中斷就重談": func(body: Dictionary) -> void: talks.call(body)["moves"].append({"day": 1, "kind": "reopened", "asked": 0, "offer": 40}),
		"結束後還在提案": func(body: Dictionary) -> void: talks.call(body)["moves"].append_array([{"day": 1, "kind": "ended", "asked": 0, "offer": 40}, {"day": 1, "kind": "accepted", "asked": 45, "offer": 45}]),
		"多出欄位": func(body: Dictionary) -> void: talks.call(body)["note"] = "x",
		"沒有談過卻不是 40%": func(body: Dictionary) -> void: talks.call(body).merge({"terms": "", "basis": 0, "moves": []}, true); body["roster"][0]["contract"]["company_share"] = 45,
		"簽約前談判已結束": func(body: Dictionary) -> void: talks.call(body)["moves"].append({"day": 1, "kind": "ended", "asked": 0, "offer": 40}),
		"同意的不是要求的": func(body: Dictionary) -> void: talks.call(body)["moves"].append({"day": 1, "kind": "accepted", "asked": 45, "offer": 40}),
		"同意的比要求少": func(body: Dictionary) -> void: _agree(body, "accepted", 50, 45),
		"讓利的比要求多": func(body: Dictionary) -> void: _agree(body, "conceded", 30, 35),
		"收回條件卻變高": func(body: Dictionary) -> void: _agree(body, "lowered", 0, 60),
		"讓利卻變高": func(body: Dictionary) -> void: _agree(body, "conceded", 60, 60),
		"同意提高卻變低": func(body: Dictionary) -> void: _agree(body, "accepted", 25, 25),
		"折衷超過要求": func(body: Dictionary) -> void: _agree(body, "countered", 45, 60),
		"問理由超過要求": func(body: Dictionary) -> void: _agree(body, "asked_why", 45, 60),
		"聽條件時條件改變": func(body: Dictionary) -> void: talks.call(body)["moves"].append({"day": 1, "kind": "heard", "asked": 0, "offer": 45}); body["roster"][0]["contract"]["company_share"] = 45,
		"沒有基準": func(body: Dictionary) -> void: talks.call(body)["basis"] = 0,
		"沒有談過也沒有試演": func(body: Dictionary) -> void: talks.call(body).merge({"terms": "", "basis": 0, "moves": []}, true); body["scouting"]["mu"]["marks"].erase("auditioned"),
		"合約與談判不同": func(body: Dictionary) -> void: body["roster"][0]["contract"]["company_share"] = 45,
		"合約分成不合法": func(body: Dictionary) -> void: body["roster"][0]["contract"]["company_share"] = 0,
		"簽約日期不同": func(body: Dictionary) -> void: body["roster"][0]["contract"]["signed_day"] = 2,
		"未知的合約條款": func(body: Dictionary) -> void: body["roster"][0]["contract"]["terms"] = "star",
		"未知的談判條款": func(body: Dictionary) -> void: talks.call(body)["terms"] = "star",
		"合約與談判的條款不同": func(body: Dictionary) -> void: body["roster"][0]["contract"].merge({"terms": "rookie", "company_share": 50}, true); talks.call(body)["moves"][0]["offer"] = 50,
		"新合約低於 50%": func(body: Dictionary) -> void: body["roster"][0]["contract"]["terms"] = "rookie"; talks.call(body).merge({"terms": "rookie", "basis": 85}, true),
		"舊合約高於 60%": func(body: Dictionary) -> void: _agree(body, "accepted", 65, 65),
		"還沒談過卻有條款": func(body: Dictionary) -> void: body["scouting"]["yuan"]["talks"]["terms"] = "rookie",
		"沒有合約": func(body: Dictionary) -> void: body["roster"][0].erase("contract"),
	}
	for label: String in broken:
		var body: Dictionary = body_of(new_session())
		check(_decode(body).session != null, "原本可以讀取")
		broken[label].call(body)
		check(_decode(body).session == null, "%s 應被拒絕" % label)
	# 由第 3 版升級的合約沒有談判紀錄，這樣是正常的。
	var migrated: Dictionary = body_of(new_session())
	talks.call(migrated).merge({"terms": "", "basis": 0, "moves": []}, true)
	check(_decode(migrated).session != null, "沒有談判紀錄的 40% 合約可以讀取")
	var early: Dictionary = body_of(Baseline.new_game(catalog(), 42))
	early["scouting"]["mu"]["talks"] = {"terms": "trial", "basis": 40, "moves": [{"day": 1, "kind": "opened", "asked": 0, "offer": 40}]}
	check(_decode(early).session == null, "還沒試演不可能談過")


## 加上一步談判，合約改成相同的分成，因此只有這一步本身不合理。
func _agree(body: Dictionary, kind: String, asked: int, offer: int) -> void:
	body["scouting"]["mu"]["talks"]["moves"].append({"day": 1, "kind": kind, "asked": asked, "offer": offer})
	body["roster"][0]["contract"]["company_share"] = offer


## 最後一堂歌藝課的紀錄。
func _lesson(body: Dictionary) -> Dictionary:
	return body["ledger"].filter(func(entry: Dictionary) -> bool: return entry["stat"] == "sing").back()


## 跨過能力階段的紀錄：任何一段被改動都會發現，損壞的內容也只會被拒絕。
func test_crossed_stages_are_verified() -> void:
	var session: GameSession = new_session()
	session.state.candidates["mu"].potential.start["sing"] = 395
	session.state.artist.abilities["sing"] = 395
	session.set_slot(0, "vocal")
	session.commit_week(session.state.plan)
	var body: Dictionary = body_of(session)
	check_eq([body["ledger"][0]["crossed"], body["ledger"][0]["ability_after"], body["ledger"][0]["rest"]], [[[400.0, 75.0]], 405.0, 250000.0], "5 點之後的 7 點以 75% 計算")
	check_same(SaveCodec.decode(body, catalog()).session, session, "讀回")
	for sample: Array in [
		["起點改早", [[399.0, 75.0]], "倍率不符"], ["效率改高", [[400.0, 100.0]], "倍率不符"], ["刪除階段", [], "倍率不符"], ["多出沒有到達的階段", [[400.0, 75.0], [550.0, 50.0]], "倍率不符"],
		["起點不高於上課前", [[395.0, 75.0]], "crossed"], ["順序錯誤", [[402.0, 50.0], [400.0, 75.0]], "crossed"], ["起點重複", [[400.0, 75.0], [400.0, 75.0]], "crossed"],
		["效率為零", [[400.0, 0.0]], "crossed"], ["效率為負", [[400.0, -75.0]], "crossed"], ["效率太大", [[400.0, 1001.0]], "crossed"], ["起點超過 1000", [[1001.0, 75.0]], "crossed"],
		["不是整數", [[400.5, 75.0]], "crossed"], ["無限大", [[INF, 75.0]], "crossed"], ["不是清單", {}, "crossed"], ["階段不是清單", [400.0], "crossed"], ["階段少一個數字", [[400.0]], "crossed"], ["文字", [["400", "75"]], "crossed"],
		["公倍數太大", [[396.0, 997.0], [397.0, 991.0], [398.0, 983.0], [399.0, 977.0]], "不合理"], ["階段太多", range(396, 420).map(func(from: int) -> Array: return [float(from), 100.0]), "crossed"],
	]:
		var broken: Dictionary = body.duplicate(true)
		broken["ledger"][0]["crossed"] = sample[1]
		var result: LoadResult = SaveCodec.decode(broken, catalog())
		check(result.session == null and "；".join(result.errors).contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], "；".join(result.errors)])
	# 第 8 版的公式沒有跨階段，因此不可帶有跨過的階段。
	var older: Dictionary = body.duplicate(true)
	older["ledger"][0]["formula"] = "staged"
	check(SaveCodec.decode(older, catalog()).session == null, "舊公式不可跨階段")
	# 日後調整課程資料，不影響既有的紀錄。
	var changed: Catalog = catalog()
	for stage: Courses.Stage in changed.courses.stages:
		stage.percent = 7
	for action: Catalog.Action in changed.actions.values():
		if action.course:
			action.course.gain = 1
	check_same(SaveCodec.decode(body, changed).session, session, "修改課程與能力階段後仍然讀得到")


## 每週上限日後調整時，既有的紀錄仍然有效。同一週不同能力的上限必須一致。
func test_weekly_limit_records_do_not_depend_on_current_data() -> void:
	var session: GameSession = new_session()
	for slot: int in 9:
		session.set_slot(slot, ["vocal", "drama", "rest"][slot % 3])
	session.set_slot(9, "vocal")
	session.set_slot(12, "drama")
	session.commit_week(session.state.plan)
	var body: Dictionary = body_of(session)
	check_eq([body["ledger"][9]["reason"], body["ledger"][12]["reason"]], ["weekly_limit", "weekly_limit"], "兩項能力都用完")
	for limit: int in [1, 3, 21]:
		var changed: Catalog = catalog()
		changed.courses.weekly_limit = limit
		check_same(SaveCodec.decode(body, changed).session, session, "上限改為 %d" % limit)
	body["ledger"][7].merge({"reason": "weekly_limit", "action_id": "rest"}, true)
	check(SaveCodec.decode(body, catalog()).session == null, "兩項能力的上限不同")
	# 歌藝先在 3 堂停課，演技只上了 2 堂就停課。
	var uneven: GameSession = new_session()
	for slot: int in [0, 1, 3, 4, 6, 9]:
		uneven.set_slot(slot, "vocal" if slot % 3 == 0 else "drama")
	uneven.commit_week(uneven.state.plan)
	var short: Dictionary = body_of(uneven)
	check(SaveCodec.decode(short, catalog()).session != null, "修改前可以讀取")
	short["ledger"][12].merge({"reason": "weekly_limit", "planned_id": "drama"}, true)
	short["plan"]["12"] = "drama"
	check(SaveCodec.decode(short, catalog()).session == null, "後停課的能力堂數較少")
	var idle: GameSession = new_session()
	idle.commit_week(idle.state.plan)
	var empty: Dictionary = body_of(idle)
	empty["ledger"][20].merge({"reason": "weekly_limit", "planned_id": "vocal"}, true)
	empty["plan"]["20"] = "vocal"
	check(SaveCodec.decode(empty, catalog()).session == null, "整週沒有上課，不可能用完堂數")
	# 歌藝的紀錄說明這週上限是 3，演技就不可能上了 5 堂。
	var loose: Catalog = catalog()
	loose.courses.weekly_limit = 5
	var over: GameSession = new_session(loose)
	for slot: int in 8:
		over.set_slot(slot * 2, ["vocal", "drama", "vocal", "drama", "vocal", "drama", "drama", "drama"][slot])
	over.commit_week(over.state.plan)
	body = body_of(over)
	check_eq(body["ledger"].filter(func(entry: Dictionary) -> bool: return entry["stat"] == "act").size(), 5, "樣本的演技上了 5 堂")
	check(SaveCodec.decode(body, catalog()).session != null, "沒有停課紀錄的週次不檢查堂數")
	body["ledger"][20].merge({"reason": "weekly_limit", "planned_id": "vocal"}, true)
	body["plan"]["20"] = "vocal"
	check(SaveCodec.decode(body, catalog()).session == null, "沒有停課紀錄的能力也不可超過同一週的上限")
