extends SaveTestCase
## 舊版存檔升級。樣本由當時發布的程式寫出，不可重新產生來讓測試通過。

const FIXTURES: String = "res://tests/fixtures/saves/schema_1_%s.json"
## 樣本名稱對應的週次、現金、階段、已簽約的藝人與對手。
const EXPECTED: Dictionary[String, Array] = {
	"scouting": [1, 60000, GameState.Phase.SCOUTING, "", ""],
	"signed": [1, 60000, GameState.Phase.PLANNING, "mu", "yuan"],
	"planning": [3, 62000, GameState.Phase.PLANNING, "yuan", "mu"],
	"report": [2, 62000, GameState.Phase.REPORT, "mu", "yuan"],
	"finished": [4, 64000, GameState.Phase.FINISHED, "yuan", "mu"],
}
const MAIN: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}
## 由種子 42 的第 5 版存檔補上的結果：資質、初始值與上限，能力依 Abilities.IDS 的順序。
const FROZEN: Array[Array] = [
	["mu", "ordinary", [320, 180, 128, 225, 175, 313], [900, 500, 644, 770, 733, 901]],
	["yuan", "ordinary", [180, 320, 227, 325, 265, 190], [500, 900, 844, 953, 901, 658]],
]
## 由種子 42 的第 6 版存檔補上的天賦，依核心、正面、負面排列。
const FROZEN_TRAITS: Array[Array] = [
	["mu", ["born_voice","writing_spark","stage_confident","witty","stiff"]],
	["yuan", ["immersion","quick_wit","clear_diction","good_memory","uninspired"]],
]
const CORES: Dictionary[String, Array] = {"mu": ["born_voice", "writing_spark"], "yuan": ["immersion", "quick_wit"]}
const NEW_ABILITIES: Array[String] = ["dance", "charm", "speech", "create"]
## 第 5 版的正式樣本，由已核准並合併的版本寫出：剛開局、可以簽約、談判中、已簽約、週報、排程中與結束。
## 第 6 版的正式樣本，由已核准並合併的版本寫出。
const SCHEMA_6_SAMPLES: Array[String] = ["scouting", "ready", "talks", "report", "planning_mu", "planning_yuan", "finished", "upgraded"]
## 第 7 版的正式樣本，由已核准並合併的版本寫出：含零頭、練習中發現的天賦、到達上限，以及由第 6 版升級的存檔。
const SCHEMA_7_SAMPLES: Array[String] = ["scouting", "talks", "planning_mu", "planning_yuan", "capped", "report", "finished", "upgraded"]
const SCHEMA_5_SAMPLES: Array[String] = ["scouting", "ready", "talks", "signed", "report", "planning", "finished"]


## 重新寫出的內容，去掉第 9 版新增的欄位。第 10 版沒有新增欄位。
func _without_crossed(result: LoadResult) -> Dictionary:
	var written: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(result.session, result.saved_at, result.game_version)))
	for entry: Dictionary in written["ledger"]:
		check_eq(entry["crossed"], [], "過去的課程沒有跨過階段的紀錄")
		entry.erase("crossed")
	return written


## 重新寫出的內容，去掉第 8 版新增的公式欄位，並把零頭換回百分之一點。
func _without_courses(result: LoadResult) -> Dictionary:
	var written: Dictionary = _without_crossed(result)
	for artist: Dictionary in written["roster"]:
		for ability: String in artist["rests"]:
			check(int(artist["rests"][ability]) % 10000 == 0, "零頭等值轉換，沒有多出更細的部分")
			artist["rests"][ability] /= 10000
	for entry: Dictionary in written["ledger"]:
		check_eq([entry["formula"], entry["gain"], entry["stage"], entry["condition"]], ["legacy" if entry["stat"] else "", 0.0, 0.0, 0.0], "過去的課程標示為舊公式")
		entry["rest"] /= 10000
		for field: String in ["formula", "gain", "stage", "condition"]:
			entry.erase(field)
	return written


## 重新寫出的內容，去掉第 7 版新增的天賦與零頭。舊的訓練一律記為 100%，沒有零頭。
func _without_traits(result: LoadResult) -> Dictionary:
	var written: Dictionary = _without_courses(result)
	for id: String in written["scouting"]:
		var traits: Dictionary = written["scouting"][id]["traits"]
		var known: Array = []
		if "auditioned" in written["scouting"][id]["marks"]:
			known.append(CORES[id][0])
		if result.session.is_signed(id):
			known.append(CORES[id][1])
		check_eq([traits["generation"], traits["cores"], traits["known"], traits["progress"]], [0.0, CORES[id], known, {}], "%s 依進度知道核心天賦" % id)
		written["scouting"][id].erase("traits")
	for artist: Dictionary in written["roster"]:
		check(artist["rests"].values().all(func(rest: float) -> bool: return rest == 0.0) and artist["rests"].size() == 6, "零頭從 0 開始")
		artist.erase("rests")
	for entry: Dictionary in written["ledger"]:
		check_eq([entry["effect"], entry["rest"]], [100.0 if entry["stat"] else 0.0, 0.0], "舊的訓練沒有追溯天賦")
		entry.erase("effect")
		entry.erase("rest")
	return written


## 重新寫出的內容，再去掉第 6 版新增的潛力與四項能力。
func _written(result: LoadResult) -> Dictionary:
	var written: Dictionary = _without_traits(result)
	for id: String in written["scouting"]:
		var potential: Dictionary = written["scouting"][id]["potential"]
		check_eq([potential["generation"], potential["start"][MAIN[id]], potential["caps"][MAIN[id]]], [0.0, 320.0, 900.0], "%s 的主能力與上限和更新前相同" % id)
		written["scouting"][id].erase("potential")
	for artist: Dictionary in written["roster"]:
		for ability: String in NEW_ABILITIES:
			check_eq(artist[ability], float(StateAccess.potential(result.session.state, artist["id"]).start[ability]), "新的能力從初始值開始")
			artist.erase(ability)
	return written


## 重建樣本當時的遊戲，能力依當時的公式，只比較第 1 版已有的內容。
func _rebuild(sample: String) -> GameSession:
	match sample:
		"signed":
			return new_session()
		"planning":
			var planning: GameSession = session_at(3, catalog(), "yuan")
			fill_week(planning)
			return as_legacy(planning)
		"report":
			var report: GameSession = session_at(2)
			fill_week(report)
			report.commit_week(report.state.plan)
			return as_legacy(report)
		"finished":
			var finished: GameSession = session_at(4, catalog(), "yuan")
			fill_week(finished)
			finish(finished)
			return as_legacy(finished)
	return Baseline.new_game(catalog(), 42)


func _without_scouting(session: GameSession) -> Dictionary:
	var result: Dictionary = dump_session(session)
	for field: String in ["candidates", "story", "rival_id"]:
		result["state"].erase(field)
	if StateAccess.artist(session.state):
		for ability: String in NEW_ABILITIES:
			result["state"]["artist"]["abilities"].erase(ability)
	return result


func test_every_phase_of_schema_1_can_be_read() -> void:
	check_eq(EXPECTED.size(), 5, "未簽約、剛簽約、排程中、週報與結束")
	for sample: String in EXPECTED:
		var original: PackedByteArray = read_bytes(FIXTURES % sample)
		check(original.get_string_from_utf8().begins_with("{\"schema\":1,"), "%s 是第 1 版" % sample)
		write_bytes(store.path(ONE), original)
		var result: LoadResult = store.load_slot(ONE, catalog())
		check_eq(result.status, LOADED, "%s：%s" % [sample, "；".join(result.errors)])
		if result.session == null:
			continue
		var state: GameState = result.session.state
		var expected: Array = EXPECTED[sample]
		check_eq([state.week, StateAccess.cash(state), state.phase, StateAccess.artist(state).id if StateAccess.artist(state) else "", StateAccess.rival_id(state)], expected, sample)
		check_eq(_without_scouting(result.session), _without_scouting(_rebuild(sample)), "%s：現金、能力、行程與歷史帳本完全保留" % sample)
		check_eq(read_bytes(store.path(ONE)), original, "%s：讀檔不改動舊檔" % sample)


func test_signed_players_do_not_have_to_sign_again() -> void:
	for sample: String in ["signed", "planning", "report", "finished"]:
		write_bytes(store.path(ONE), read_bytes(FIXTURES % sample))
		var session: GameSession = store.load_slot(ONE, catalog()).session
		var signed: String = EXPECTED[sample][3]
		var rival: String = EXPECTED[sample][4]
		check(session.is_signed(signed) and session.is_rival(rival), "%s：兩人的歸屬" % sample)
		check(session.knows(signed, StateAccess.AUDITIONED), "%s：視為看過試演" % sample)
		check_eq(StateAccess.knowledge(session.state, signed).revealed.keys(), [MAIN[signed]], "%s：主能力" % sample)
		check(session.knows(rival, StateAccess.MET), "%s：見過另一位" % sample)
		check_eq(session.known_ability(rival, MAIN[rival]), GameSession.UNKNOWN, "%s：沒有替玩家揭露另一位的能力" % sample)
		check_eq(Scout.deal(session, rival), GameSession.Outcome.WRONG_PHASE, "%s：不可重新簽約" % sample)


func test_unsigned_player_explores_from_the_beginning() -> void:
	write_bytes(store.path(ONE), read_bytes(FIXTURES % "scouting"))
	var session: GameSession = store.load_slot(ONE, catalog()).session
	for id: String in StateAccess.people(session.state):
		check(StateAccess.knowledge(session.state, id).marks.is_empty(), "%s 尚未遇見" % id)
	var story: Story = Stories.classic()
	Scout.audition(story, session, "yuan")
	check_eq(Scout.deal(session, "yuan"), GameSession.Outcome.OK, "可以走完探索與簽約")


## 升級後繼續玩並存檔：新檔為目前版本，舊檔原封不動成為備份。
func test_saving_after_upgrade_keeps_the_old_file_as_backup() -> void:
	var original: PackedByteArray = read_bytes(FIXTURES % "planning")
	write_bytes(store.path(ONE), original)
	var session: GameSession = store.load_slot(ONE, catalog()).session
	session.commit_week(session.state.plan)
	check_eq(store.save(ONE, session).status, SaveResult.Status.SAVED, "存檔")
	check(read_bytes(store.path(ONE)).get_string_from_utf8().begins_with("{\"schema\":%d," % SaveMigrations.CURRENT_SCHEMA), "以目前版本寫入")
	check_eq(read_bytes(store.path(ONE, SaveStore.BACKUP)), original, "舊檔成為備份")
	check_same(store.load_slot(ONE, catalog()).session, session, "再次讀取")


func test_damaged_schema_1_content_is_refused_without_changes() -> void:
	var broken: Dictionary[String, Callable] = {
		"未知藝人": func(body: Dictionary) -> void: body["roster"][0]["id"] = "nobody",
		"藝人不是物件": func(body: Dictionary) -> void: body["roster"] = [1.0],
		"現金與帳本不符": func(body: Dictionary) -> void: body["cash"] = 1.0,
		"已有第 2 版的欄位": func(body: Dictionary) -> void: body["extra"] = 1.0,
	}
	for label: String in broken:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes(FIXTURES % "planning"), 1).body
		broken[label].call(body)
		var bytes: PackedByteArray = SaveEnvelope.pack(1, body)
		write_bytes(store.path(ONE), bytes)
		var result: LoadResult = store.load_slot(ONE, catalog())
		check(result.session == null, "%s：不提供遊戲" % label)
		check_eq(store.save(ONE, new_session()).status, SaveResult.Status.PROTECTED, "%s：不覆寫" % label)
		check_eq(read_bytes(store.path(ONE)), bytes, "%s：原檔不變" % label)


## 正式的第 2 版存檔樣本。此測試失敗代表玩家的舊存檔會讀不到。
## 直接與檔案內容比對，因此日後改寫劇情不會影響結果。
func test_reads_the_recorded_schema_2_file() -> void:
	var bytes: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_2.json")
	write_bytes(store.path(ONE), bytes)
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "；".join(result.errors))
	var body: Dictionary = SaveEnvelope.unpack(bytes, 2).body
	var state: GameState = result.session.state
	check_eq([StateAccess.artist(state).id, StateAccess.rival_id(state), state.phase, state.week, StateAccess.cash(state)], ["mu", "yuan", GameState.Phase.REPORT, 1, 61000], "遊戲狀態")
	check_eq(StateAccess.knowledge(state, "mu").revealed.keys(), ["sing"], "揭露的能力")
	check(state.story.read.has_all(body["story"]["read"]), "已讀紀錄")
	check(state.story.read.size() > 20 and state.story.choices.size() >= 3, "樣本包含劇情進度")
	var written: Dictionary = _written(result)
	for id: String in written["scouting"]:
		for field: String in ["visits", "facts", "relationship", "talks"]:
			written["scouting"][id].erase(field)
	check_eq(written["prep_day"], 1.0, "視為準備期第 1 天")
	written.erase("prep_day")
	check_eq(written["roster"][0]["contract"], {"terms": "trial", "company_share": 40.0, "signed_day": 1.0, "promises": []}, "維持公司 40%")
	written["roster"][0].erase("contract")
	check_eq(written["roster"][0]["loyalty"], 50.0, "忠誠度從基準開始")
	written["roster"][0].erase("loyalty")
	written["story"].erase("skipped")
	# 第 3 版改以節點對應日期，並補上兩人已完成的章節。
	written["story"]["read"] = written["story"]["read"].keys().filter(func(node: String) -> bool: return node in body["story"]["read"])
	(body["story"]["read"] as Array).sort()
	(written["story"]["read"] as Array).sort()
	check_eq(written, body, "除了第 3 版新增的欄位，重新寫出的內容完全相同")


## 第 2 版未簽約的玩家保留全部探索成果，並依進度補上熟悉度。
func test_schema_2_exploration_is_kept() -> void:
	var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_2.json"), 2).body
	body.merge({"phase": "scouting", "roster": [], "ledger": [], "plan": {}, "rival_id": "", "cash": 60000.0}, true)
	body["scouting"]["yuan"] = {"marks": ["met"], "revealed": []}
	write_bytes(store.path(ONE), SaveEnvelope.pack(2, body))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "；".join(result.errors))
	var session: GameSession = result.session
	check(session.can_sign("mu"), "完成過試演，不必重做")
	check_eq(session.known_ability("mu", "sing"), 320, "已揭露的能力")
	check(session.state.story.read.has_all(body["story"]["read"]), "已讀紀錄")
	var known: RelationshipState = StateAccess.relationship(session.state, "mu")
	check_eq(People.AXES.map(known.value), [25, 30, 35, 30, 30, 60], "江沐禾由起點開始，熟悉度依進度補上")
	check_eq(People.AXES.map(StateAccess.relationship(session.state, "yuan").value), [30, 30, 30, 5, 35, 45], "許知遠只見過一面")
	check_eq([StateAccess.knowledge(session.state, "mu").visits, StateAccess.knowledge(session.state, "mu").facts.keys()], [[1] as Array[int], ["had_offer"]], "拜訪日期與已說過的情報")
	check_eq([session.state.prep_day, session.days_since_read("mu_dream_ask")], [1, 0], "視為全部發生在第 1 天")
	check(session.share_ceiling("mu") != People.REFUSED, "舊進度不會變成無法簽約")


func test_damaged_schema_2_content_is_refused() -> void:
	for broken: Callable in [
		func(body: Dictionary) -> void: body["scouting"] = [],
		func(body: Dictionary) -> void: body["scouting"].erase("mu"),
		func(body: Dictionary) -> void: body["story"] = [],
		func(body: Dictionary) -> void: body["scouting"]["mu"]["marks"] = 1.0,
		func(body: Dictionary) -> void: body["scouting"]["mu"]["marks"] = [[]],
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_2.json"), 2).body
		broken.call(body)
		write_bytes(store.path(ONE), SaveEnvelope.pack(2, body))
		check(store.load_slot(ONE, catalog()).session == null, "不提供遊戲")


## 第 2 版的進度接到新劇情的下一段，不必重新認識，也不必重做試演。
func test_schema_2_players_continue_with_the_next_chapter() -> void:
	var story: Story = ContentLoader.load_all().story
	for sample: Array in [[["met"], "mu_again"], [["met", "talked"], "mu_shut"], [["met", "talked", "auditioned"], "mu_shut"]]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_2.json"), 2).body
		body.merge({"phase": "scouting", "roster": [], "ledger": [], "plan": {}, "rival_id": "", "cash": 60000.0}, true)
		body["scouting"] = {"mu": {"marks": sample[0], "revealed": []}, "yuan": {"marks": [], "revealed": []}}
		write_bytes(store.path(ONE), SaveEnvelope.pack(2, body))
		var session: GameSession = store.load_slot(ONE, catalog()).session
		check(not story.has_news(session, "mu"), "%s：今天已經聊過" % [sample[0]])
		session.end_day()
		check_eq(story.scene_for(session, "mu", Story.TALK).id, sample[1], "%s：隔天接著進行" % [sample[0]])
		check_eq(story.scene_for(session, "yuan", Story.MEET).id, "yuan_first", "沒見過的人從相遇開始")


## 正式的第 3 版存檔樣本，內容為準備期第 3 天：江沐禾道過歉並完成試演，許知遠見過一次。
func test_reads_the_recorded_schema_3_file() -> void:
	var bytes: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_3.json")
	write_bytes(store.path(ONE), bytes)
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "；".join(result.errors))
	if result.session == null:
		return
	var body: Dictionary = SaveEnvelope.unpack(bytes, 3).body
	var mu: CandidateState = StateAccess.knowledge(result.session.state, "mu")
	check_eq([result.session.state.prep_day, mu.visits], [3, [1, 2] as Array[int]], "日期")
	check_eq(mu.relationship.events.slice(0, 3).map(func(event: RelationshipState.Event) -> String: return event.approach),
		["push_sign", "joke", "apologize"], "事件順序")
	check("scam_fee" in mu.facts, "情報")
	check_eq(result.session.days_since_read("mu_first_end"), 2, "讀到的日期")
	check(result.session.can_sign("mu"), "可以接著簽約")
	check_eq(_without_contracts(result), body, "除了第 4 版新增的欄位，重新寫出的內容完全相同")


## 重新寫出的內容，去掉第 4 版新增的合約與談判。
func _without_contracts(result: LoadResult) -> Dictionary:
	var written: Dictionary = _written(result)
	for artist: Dictionary in written["roster"]:
		artist.erase("contract")
		check_eq(artist["loyalty"], 50.0, "忠誠度從基準開始")
		artist.erase("loyalty")
	for id: String in written["scouting"]:
		check_eq(written["scouting"][id]["talks"], {"terms": "", "moves": [], "basis": 0.0}, "%s 還沒談過" % id)
		written["scouting"][id].erase("talks")
	return written


## 第 3 版正式版本寫出的已簽約存檔：兩位新人各一份，其中一份已結算兩週。
func test_schema_3_contracts_stay_at_forty_percent() -> void:
	for sample: Array in [["schema_3_signed", "yuan", 0], ["schema_3_report", "mu", 2]]:
		var bytes: PackedByteArray = read_bytes("res://tests/fixtures/saves/%s.json" % sample[0])
		write_bytes(store.path(ONE), bytes)
		var result: LoadResult = store.load_slot(ONE, catalog())
		check_eq(result.status, LOADED, "%s：%s" % [sample[0], "；".join(result.errors)])
		if result.session == null:
			continue
		var session: GameSession = result.session
		check(session.is_signed(sample[1]), "不必重新簽約")
		check_eq(StateAccess.artist(session.state).contract.company_share, 40, "維持公司 40%")
		check_eq(_without_contracts(result), SaveEnvelope.unpack(bytes, 3).body, "%s：帳本、現金與劇情都不變" % sample[0])
		check_eq(session.state.ledger.size(), sample[2], "已結算的週數")
		if session.state.phase == GameState.Phase.REPORT:
			session.close_report()
		session.set_slot(0, "shift")
		session.commit_week(session.state.plan)
		check_eq(session.state.ledger[session.state.week][0].income, 2000, "之後的收入仍以 40% 計算")


## 第 3 版已完成試演的玩家，不必重做任何事就能談合約。
func test_schema_3_players_can_negotiate_right_away() -> void:
	var bytes: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_3_ready.json")
	write_bytes(store.path(ONE), bytes)
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "；".join(result.errors))
	check_eq(_without_contracts(result), SaveEnvelope.unpack(bytes, 3).body, "探索成果都不變")
	var journey: Playthrough = Playthrough.new(ContentLoader.load_all().story, result.session, "mu", Playthrough.by_score(1))
	check_eq(journey.sit_down(), GameSession.Outcome.OK, "坐下來談")
	journey.bargain()
	check_eq(journey.sign(), GameSession.Outcome.OK, "簽約")
	check_eq([StateAccess.artist(result.session.state).contract.terms, StateAccess.artist(result.session.state).contract.company_share >= 75], ["rookie", true], "還沒談過，直接使用新的條款")


func test_damaged_schema_3_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["roster"] = {}, func(body: Dictionary) -> void: body["roster"] = [1],
		func(body: Dictionary) -> void: body["scouting"] = [], func(body: Dictionary) -> void: body["scouting"]["mu"] = 1,
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_3_signed.json"), 3).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body, 3), {}, "無法升級")


## 重新寫出的內容，去掉第 5 版新增的條款與忠誠度。
func _without_terms(result: LoadResult) -> Dictionary:
	var written: Dictionary = _written(result)
	for artist: Dictionary in written["roster"]:
		check_eq([artist["contract"]["terms"], artist["loyalty"]], ["trial", 50.0], "舊合約保留當時的條款，忠誠度從基準開始，不追溯讓利")
		artist["contract"].erase("terms")
		artist.erase("loyalty")
	for id: String in written["scouting"]:
		var talks: Dictionary = written["scouting"][id]["talks"]
		check_eq(talks["terms"], "" if (talks["moves"] as Array).is_empty() else "trial", "%s 談判的條款" % id)
		talks.erase("terms")
	return written


func _load_sample(sample: String) -> LoadResult:
	write_bytes(store.path(ONE), read_bytes("res://tests/fixtures/saves/%s.json" % sample))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LOADED, "%s：%s" % [sample, "；".join(result.errors)])
	return result


## 第 4 版的正式樣本，由已交付試玩的版本寫出，涵蓋未談、談到一半、次數用完、破裂、結束，以及八種已簽約的分成。
## 除了第 5 版新增的欄位，重新寫出必須完全相同，因此欄位的意義改變時一定要升級版本。
func test_reads_every_recorded_schema_4_file() -> void:
	var samples: Array[String] = ["schema_4_talks", "schema_4_signed", "schema_4_open", "schema_4_final", "schema_4_broke", "schema_4_ended", "schema_4_ready"]
	for share: int in [25, 30, 35, 40, 45, 50, 55, 60]:
		samples.append("schema_4_signed_%d" % share)
	for sample: String in samples:
		var result: LoadResult = _load_sample(sample)
		if result.session:
			check_eq(_without_terms(result), SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/%s.json" % sample), 4).body, "%s：重新寫出的內容完全相同" % sample)


## 已簽約的舊合約維持原本的分成。過去的帳本不變，之後的收入、預覽與存讀檔也都用原本的分成。
func test_schema_4_contracts_keep_their_share_forever() -> void:
	for share: int in [25, 30, 35, 40, 45, 50, 55, 60]:
		var session: GameSession = _load_sample("schema_4_signed_%d" % share).session
		if session == null:
			continue
		check_eq([StateAccess.artist(session.state).contract.company_share, StateAccess.artist(session.state).loyalty], [share, 50], "%d%% 不變" % share)
		check_eq([session.state.ledger[1][0].income, session.state.ledger[1][0].artist_income], [50 * share, 5000 - 50 * share], "%d%% 過去的帳本" % share)
		if session.state.phase == GameState.Phase.REPORT:
			session.close_report()
		session.set_slot(0, "shift")
		var preview: WeekReport = session.preview(session.state.plan)
		var before: int = StateAccess.cash(session.state)
		session.commit_week(session.state.plan)
		var entry: LedgerEntry = session.state.ledger[session.state.week][0]
		check_eq([entry.income, entry.artist_income, preview.cash_end], [50 * share, 5000 - 50 * share, StateAccess.cash(session.state)], "%d%% 之後的收入" % share)
		check(StateAccess.cash(session.state) < before + 50 * 65, "沒有被提高到新合約的分成")
		check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "以目前版本寫入")
		check_same(store.load_slot(TWO, catalog()).session, session, "%d%% 再次讀取" % share)


func test_damaged_schema_4_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["roster"] = {}, func(body: Dictionary) -> void: body["roster"] = [1],
		func(body: Dictionary) -> void: body["roster"][0].erase("contract"), func(body: Dictionary) -> void: body["scouting"] = [],
		func(body: Dictionary) -> void: body["scouting"]["mu"].erase("talks"), func(body: Dictionary) -> void: body["scouting"]["mu"]["talks"]["moves"] = 1,
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_4_signed.json"), 4).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body, 4), {}, "無法升級")


## 第 5 版的正式樣本：舊談判改用新條款之後談到一半，以及讓利簽約並結算一週等局面。除了第 6 版新增的欄位，重新寫出必須完全相同。
func test_reads_the_recorded_schema_5_files() -> void:
	for name: String in SCHEMA_5_SAMPLES:
		var sample: String = "schema_5_%s" % name
		var result: LoadResult = _load_sample(sample)
		if result.session == null:
			continue
		check_eq(_written(result), SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/%s.json" % sample), 5).body, "%s：重新寫出的內容完全相同" % sample)
		var state: GameState = result.session.state
		if sample == "schema_5_talks":
			var talks: ContractTalks = StateAccess.talks(state, "yuan")
			check_eq([talks.terms, talks.moves[0].offer < 50, talks.offer() >= 50], ["rookie", true, true], "保留舊條款的經過")
		elif sample == "schema_5_signed":
			check_eq([StateAccess.artist(state).contract.terms, StateAccess.artist(state).contract.company_share, StateAccess.artist(state).loyalty, state.ledger[1][0].income], ["rookie", 70, 65, 3500], "合約、忠誠度與收入")


## 補上的內容只取決於存檔的種子，因此每次讀取都相同，存檔後也不再改變。不同的種子有不同的結果。
func test_added_potential_never_changes_between_loads() -> void:
	var seen: Dictionary[int, bool] = {}
	for sample: String in SCHEMA_5_SAMPLES:
		var first: GameSession = _load_sample("schema_5_%s" % sample).session
		check_same(SaveStore.new(directory).load_slot(ONE, catalog()).session, first, "%s 再次讀取" % sample)
		check_eq(store.save(TWO, first).status, SaveResult.Status.SAVED, "%s 以目前版本寫入" % sample)
		check_same(store.load_slot(TWO, catalog()).session, first, "%s 寫入後讀取" % sample)
		for id: String in StateAccess.people(first.state):
			var potential: Potential = StateAccess.potential(first.state, id)
			seen[hash([id, potential.start, potential.caps])] = true
			for ability: String in NEW_ABILITIES:
				var span: Abilities.Span = first.catalog.abilities.templates[first.catalog.artists[id].template].spans[ability]
				check(potential.start[ability] >= span.start_from and potential.start[ability] <= span.start_to and potential.caps[ability] >= span.cap_from and potential.caps[ability] <= span.cap_to, "%s %s 的 %s 在範圍內" % [sample, id, ability])
	check_eq(seen.size(), 4, "兩個種子、兩位新人各有自己的結果")


## 固定的結果。之後調整 abilities.json 或產生規則時，升級舊存檔得到的數值也不可改變。
func test_added_potential_is_frozen() -> void:
	var state: GameState = _load_sample("schema_5_scouting").session.state
	for sample: Array in FROZEN:
		var potential: Potential = StateAccess.potential(state, sample[0])
		check_eq([potential.aptitude, potential.start.values(), potential.caps.values()], [sample[1], Array(sample[2], TYPE_INT, "", null), Array(sample[3], TYPE_INT, "", null)], sample[0])


## 訓練過的能力與歷史帳本不變，升級後可以繼續訓練到原本的個人上限。
func test_schema_5_growth_and_caps_are_kept() -> void:
	var session: GameSession = _load_sample("schema_5_planning").session
	var before: int = StateAccess.artist(session.state).abilities["act"]
	check_eq([StateAccess.artist(session.state).id, before], ["yuan", 344], "已取得的成長")
	var gained: int = session.preview(session.state.plan).ability_gains["act"]
	check(gained > 24, "排好的課程仍然有效，而且更新後的訓練開始受天賦影響")
	session.commit_week(session.state.plan)
	check_eq(StateAccess.artist(session.state).abilities["act"], 344 + gained, "接著成長")
	check_eq([StateAccess.potential(session.state, "mu").caps["act"], StateAccess.potential(session.state, "yuan").caps["sing"]], [500, 500], "原本的個人上限不變")


## 上限不可低於已經練到的能力。
func test_added_caps_are_never_below_the_current_ability() -> void:
	var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_5_signed.json"), 5).body
	var id: String = body["roster"][0]["id"]
	body["roster"][0][MAIN[id]] = 950.0
	var upgraded: Dictionary = SaveMigrations.new().upgrade(body, 5)
	check_eq(upgraded["scouting"][id]["potential"]["caps"][MAIN[id]], 950, "上限跟著目前能力")
	check_eq(upgraded["roster"][0][MAIN[id]], 950.0, "能力沒有降低")


func test_damaged_schema_5_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["roster"] = {}, func(body: Dictionary) -> void: body["roster"] = [1],
		func(body: Dictionary) -> void: body["scouting"] = [], func(body: Dictionary) -> void: body["scouting"].erase("yuan"),
		func(body: Dictionary) -> void: body.erase("seed"), func(body: Dictionary) -> void: body["seed"] = 42.0,
		func(body: Dictionary) -> void: body["roster"][0].erase("act"), func(body: Dictionary) -> void: body["roster"][0]["dance"] = 200.0,
		func(body: Dictionary) -> void: body["scouting"]["mu"]["potential"] = {},
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_5_signed.json"), 5).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body, 5), {}, "無法升級")
	var strange: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_5_signed.json"), 5).body
	strange["roster"][0]["id"] = 7.0
	check_eq(SaveCodec.decode(SaveMigrations.new().upgrade(strange, 5), catalog()).session, null, "藝人 ID 不是文字")


## 舊格式的原檔在第一次存檔前另外保留，連續存檔與刪除存檔槽都不會讓它消失。
func test_the_original_old_file_is_kept_forever() -> void:
	var original: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_5_ready.json")
	var session: GameSession = _load_sample("schema_5_ready").session
	check_eq(DirAccess.get_files_at(directory).size(), 1, "只讀取時不產生任何檔案")
	for repeat: int in 3:
		session.end_day()
		check_eq(store.save(ONE, session).status, SaveResult.Status.SAVED, "第 %d 次存檔" % (repeat + 1))
	check(read_bytes(store.path(ONE, SaveStore.BACKUP)) != original, "備份已經換成新的進度")
	store.delete(ONE)
	var kept: PackedStringArray = DirAccess.get_files_at(directory)
	check_eq(kept.size(), 1, "只留下一份原檔 %s" % ", ".join(kept))
	check(kept[0].contains(".v5.") and read_bytes(directory.path_join(kept[0])) == original, "內容與原檔完全相同")
	check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.EMPTY, "保留的原檔不會被當成目前進度")


## 讀取舊的探索存檔後直接簽約，中途沒有任何探索存檔。自動清除探索槽時，原檔仍要保留。
func test_signing_right_after_upgrading_keeps_the_original() -> void:
	for sample: Array in [["schema_5_talks", "yuan"], ["schema_4_open", "mu"]]:
		var original: PackedByteArray = read_bytes("res://tests/fixtures/saves/%s.json" % sample[0])
		write_bytes(store.path(EXPLORE), original)
		var service: GameService = GameService.new(catalog(), store)
		check_eq(service.load_game(EXPLORE).status, LOADED, sample[0])
		check_eq(Scout.deal(service.session, sample[1]), GameSession.Outcome.OK, "直接簽約")
		check_eq(service.inspect(EXPLORE).status, LoadResult.Status.EMPTY, "探索槽已清除")
		check(service.inspect(AUTO).session.is_signed(sample[1]), "進度在自動槽")
		check(Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.begins_with("explore.json.v") and read_bytes(directory.path_join(file)) == original), "%s 的原檔仍在" % sample[0])
		for file: String in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(file))


## 原檔保留不下來時不可寫入，舊檔維持原樣。
func test_nothing_is_written_when_the_original_cannot_be_kept() -> void:
	var original: PackedByteArray = read_bytes("res://tests/fixtures/saves/schema_5_ready.json")
	var session: GameSession = _load_sample("schema_5_ready").session
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.ERROR, FaultyFiles.Mode.CRASH, FaultyFiles.Mode.TORN_CRASH, FaultyFiles.Mode.SILENT]:
		for fail_at: int in range(1, 30):
			write_bytes(store.path(ONE), original)
			var files: FaultyFiles = FaultyFiles.new(mode, fail_at)
			var status: SaveResult.Status = SaveStore.new(directory, files).save(ONE, session).status
			var archived: bool = Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.contains(".v5.") and read_bytes(directory.path_join(file)) == original)
			check(archived or read_bytes(store.path(ONE)) == original or read_bytes(store.path(ONE, SaveStore.BACKUP)) == original, "模式 %d 第 %d 次操作失敗後原檔仍在" % [mode, fail_at])
			check(archived or status != SaveResult.Status.SAVED, "模式 %d 第 %d 次：沒有保留原檔就不可回報成功" % [mode, fail_at])
			# 斷電可能留下寫到一半的原檔，下一次正常存檔必須把它補完整。
			if read_bytes(store.path(ONE)) == original:
				check_eq(SaveStore.new(directory).save(ONE, session).status, SaveResult.Status.SAVED, "模式 %d 第 %d 次之後重試" % [mode, fail_at])
				check(Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.contains(".v5.") and read_bytes(directory.path_join(file)) == original), "模式 %d 第 %d 次之後，重試保留了完整的原檔" % [mode, fail_at])
			for file: String in DirAccess.get_files_at(directory):
				DirAccess.remove_absolute(directory.path_join(file))


## 第 6 版的正式樣本：剛開局、可以簽約、談判中、週報、兩人的排程中、結束，以及由第 5 版升級的存檔。
func test_reads_the_recorded_schema_6_files() -> void:
	for name: String in SCHEMA_6_SAMPLES:
		var result: LoadResult = _load_sample("schema_6_%s" % name)
		if result.session == null:
			continue
		check_eq(_without_traits(result), SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_6_%s.json" % name), 6).body, "%s：除了第 7 版新增的欄位，重新寫出的內容完全相同" % name)
		var generation: int = Potential.FROM_OLD_SAVE if name == "upgraded" else 1
		check(StateAccess.people(result.session.state).all(func(id: String) -> bool: return StateAccess.potential(result.session.state, id).generation == generation), "%s 的產生版本" % name)


## 補上的天賦只取決於存檔的種子，讀取多少次都相同，而且與新遊戲使用相同的規則。
func test_added_traits_are_stable_and_frozen() -> void:
	for name: String in SCHEMA_6_SAMPLES:
		var first: GameSession = _load_sample("schema_6_%s" % name).session
		check_same(SaveStore.new(directory).load_slot(ONE, catalog()).session, first, "%s 再次讀取" % name)
		check_eq(store.save(TWO, first).status, SaveResult.Status.SAVED, "%s 寫入" % name)
		check_same(store.load_slot(TWO, catalog()).session, first, "%s 寫入後讀取" % name)
	var state: GameState = _load_sample("schema_6_scouting").session.state
	for sample: Array in FROZEN_TRAITS:
		check_eq(StateAccess.traits(state, sample[0]).ids(), Array(sample[1], TYPE_STRING, "", null), "%s 的固定結果" % sample[0])


## 凍結的抽取名單在目前的規則還是第 1 版時必須相同，否則新增天賦時忘了提高版本。
func test_frozen_pool_matches_generation_one() -> void:
	var current: Traits = catalog().traits
	if current.generation != 1:
		return
	for id: String in CORES:
		for seed_value: int in range(1, 301):
			var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_6_scouting.json"), 6).body
			body["seed"] = str(seed_value)
			var upgraded: Dictionary = SaveMigrations.new().upgrade(body, 6)["scouting"][id]["traits"]
			var cores: Array[String] = []
			cores.assign(CORES[id])
			var expected: TraitSet = TraitRules.generate(current, cores, seed_value, id)
			check_eq([upgraded["cores"], upgraded["positives"], upgraded["negative"]], [cores, expected.positives, expected.negative], "%s 種子 %d" % [id, seed_value])


## 升級後從零頭 0 開始，之後的訓練才受天賦影響。舊的上限仍然有效。
func test_schema_6_training_continues_after_upgrading() -> void:
	var session: GameSession = _load_sample("schema_6_planning_yuan").session
	var before: int = StateAccess.artist(session.state).abilities["act"]
	var history: Array = session.state.ledger.keys()
	session.commit_week(session.state.plan)
	var total: int = 0
	for entry: LedgerEntry in session.state.ledger[session.state.week]:
		if entry.stat == "act":
			check(entry.effect >= 125, "沉浸式演技生效")
			check(entry.ability_before >= 400, "這份樣本不會跨過階段")
			total += 12 * 75 * entry.effect * 100
	@warning_ignore("integer_division")
	check_eq([StateAccess.artist(session.state).abilities["act"], StateAccess.artist(session.state).rests["act"]], [before + total / 1000000, total % 1000000], "由零頭 0 開始累積")
	check_eq(history.size(), 3, "先前的三週都還在")
	check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "寫入")
	check_same(store.load_slot(TWO, catalog()).session, session, "含零頭的存檔再次讀取")


func test_damaged_schema_6_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["roster"] = {}, func(body: Dictionary) -> void: body["roster"][0]["id"] = 7.0,
		func(body: Dictionary) -> void: body["roster"][0]["rests"] = {}, func(body: Dictionary) -> void: body["scouting"]["mu"]["traits"] = {},
		func(body: Dictionary) -> void: body["scouting"]["mu"].erase("marks"), func(body: Dictionary) -> void: body["scouting"].erase("yuan"),
		func(body: Dictionary) -> void: body["ledger"] = {}, func(body: Dictionary) -> void: body["ledger"][0]["effect"] = 100.0,
		func(body: Dictionary) -> void: body.erase("seed"),
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_6_planning_mu.json"), 6).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body, 6), {}, "無法升級")


func test_reads_the_recorded_schema_7_files() -> void:
	for name: String in SCHEMA_7_SAMPLES:
		var original: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_%s.json" % name), 7).body
		var result: LoadResult = _load_sample("schema_7_%s" % name)
		if result.session == null:
			continue
		check_eq(_without_courses(result), original, "%s：除了公式欄位與零頭的單位，重新寫出的內容完全相同" % name)
		check_eq(store.save(TWO, result.session).status, SaveResult.Status.SAVED, "%s 寫入" % name)
		check_same(store.load_slot(TWO, catalog()).session, result.session, "%s 寫入後讀取" % name)
		# 週報由帳本重建，因此歷史週報的能力與現金都和當時相同。
		var settled: Array = original["ledger"].filter(func(entry: Dictionary) -> bool: return entry["slot"] == -1.0)
		for rent: Dictionary in settled:
			var report: WeekReport = result.session.report(int(rent["week"]))
			var gains: Dictionary[String, int] = {}
			for entry: Dictionary in original["ledger"]:
				if entry["week"] == rent["week"] and entry["stat"]:
					gains[entry["stat"]] = gains.get(entry["stat"], 0) + int(entry["ability_after"] - entry["ability_before"])
			check_eq([report.cash_end, report.ability_gains], [int(rent["cash_after"]), gains], "%s 第 %d 週的週報" % [name, rent["week"]])


## 零頭 0.16 換算後繼續累積。原本排好的課程照常執行，使用新的公式。
func test_schema_7_rests_and_plans_carry_over() -> void:
	var session: GameSession = _load_sample("schema_7_planning_mu").session
	check_eq([StateAccess.artist(session.state).abilities["sing"], StateAccess.artist(session.state).rests["sing"]], [433, 160000], "433.16")
	check_eq(session.state.plan.slots.values().count("vocal"), 2, "排好的課程還在")
	session.commit_week(session.state.plan)
	var total: int = 433160000
	for entry: LedgerEntry in session.state.ledger[3]:
		if entry.stat == "sing":
			check_eq([entry.formula, entry.stage], [LedgerEntry.Formula.SEGMENTED, 75], "使用新的公式")
			total += 12 * 75 * entry.effect * 100
	@warning_ignore("integer_division")
	check_eq([StateAccess.artist(session.state).abilities["sing"], StateAccess.artist(session.state).rests["sing"]], [total / 1000000, total % 1000000], "沒有遺失零頭")
	check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "新舊公式並存的帳本")
	check_same(store.load_slot(TWO, catalog()).session, session, "再次讀取")


## 舊存檔已經到達上限時，排好的課程改為免費休息。
func test_schema_7_capped_ability_stops_paying() -> void:
	var session: GameSession = _load_sample("schema_7_capped").session
	var before: int = StateAccess.artist(session.state).abilities["sing"]
	check_eq(before, StateAccess.potential(session.state, "mu").caps["sing"], "已經到達上限")
	session.commit_week(session.state.plan)
	var stopped: Array = session.report(2).interrupted
	check_eq(stopped.map(func(entry: LedgerEntry) -> Array: return [entry.reason, entry.expense]), [[LedgerEntry.Reason.CAPPED, 0], [LedgerEntry.Reason.CAPPED, 0]], "兩堂課都不收費")
	check_eq(StateAccess.artist(session.state).abilities["sing"], before, "能力不變")
	check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "寫入")


func test_damaged_schema_7_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["roster"] = {}, func(body: Dictionary) -> void: body["roster"][0].erase("rests"),
		func(body: Dictionary) -> void: body["roster"][0]["rests"]["sing"] = "16", func(body: Dictionary) -> void: body["ledger"] = {},
		func(body: Dictionary) -> void: body["ledger"][0] = [], func(body: Dictionary) -> void: body["ledger"][0].erase("rest"),
		func(body: Dictionary) -> void: body["ledger"][0]["rest"] = "0", func(body: Dictionary) -> void: body["ledger"][0]["stat"] = 0.0,
		func(body: Dictionary) -> void: body["ledger"][0]["formula"] = "staged",
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body, 7), {}, "無法升級")


## 不合法的第 7 版零頭由讀檔的檢查拒絕：藝人與帳本、課程與其他行程、只改一邊或兩邊同時改。
func test_illegal_schema_7_rests_are_refused() -> void:
	for rest: Variant in [-1, -0.5, 0.5, 15.5, 99.5, 100, 1000000, 1e18, 1e300, INF, -INF, "16", null, true, [], {}]:
		for place: int in 4:
			var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
			if place in [0, 2]:
				body["roster"][0]["rests"]["sing"] = rest
			if place in [1, 2]:
				_last_lesson(body)["rest"] = rest
			if place == 3:
				body["ledger"][0]["rest"] = rest
			_check_refused(body, 7, "零頭 %s，%s" % [rest, ["藝人", "帳本", "兩邊同時", "不是課程"][place]])


## 第 8 版才有的欄位不屬於第 7 版。即使只有一個、即使是 0，也拒絕，不默默忽略。
func test_schema_8_fields_are_refused_in_schema_7() -> void:
	for field: String in ["formula", "gain", "stage", "condition"]:
		for value: Variant in [0, 0.0, 12, "", "legacy", null]:
			for index: int in 2:
				var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
				(body["ledger"][0] if index == 0 else _last_lesson(body))[field] = value
				_check_refused(body, 7, "%s 為 %s，%s" % [field, value, ["不是課程", "課程"][index]])


## 第 8 版才有的課程與停課原因也不屬於第 7 版。
func test_schema_8_content_is_refused_in_schema_7() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["ledger"][2].merge({"reason": "locked", "planned_id": "pop_singing"}, true),
		func(body: Dictionary) -> void: body["ledger"][2].merge({"reason": "capped", "planned_id": "vocal"}, true),
		func(body: Dictionary) -> void: _last_lesson(body).merge({"planned_id": "vocal_master", "action_id": "vocal_master"}, true),
		func(body: Dictionary) -> void: body["plan"]["20"] = "pop_singing",
		func(body: Dictionary) -> void: body["plan"] = [], func(body: Dictionary) -> void: body["plan"]["20"] = 3.0,
		func(body: Dictionary) -> void: body["ledger"][2]["reason"] = 1.0, func(body: Dictionary) -> void: body["ledger"][2]["planned_id"] = [], func(body: Dictionary) -> void: body["ledger"][2]["action_id"] = null,
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
		break_it.call(body)
		_check_refused(body, 7, "不屬於第 7 版的內容")
	# 其他檢查都通過，只有這一項不屬於第 7 版。
	var capped: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_capped.json"), 7).body
	var free: Array = capped["ledger"].filter(func(entry: Dictionary) -> bool: return entry["action_id"] == "rest" and entry["planned_id"] == "rest")
	free.back().merge({"reason": "capped", "planned_id": "vocal"}, true)
	_check_refused(capped, 7, "已經到達上限，但第 7 版沒有這種停課原因")
	var tired: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
	tired["ledger"][2].merge({"reason": "exhausted", "planned_id": "scene_acting"}, true)
	_check_refused(tired, 7, "排定的課程不屬於第 7 版")


func _check_refused(body: Dictionary, schema: int, label: String) -> void:
	write_bytes(store.path(ONE), SaveEnvelope.pack(schema, body))
	check(store.load_slot(ONE, catalog()).status != LOADED, label)


## 第 8 版的正式樣本，由審查基準 9b9219c 寫出：含零頭、五種停課原因、到達上限，以及新舊公式並存的帳本。
func test_reads_the_recorded_schema_8_files() -> void:
	var formulas: Dictionary[LedgerEntry.Formula, bool] = {}
	for name: String in ["scouting", "talks", "planning_mu", "planning_yuan", "report", "mixed", "finished"]:
		var original: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_8_%s.json" % name), 8).body
		var result: LoadResult = _load_sample("schema_8_%s" % name)
		if result.session == null:
			continue
		check_eq(_without_crossed(result), original, "%s：除了新增的欄位，重新寫出的內容完全相同" % name)
		for page: Array in result.session.state.ledger.values():
			for entry: LedgerEntry in page:
				formulas[entry.formula] = true
		if result.session.state.phase == GameState.Phase.PLANNING:
			result.session.commit_week(result.session.state.plan)
			for entry: LedgerEntry in result.session.state.ledger[result.session.state.week]:
				check(not entry.stat or entry.formula == LedgerEntry.Formula.SEGMENTED, "%s 更新後的課程使用分段公式" % name)
		check_eq(store.save(TWO, result.session).status, SaveResult.Status.SAVED, "%s 寫入" % name)
		check_same(store.load_slot(TWO, catalog()).session, result.session, "%s 寫入後讀取" % name)
	check(formulas.has(LedgerEntry.Formula.LEGACY) and formulas.has(LedgerEntry.Formula.STAGED), "樣本涵蓋兩種舊公式")


## 第 8 版的紀錄整堂課只用一個階段。竄改之後，舊公式的檢查仍然有效。
func test_schema_8_growth_is_still_verified() -> void:
	for sample: Array in [["gain", 18.0], ["stage", 100.0], ["effect", 180.0], ["condition", 50.0], ["rest", 1.0], ["ability_after", 999.0]]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_8_planning_mu.json"), 8).body
		_last_lesson(body)[sample[0]] = sample[1] if _last_lesson(body)[sample[0]] != sample[1] else sample[1] + 1
		_check_refused(body, 8, "修改 %s" % sample[0])
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["ledger"] = {}, func(body: Dictionary) -> void: body["ledger"][0] = 1.0,
		func(body: Dictionary) -> void: body["ledger"][0]["crossed"] = [], func(body: Dictionary) -> void: body["ledger"][0].erase("formula"),
		func(body: Dictionary) -> void: body["ledger"][0]["formula"] = 2.0,
		func(body: Dictionary) -> void: _last_lesson(body)["formula"] = "segmented",
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_8_planning_mu.json"), 8).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body.duplicate(true), 8), {}, "無法升級")
		_check_refused(body, 8, "完整讀檔")


## 零頭 0 到 99 全部合法，JSON 讀成浮點數的整數也相同。
func test_every_legal_schema_7_rest_is_converted() -> void:
	for rest: int in 100:
		for value: Variant in [rest, float(rest)]:
			var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_7_planning_mu.json"), 7).body
			body["roster"][0]["rests"]["sing"] = value
			_last_lesson(body)["rest"] = value
			write_bytes(store.path(ONE), SaveEnvelope.pack(7, body))
			var result: LoadResult = store.load_slot(ONE, catalog())
			check(result.status == LOADED and StateAccess.artist(result.session.state).rests["sing"] == rest * 10000, "零頭 %s" % value)


## 最後一堂歌藝課的紀錄。
func _last_lesson(body: Dictionary) -> Dictionary:
	return body["ledger"].filter(func(entry: Dictionary) -> bool: return entry["stat"] == "sing").back()


## 第 9 版的正式樣本，由審查基準 ae707b8 寫出。當時沒有每週上限，因此有的週次同一項能力上了 9 堂。
## 已經結算的紀錄完全不變，尚未執行的行程原樣保留，執行時才依新規則處理。
func test_reads_the_recorded_schema_9_files() -> void:
	var most: int = 0
	for name: String in ["scouting", "talks", "overfull_mu", "overfull_yuan", "report", "mixed", "finished"]:
		var original: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_9_%s.json" % name), 9).body
		var result: LoadResult = _load_sample("schema_9_%s" % name)
		if result.session == null:
			continue
		check_eq(body_of_result(result), original, "%s：重新寫出的內容完全相同" % name)
		check_eq(store.save(TWO, result.session).status, SaveResult.Status.SAVED, "%s 寫入" % name)
		check_same(store.load_slot(TWO, catalog()).session, result.session, "%s 寫入後讀取" % name)
		for page: Array in result.session.state.ledger.values():
			for ability: String in Abilities.IDS:
				most = maxi(most, page.filter(func(entry: LedgerEntry) -> bool: return entry.stat == ability).size())
	check_eq(most, 9, "樣本包含每週超過 3 堂的歷史紀錄")


func body_of_result(result: LoadResult) -> Dictionary:
	return JSON.parse_string(JSON.stringify(SaveCodec.encode(result.session, result.saved_at, result.game_version)))


func test_overfull_schema_9_plans_follow_the_new_rule_when_executed() -> void:
	for sample: Array in [["overfull_mu", "sing", 9], ["overfull_yuan", "act", 6]]:
		var session: GameSession = _load_sample("schema_9_%s" % sample[0]).session
		var planned: Dictionary[int, String] = session.state.plan.slots.duplicate()
		check_eq(session.weekly_lessons(session.state.plan)[sample[1]].x, sample[2], "%s 排定的堂數原樣保留" % sample[0])
		var history: Array = [1, 2].map(func(week: int) -> Dictionary: return session.report(week).ability_gains)
		var preview: WeekReport = session.preview(session.state.plan)
		check_eq(session.commit_week(session.state.plan), GameSession.Outcome.OK, "%s 可以執行" % sample[0])
		var report: WeekReport = session.report(3)
		check_eq(report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == sample[1]).size(), 3, "%s 只上 3 堂" % sample[0])
		var extra: Array = report.interrupted.filter(func(entry: LedgerEntry) -> bool: return entry.reason == LedgerEntry.Reason.WEEKLY_LIMIT)
		check(not extra.is_empty() and extra.all(func(entry: LedgerEntry) -> bool: return entry.expense == 0 and entry.action_id == "rest"), "%s 超額的課免費休息並列在週報" % sample[0])
		check_eq([report.cash_end, report.ability_gains], [preview.cash_end, preview.ability_gains], "%s 預覽等於結算" % sample[0])
		check_eq(session.state.plan.slots, planned, "%s 執行後仍看得到原本的安排" % sample[0])
		check_eq([1, 2].map(func(week: int) -> Dictionary: return session.report(week).ability_gains), history, "%s 過去的週報不變" % sample[0])
		check_eq(store.save(TWO, session).status, SaveResult.Status.SAVED, "%s 新舊週次並存" % sample[0])
		check_same(store.load_slot(TWO, catalog()).session, session, "%s 再次讀取" % sample[0])


func test_damaged_schema_9_content_is_refused() -> void:
	for break_it: Callable in [
		func(body: Dictionary) -> void: body["ledger"] = {}, func(body: Dictionary) -> void: body["ledger"][0] = 1.0,
		func(body: Dictionary) -> void: body["ledger"][-1]["reason"] = "weekly_limit", func(body: Dictionary) -> void: body["ledger"][0]["reason"] = 3.0,
	]:
		var body: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_9_overfull_mu.json"), 9).body
		break_it.call(body)
		check_eq(SaveMigrations.new().upgrade(body.duplicate(true), 9), {}, "無法升級")
		_check_refused(body, 9, "完整讀檔")
	# 其他檢查都通過，只是第 9 版還沒有這種停課原因。
	var full: Dictionary = SaveEnvelope.unpack(read_bytes("res://tests/fixtures/saves/schema_9_overfull_mu.json"), 9).body
	var week: Array = full["ledger"].slice(0, 21)
	var rests: Array = week.filter(func(entry: Dictionary) -> bool: return entry["action_id"] == "rest" and entry["planned_id"] == "rest")
	var last: Dictionary = week.filter(func(entry: Dictionary) -> bool: return entry["stat"] == "sing").back()
	var late: Array = rests.filter(func(entry: Dictionary) -> bool: return entry["slot"] > last["slot"])
	check(not late.is_empty(), "樣本在最後一堂課之後有休息")
	late[0].merge({"reason": "weekly_limit", "planned_id": "vocal"}, true)
	_check_refused(full, 9, "第 9 版沒有每週堂數")
