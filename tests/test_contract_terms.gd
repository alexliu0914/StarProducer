extends SaveTestCase
## 合約條款的版本：舊存檔進行中的談判維持舊條款，談完那一輪才改用新的，而且不能藉此一再取得反提案次數。
## 樣本由已交付試玩的第 4 版程式寫出。

const OK: GameSession.Outcome = GameSession.Outcome.OK


func _load(sample: String) -> GameSession:
	write_bytes(store.path(ONE), read_bytes("res://tests/fixtures/saves/%s.json" % sample))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, LoadResult.Status.LOADED, "%s：%s" % [sample, "；".join(result.errors)])
	return result.session


func _reload(session: GameSession) -> GameSession:
	return SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 0, ""))), catalog()).session


func _talks(session: GameSession, id: String) -> ContractTalks:
	return StateAccess.talks(session.state, id)


func _propose(session: GameSession, id: String, share: int) -> GameSession.Outcome:
	return session.propose(id, share, _talks(session, id).moves.size())


## 新舊條款各自的範圍。新合約不接受 25%，舊合約不接受 85%。
func test_each_edition_has_its_own_range() -> void:
	var people: People = catalog().people
	check_eq(people.current().shares(), [85, 80, 75, 70, 65, 60, 55, 50] as Array[int], "新合約")
	check_eq(people.terms["trial"].shares(), [60, 55, 50, 45, 40, 35, 30, 25] as Array[int], "舊合約")
	check_eq(people.current().id, "rookie", "新的談判使用素人條款")


## 談到一半的舊談判：條件、上限、剩餘次數與可以選擇的範圍都和更新前相同，並可直接以舊條款簽約。
func test_open_talks_finish_under_the_old_terms() -> void:
	var session: GameSession = _load("schema_4_open")
	check_eq([_talks(session, "mu").terms, _talks(session, "mu").offer(), session.share_ceiling("mu"), session.counters_left("mu")], ["trial", 40, 45, 2], "和更新前相同")
	check_eq(session.open_talks("mu"), OK, "接著談")
	check_eq([_talks(session, "mu").terms, session.counters_left("mu")], ["trial", 2], "坐下來不會改變條款或次數")
	for share: int in [65, 85]:
		check_eq(_propose(session, "mu", share), GameSession.Outcome.INVALID_SHARE, "舊條款沒有 %d%%" % share)
	check_eq([_propose(session, "mu", 45), _talks(session, "mu").offer(), session.counters_left("mu")], [OK, 45, 1], "依原本的規則同意")
	session = _reload(session)
	check_eq([session.sign_artist("mu", 45), StateAccess.artist(session.state).contract.terms, StateAccess.artist(session.state).contract.company_share], [OK, "trial", 45], "以舊條款簽約")
	check_eq(StateAccess.artist(session.state).loyalty, 50, "談到舊條款的上限，沒有讓利")
	check_eq(StateAccess.artist(_reload(session).state).contract.company_share, 45, "存讀檔後不變")


## 舊談判讓利到新合約不允許的 25%，仍然可以簽，也依舊條款的差距結算忠誠度。
func test_old_terms_still_allow_the_lowest_share() -> void:
	var session: GameSession = _load("schema_4_open")
	check_eq([_propose(session, "mu", 25), session.sign_artist("mu", 25)], [OK, OK], "以 25% 簽約")
	check_eq([StateAccess.artist(session.state).contract.company_share, StateAccess.artist(session.state).loyalty], [25, 70], "差距 20")
	session.set_slot(0, "shift")
	session.commit_week(session.state.plan)
	check_eq(session.state.ledger[1][0].income, 1250, "收入")


## 破裂或結束之後重新接觸，是新的一輪，改用新的條款。只會發生一次，之後的次數規則和新談判完全相同。
func test_a_new_round_uses_the_new_terms_only_once() -> void:
	for sample: Array in [["schema_4_ended", "mu"], ["schema_4_broke", "yuan"]]:
		var session: GameSession = _load(sample[0])
		var id: String = sample[1]
		check_eq(_talks(session, id).terms, "trial", "還沒重新接觸")
		check_eq(session.open_talks(id), GameSession.Outcome.TOO_SOON, "當天不能重談")
		check_eq(_talks(session, id).terms, "trial", "沒有談成就不改變")
		session.end_day()
		session = _reload(session)
		check_eq([session.open_talks(id), _talks(session, id).terms, _talks(session, id).moves[-1].kind, session.counters_left(id)], [OK, "rookie", ContractTalks.Kind.OPENED, 3], "%s 以新的條款重新開價" % sample[0])
		check(_talks(session, id).offer() >= 50 and _talks(session, id).offer() <= session.share_ceiling(id), "新的開價 %d%%" % _talks(session, id).offer())
		check(session.share_ceiling(id) >= 65, "上限也依新的條款")
		var plan: RelationshipState.Event = RelationshipState.Event.new()
		plan.source = "plan"
		plan.approach = "clear_plan"
		StateAccess.relationship(session.state, id).events.append(plan)
		var rounds: int = _talks(session, id).rounds()
		for attempt: int in 3:
			_propose(session, id, _talks(session, id).offer() + 5)
		for day: int in 5:
			session.end_talks(id)
			session.end_day()
			session = _reload(session)
			session.open_talks(id)
			check_eq([session.counters_left(id), _talks(session, id).rounds(), _talks(session, id).terms], [0, rounds, "rookie"], "之後再怎麼離開、換日或讀檔都不會再得到次數")
		check_eq(session.sign_artist(id, _talks(session, id).offer()), OK, "以新的條款簽約")
		check_eq(StateAccess.artist(session.state).contract.terms, "rookie", "合約記下條款")


## 改用新條款後關係先降後升，只要沒有超過以前談過的最高一級，就不會再重新開價。
func test_the_old_high_point_carries_over() -> void:
	var session: GameSession = _load("schema_4_ended")
	check_eq(_talks(session, "mu").basis, 45, "舊條款談過的最高點，相當於新條款的 70%")
	var start: Dictionary[String, int] = StateAccess.relationship(session.state, "mu").start
	var original: Dictionary[String, int] = start.duplicate()
	for axis: String in People.AXES:
		start[axis] += 12 if axis == People.WARINESS else -12
	check(session.share_ceiling("mu") < 45, "關係變差")
	session.end_day()
	session.open_talks("mu")
	check_eq([_talks(session, "mu").terms, _talks(session, "mu").basis, _talks(session, "mu").rounds()], ["rookie", 70, 2], "換算到新條款的同一級")
	start.assign(original)
	session.open_talks("mu")
	check_eq([session.share_ceiling("mu"), _talks(session, "mu").rounds()], [70, 2], "回到以前的程度，不重新開價")


## 次數用完但還沒結束的舊談判，不會因為更新而回復。
func test_used_counters_stay_used_after_the_update() -> void:
	var session: GameSession = _load("schema_4_final")
	for attempt: int in 3:
		session = _reload(session)
		session.open_talks("yuan")
		check_eq([_talks(session, "yuan").terms, session.counters_left("yuan"), _talks(session, "yuan").offer()], ["trial", 0, 45], "沒有回復")
		session.end_day()
	check_eq(_propose(session, "yuan", 50), GameSession.Outcome.NO_COUNTERS, "不能再提高")
	check_eq(session.sign_artist("yuan", 45), OK, "仍可簽約")


## 還在談的這一輪只能出現自己條款的分成。較早的舊輪次留在紀錄裡，仍然合法。
func test_a_round_only_accepts_its_own_shares() -> void:
	for sample: Array in [["trial", 40, 40, true], ["trial", 65, 40, false], ["rookie", 65, 75, true], ["rookie", 40, 75, false]]:
		var session: GameSession = GameSession.new_game(catalog(), 42)
		Scout.qualify(session, "mu")
		var talks: ContractTalks = _talks(session, "mu")
		talks.terms = sample[0]
		talks.basis = sample[2]
		talks.moves.append(ContractTalks.Move.new(1, ContractTalks.Kind.OPENED, sample[1]))
		check_eq(_reload(session) != null, sample[3], "%s 開價 %d%%" % [sample[0], sample[1]])
	var converted: GameSession = _load("schema_5_talks")
	check(_talks(converted, "yuan").moves[0].offer < 50 and _reload(converted) != null, "舊輪次的 40% 不影響讀檔")


## 還沒談過的舊存檔直接使用新的條款，探索成果都在。
func test_untouched_saves_start_with_the_new_terms() -> void:
	var session: GameSession = _load("schema_4_ready")
	check_eq([_talks(session, "mu").terms, session.share_ceiling("mu")], ["", 85], "關係最好時的上限")
	check_eq([session.open_talks("mu"), _talks(session, "mu").terms], [OK, "rookie"], "開始談")
	check(_talks(session, "mu").offer() in [65, 70, 75], "開價 %d%%" % _talks(session, "mu").offer())


## 舊談判的每一種回應都和更新前的規則相同。
func test_old_rules_answer_exactly_as_before() -> void:
	var samples: Array[Array] = [
		# 人物、說明過規劃、開價 30%、上限 45% 時要求、回應、之後的條件
		["mu", false, 35, ContractTalks.Kind.ACCEPTED, 35], ["mu", false, 45, ContractTalks.Kind.ASKED_WHY, 35], ["mu", true, 45, ContractTalks.Kind.ACCEPTED, 45],
		["mu", true, 50, ContractTalks.Kind.COUNTERED, 35], ["mu", true, 55, ContractTalks.Kind.STRAINED, 30], ["mu", true, 25, ContractTalks.Kind.CONCEDED, 25],
		["yuan", true, 50, ContractTalks.Kind.COUNTERED, 40], ["yuan", true, 60, ContractTalks.Kind.STRAINED, 30],
	]
	var style: Dictionary[String, People.TalkStyle] = catalog().people.terms["trial"].styles
	for sample: Array in samples:
		var talks: ContractTalks = ContractTalks.new()
		talks.terms = "trial"
		talks.moves.append(ContractTalks.Move.new(1, ContractTalks.Kind.OPENED, 30))
		var reply: ContractTalks.Move = ContractRules.respond(style[sample[0]], 3, talks, 45, sample[2], sample[1], 1)
		check_eq([reply.kind, reply.offer], [sample[3], sample[4]], "%s 要求 %d%%" % [sample[0], sample[2]])
	for id: String in style:
		check_eq(style[id].vague_strain, 0, "舊條款先問理由不失去耐心")
	var expected: Dictionary[String, Array] = {"mu": [45, 40, 35], "yuan": [45, 45, 40]}
	for id: String in expected:
		for sample: Array in [[84, 0], [80, 1], [75, 2]]:
			var state: RelationshipState = RelationshipState.new()
			for axis: String in People.AXES:
				state.start[axis] = 100 - sample[0] if axis == People.WARINESS else sample[0]
			check_eq(ContractRules.opening(catalog().people, catalog().people.terms["trial"], id, state), expected[id][sample[1]], "%s 評價 %d 的舊開價" % [id, sample[0]])
