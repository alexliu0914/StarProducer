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


## 以目前的規則重建樣本當時的遊戲，只比較第 1 版已有的內容。
func _rebuild(sample: String) -> GameSession:
	match sample:
		"signed":
			return new_session()
		"planning":
			var planning: GameSession = session_at(3, catalog(), "yuan")
			fill_week(planning)
			return planning
		"report":
			var report: GameSession = session_at(2)
			fill_week(report)
			report.commit_week(report.state.plan)
			return report
		"finished":
			var finished: GameSession = session_at(4, catalog(), "yuan")
			fill_week(finished)
			finish(finished)
			return finished
	return GameSession.new_game(catalog(), 42)


func _without_scouting(session: GameSession) -> Dictionary:
	var result: Dictionary = dump_session(session)
	for field: String in ["candidates", "story", "rival_id"]:
		result["state"].erase(field)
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
		check_eq([state.week, state.cash, state.phase, state.artist.id if state.artist else "", state.rival_id], expected, sample)
		check_eq(_without_scouting(result.session), _without_scouting(_rebuild(sample)), "%s：現金、能力、行程與歷史帳本完全保留" % sample)
		check_eq(read_bytes(store.path(ONE)), original, "%s：讀檔不改動舊檔" % sample)


func test_signed_players_do_not_have_to_sign_again() -> void:
	for sample: String in ["signed", "planning", "report", "finished"]:
		write_bytes(store.path(ONE), read_bytes(FIXTURES % sample))
		var session: GameSession = store.load_slot(ONE, catalog()).session
		var signed: String = EXPECTED[sample][3]
		var rival: String = EXPECTED[sample][4]
		check(session.is_signed(signed) and session.is_rival(rival), "%s：兩人的歸屬" % sample)
		check(session.knows(signed, CandidateState.Mark.AUDITIONED), "%s：視為看過試演" % sample)
		check_eq(session.state.candidates[signed].revealed.keys(), [MAIN[signed]], "%s：主能力" % sample)
		check(session.knows(rival, CandidateState.Mark.MET), "%s：見過另一位" % sample)
		check_eq(session.known_ability(rival, MAIN[rival]), GameSession.UNKNOWN, "%s：沒有替玩家揭露另一位的能力" % sample)
		check_eq(session.sign_artist(rival), GameSession.Outcome.WRONG_PHASE, "%s：不可重新簽約" % sample)


func test_unsigned_player_explores_from_the_beginning() -> void:
	write_bytes(store.path(ONE), read_bytes(FIXTURES % "scouting"))
	var session: GameSession = store.load_slot(ONE, catalog()).session
	for id: String in session.state.candidates:
		check(session.state.candidates[id].marks.is_empty(), "%s 尚未遇見" % id)
	var story: Story = Stories.classic()
	Scout.audition(story, session, "yuan")
	check_eq(session.sign_artist("yuan"), GameSession.Outcome.OK, "可以走完探索與簽約")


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
	check_eq([state.artist.id, state.rival_id, state.phase, state.week, state.cash], ["mu", "yuan", GameState.Phase.REPORT, 1, 61000], "遊戲狀態")
	check_eq(state.candidates["mu"].revealed.keys(), ["sing"], "揭露的能力")
	check(state.story.read.has_all(body["story"]["read"]), "已讀紀錄")
	check(state.story.read.size() > 20 and state.story.choices.size() >= 3, "樣本包含劇情進度")
	var written: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(result.session, result.saved_at, result.game_version)))
	for id: String in written["scouting"]:
		for field: String in ["visits", "facts", "relationship"]:
			written["scouting"][id].erase(field)
	check_eq(written["prep_day"], 1.0, "視為準備期第 1 天")
	written.erase("prep_day")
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
	var known: RelationshipState = session.state.candidates["mu"].relationship
	check_eq(People.AXES.map(known.value), [25, 30, 35, 30, 30, 60], "江沐禾由起點開始，熟悉度依進度補上")
	check_eq(People.AXES.map(session.state.candidates["yuan"].relationship.value), [30, 30, 30, 5, 35, 45], "許知遠只見過一面")
	check_eq([session.state.candidates["mu"].visits, session.state.candidates["mu"].facts.keys()], [[1] as Array[int], ["had_offer"]], "拜訪日期與已說過的情報")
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
	var mu: CandidateState = result.session.state.candidates["mu"]
	check_eq([result.session.state.prep_day, mu.visits], [3, [1, 2] as Array[int]], "日期")
	check_eq(mu.relationship.events.slice(0, 3).map(func(event: RelationshipState.Event) -> String: return event.approach),
		["push_sign", "joke", "apologize"], "事件順序")
	check("scam_fee" in mu.facts, "情報")
	check_eq(result.session.days_since_read("mu_first_end"), 2, "讀到的日期")
	check(result.session.can_sign("mu"), "可以接著簽約")
	check_eq(JSON.parse_string(JSON.stringify(SaveCodec.encode(result.session, result.saved_at, result.game_version))), body, "重新寫出的內容完全相同")
