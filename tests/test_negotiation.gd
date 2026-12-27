extends TestCase
## 合約談判與分帳的規則：開價、反提案、耐心、破裂與重新接觸、簽約，以及實際收入。

const IDS: Array[String] = ["mu", "yuan"]
const SHARES: Array[int] = [25, 30, 35, 40, 45, 50, 55, 60]
const OK: GameSession.Outcome = GameSession.Outcome.OK

var _content: ContentLoader = ContentLoader.load_all()
var _people: People = _content.catalog.people


## 已試演完，評價剛好讓上限等於 ceiling 的新人。0 為暫時拒絕。
func _session(ceiling: int, id: String = "mu") -> GameSession:
	var session: GameSession = GameSession.new_game(_content.catalog, 42)
	Scout.qualify(session, id)
	_set_ceiling(session, id, ceiling)
	return session


## 六項數值都設成門檻的分數，因此評價就是那個分數。
func _set_ceiling(session: GameSession, id: String, ceiling: int) -> void:
	var state: RelationshipState = session.state.candidates[id].relationship
	for band: People.Band in _people.bands:
		if band.company_share == ceiling:
			state.events.clear()
			for axis: String in People.AXES:
				state.start[axis] = 100 - band.score if axis == People.WARINESS else band.score
	check_eq(session.share_ceiling(id), ceiling, "準備上限")


func _talks(session: GameSession, id: String = "mu") -> ContractTalks:
	return session.state.candidates[id].talks


func _propose(session: GameSession, share: int, id: String = "mu") -> GameSession.Outcome:
	return session.propose(id, share, _talks(session, id).moves.size())


## 說明過培養方向。直接加入事件，不影響數值。
func _explain(session: GameSession, id: String = "mu") -> void:
	var event: RelationshipState.Event = RelationshipState.Event.new()
	event.source = "plan"
	event.approach = "clear_plan"
	session.state.candidates[id].relationship.events.append(event)


func _last(session: GameSession, id: String = "mu") -> ContractTalks.Kind:
	return _talks(session, id).moves[-1].kind


func test_company_and_artist_parts_always_add_up() -> void:
	var expected: Dictionary[int, int] = {25: 1250, 30: 1500, 35: 1750, 40: 2000, 45: 2250, 50: 2500, 55: 2750, 60: 3000}
	for share: int in SHARES:
		check_eq(RevenueShare.company_part(5000, share), expected[share], "打工收入 5000 元，公司 %d%%" % share)
		for gross: int in [0, 1, 3, 7, 99, 101, 4999, 10000, 123457, 999999999]:
			var company: int = RevenueShare.company_part(gross, share)
			check_eq(company + RevenueShare.artist_part(gross, share), gross, "%d 元分 %d%%" % [gross, share])
			check(company * 100 <= gross * share and (company + 1) * 100 > gross * share, "公司的零頭歸藝人")


## 每一種分成都以實際簽約的比例預覽、結算與記帳。租金與課程費用不分帳。
func test_every_share_pays_the_signed_ratio() -> void:
	for id: String in IDS:
		for share: int in SHARES:
			var session: GameSession = GameSession.new_game(_content.catalog, 42)
			check_eq(Scout.sign(session, id, share), OK, "簽約")
			for slot: int in [0, 1, 2]:
				session.set_slot(slot, ["shift", "vocal", "shift"][slot])
			var preview: WeekReport = session.preview(session.state.plan)
			session.commit_week(session.state.plan)
			var ledger: Array = session.state.ledger[1]
			var label: String = "%s %d%%" % [id, share]
			check_eq([ledger[0].income, ledger[0].artist_income], [50 * share, 5000 - 50 * share], "%s 打工" % label)
			check_eq([ledger[1].income, ledger[1].artist_income, ledger[1].expense], [0, 0, 1500], "%s 課程由公司付" % label)
			check_eq([ledger[21].income, ledger[21].artist_income, ledger[21].expense], [0, 0, 8000], "%s 租金由公司付" % label)
			check_eq(session.state.cash, 60000 + 100 * share - 9500, "%s 現金" % label)
			check_eq([preview.cash_end, preview.income], [session.state.cash, 100 * share], "%s 預覽與結算相同" % label)
			check_eq(session.report(1).income, 100 * share, "%s 週報" % label)


## 只有 25% 時，排滿工作仍付不出租金。
func test_only_the_lowest_share_cannot_cover_rent() -> void:
	for share: int in SHARES:
		check_eq(ContractRules.best_weekly_income(_content.catalog, share), 300 * share, "%d%% 一週最多" % share)
		check_eq(ContractRules.cannot_cover_rent(_content.catalog, share), share == 25, "%d%% 的風險" % share)


func test_opening_leaves_room_and_follows_personality() -> void:
	for id: String in IDS:
		for ceiling: int in SHARES:
			var session: GameSession = _session(ceiling, id)
			check_eq(session.open_talks(id), OK, "開始談")
			var talks: ContractTalks = _talks(session, id)
			# 評價剛好在門檻上，屬於這一級的最下段。
			check_eq(talks.opening(), maxi(25, ceiling - _people.persons[id].talk_style.gaps[-1]), "%s 上限 %d%% 的開價" % [id, ceiling])
			check(ceiling == 25 or talks.opening() < ceiling, "留有談判空間")
			check_eq([talks.offer(), session.counters_left(id), talks.rounds()], [talks.opening(), 3, 1], "剛開始的狀態")
	# 同一級的上、中、下段。75 到 84 為一級，95 到 100 為最高一級。
	var expected: Dictionary[String, Array] = {"mu": [45, 40, 35], "yuan": [45, 45, 40]}
	for id: String in IDS:
		for sample: Array in [[84, 0], [81, 0], [80, 1], [78, 1], [77, 2], [75, 2]]:
			check_eq(_opening_at(id, sample[0]), expected[id][sample[1]], "%s 評價 %d" % [id, sample[0]])
		check_eq([_opening_at(id, 100), _opening_at(id, 95)], [55, 60 - _people.persons[id].talk_style.gaps[-1]], "%s 最高一級" % id)
	# 信任或尊重太低時，一律開得最保守。
	for sample: Array in [["mu", "trust"], ["yuan", "respect"]]:
		var state: RelationshipState = _relationship_at(100)
		state.start[sample[1]] = 39
		state.start["preference"] = 100
		var share: int = RelationshipRules.share_ceiling(_people, RelationshipRules.score(_people, state))
		check_eq(ContractRules.opening(_people, sample[0], state), share - _people.persons[sample[0]].talk_style.gaps[-1], "%s 的 %s 不到 40" % sample)


func _relationship_at(score: int) -> RelationshipState:
	var state: RelationshipState = RelationshipState.new()
	for axis: String in People.AXES:
		state.start[axis] = 100 - score if axis == People.WARINESS else score
	return state


func _opening_at(id: String, score: int) -> int:
	return ContractRules.opening(_people, id, _relationship_at(score))


## 看到開價推不出上限：同樣的開價，在真實劇情中會對應到兩種以上的上限。
func test_the_opening_does_not_reveal_the_ceiling() -> void:
	for id: String in IDS:
		var ceilings: Dictionary[int, Dictionary] = {}
		for score: int in range(20, 101):
			var opening: int = _opening_at(id, score)
			ceilings.get_or_add(opening, {})[RelationshipRules.share_ceiling(_people, score)] = true
		for opening: int in ceilings:
			if opening < 55:
				check(ceilings[opening].size() > 1, "%s 開價 %d%% 只可能是上限 %s" % [id, opening, ceilings[opening].keys()])
		var rng: SeededRng = SeededRng.new(5)
		var seen: Dictionary[int, bool] = {}
		for route: int in 60:
			var journey: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.at_random(rng)).run(route % 2 == 0)
			if journey.session.open_talks(id) == OK and journey.talks().opening() > 25:
				seen[journey.session.share_ceiling(id) - journey.talks().opening()] = true
		check(seen.size() > 1, "%s 真實劇情中的差距有 %s" % [id, seen.keys()])


## 逐一核對每一種回應。上限 45%、開價 30%。
func test_every_kind_of_reply() -> void:
	var samples: Array[Array] = [
		# 說明過規劃、要求、回應、之後的條件、剩餘次數
		[false, 35, ContractTalks.Kind.ACCEPTED, 35, 2], [false, 40, ContractTalks.Kind.ASKED_WHY, 35, 2], [false, 45, ContractTalks.Kind.ASKED_WHY, 35, 2],
		[true, 40, ContractTalks.Kind.ACCEPTED, 40, 2], [true, 45, ContractTalks.Kind.ACCEPTED, 45, 2],
		[true, 50, ContractTalks.Kind.COUNTERED, 35, 2], [true, 55, ContractTalks.Kind.STRAINED, 30, 2], [true, 60, ContractTalks.Kind.STRAINED, 30, 2],
		[true, 25, ContractTalks.Kind.CONCEDED, 25, 3],
	]
	for sample: Array in samples:
		var session: GameSession = _session(45)
		check_eq([session.open_talks("mu"), _talks(session).offer()], [OK, 30], "開價")
		if sample[0]:
			_explain(session)
		check_eq(_propose(session, sample[1]), OK, "提出 %d%%" % sample[1])
		var move: ContractTalks.Move = _talks(session).last_reply()
		check_eq([move.kind, move.asked, move.offer, session.counters_left("mu")], [sample[2], sample[1], sample[3], sample[4]], "提出 %d%%，說明過 %s" % [sample[1], sample[0]])
	var held: GameSession = _session(45)
	_explain(held)
	held.open_talks("mu")
	_propose(held, 45)
	_propose(held, 50)
	check_eq([_last(held), _talks(held).offer()], [ContractTalks.Kind.HELD, 45], "已經到上限，不再往上")


## 「今天已經這樣回應過」只看當天。隔天再問，對方不會說「剛剛」。
func test_repeated_replies_only_count_the_same_day() -> void:
	var again: Story.Condition = _condition(Story.TalksState.SAME_AGAIN)
	var today: Story.Condition = _condition(Story.TalksState.TODAY)
	var session: GameSession = _session(60)
	_explain(session)
	check(not session.meets([today]), "還沒談過")
	session.open_talks("mu")
	session.hear_terms("mu")
	_propose(session, _talks(session).offer() + 5)
	check_eq([_last(session), session.meets([again]), session.meets([today])], [ContractTalks.Kind.ACCEPTED, false, true], "第一次同意")
	_propose(session, _talks(session).offer() + 5)
	check_eq([_last(session), session.meets([again])], [ContractTalks.Kind.ACCEPTED, true], "同一天第二次")
	session.end_day()
	check(not session.meets([today]), "隔天還沒談")
	_propose(session, _talks(session).offer() + 5)
	check_eq([_last(session), session.meets([again]), session.meets([today])], [ContractTalks.Kind.ACCEPTED, false, true], "隔天的第一次")


func _condition(state: Story.TalksState) -> Story.Condition:
	var condition: Story.Condition = Story.Condition.new()
	condition.type = Story.ConditionType.TALKS
	condition.target = "mu"
	condition.talks = state
	condition.expected = true
	return condition


## 曾經不高興之後，如果剛剛才同意、接受讓利或在等理由，談判桌的態度不可警告「不要再加」。
func test_a_warning_never_follows_a_kind_reply() -> void:
	for id: String in IDS:
		var stances: Dictionary[ContractTalks.Kind, String] = {}
		for kind: ContractTalks.Kind in [ContractTalks.Kind.STRAINED, ContractTalks.Kind.HELD, ContractTalks.Kind.CONCEDED, ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.ASKED_WHY]:
			var session: GameSession = _session(50, id)
			_explain(session, id)
			session.open_talks(id)
			session.hear_terms(id)
			var talks: ContractTalks = _talks(session, id)
			var offer: int = talks.offer()
			talks.moves.append(ContractTalks.Move.new(session.state.prep_day, ContractTalks.Kind.STRAINED, offer, 60))
			if kind != ContractTalks.Kind.STRAINED:
				talks.moves.append(ContractTalks.Move.new(session.state.prep_day, kind, offer, offer))
			stances[kind] = _content.story.stance_of(session, id)
		for kind: ContractTalks.Kind in [ContractTalks.Kind.CONCEDED, ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.ASKED_WHY]:
			check(stances[kind] != stances[ContractTalks.Kind.STRAINED], "%s 在 %s 之後仍說「%s」" % [id, ContractTalks.KIND_IDS[kind], stances[kind]])


## 折衷的幅度與忍受的程度依人而不同。
func test_the_two_people_negotiate_differently() -> void:
	var results: Dictionary[String, Array] = {}
	for id: String in IDS:
		var session: GameSession = _session(50, id)
		session.open_talks(id)
		_explain(session, id)
		_talks(session, id).moves[-1].offer = 35
		_propose(session, 55, id)
		var meet: int = _talks(session, id).offer()
		_propose(session, 60, id)
		results[id] = [meet, _last(session, id)]
	check_eq(results["mu"], [40, ContractTalks.Kind.BROKE], "江沐禾讓得少，也比較快受不了")
	check_eq(results["yuan"], [45, ContractTalks.Kind.COUNTERED], "許知遠讓得多，談錢比較不傷感情")


func test_three_counters_and_no_more() -> void:
	for id: String in IDS:
		var session: GameSession = _session(60, id)
		session.open_talks(id)
		var opening: int = _talks(session, id).offer()
		for step: int in 3:
			if opening + 5 * (step + 1) <= 60:
				check_eq(_propose(session, opening + 5 * (step + 1), id), OK, "第 %d 次" % (step + 1))
			else:
				session.state.candidates[id].talks.moves.append(ContractTalks.Move.new(1, ContractTalks.Kind.HELD, 60, 60))
			check_eq(session.counters_left(id), 2 - step, "剩餘次數")
		var before: int = _talks(session, id).moves.size()
		_talks(session, id).moves[-1].offer = 50
		check_eq([_propose(session, 55, id), _talks(session, id).moves.size()], [GameSession.Outcome.NO_COUNTERS, before], "第 4 次不接受，也不留下紀錄")
		check_eq(_propose(session, 45, id), OK, "用完之後仍可讓利")
		check_eq(_propose(session, 50, id), GameSession.Outcome.NO_COUNTERS, "讓利之後不能再要回來")
		check_eq(session.sign_artist(id, 45), OK, "仍可簽約")


## 離開、暫緩、結束、換日與存讀檔，都不會讓次數或條件改變。
func test_nothing_restores_used_counters() -> void:
	var session: GameSession = _session(45)
	_explain(session)
	session.open_talks("mu")
	session.hear_terms("mu")
	_propose(session, 45)
	_propose(session, 50)
	var expected: Array = [45, 1]
	for round_index: int in 6:
		check_eq(session.end_talks("mu"), OK, "結束談判")
		check_eq(session.open_talks("mu"), GameSession.Outcome.TOO_SOON, "當天不能再談")
		check_eq([_propose(session, 40), session.sign_artist("mu", 45)], [GameSession.Outcome.TALKS_CLOSED, GameSession.Outcome.TALKS_CLOSED], "結束後不能提案或簽約")
		session.end_day()
		session.visit("mu")
		session = SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 0, ""))), _content.catalog).session
		check_eq(session.open_talks("mu"), OK, "隔天可以重談")
		check_eq(_last(session), ContractTalks.Kind.REOPENED, "接著上次")
		check_eq([_talks(session).offer(), session.counters_left("mu")], expected, "第 %d 次重談" % (round_index + 1))
		var size: int = _talks(session).moves.size()
		session.open_talks("mu")
		session.hear_terms("mu")
		check_eq(_talks(session).moves.size(), size, "反覆坐下來沒有任何效果")


## 一再要求過高會失去耐心。破裂有代價，但隔天仍可重新接觸，只多一次機會。
func test_breaking_talks_costs_trust_and_gives_one_chance() -> void:
	for id: String in IDS:
		var session: GameSession = _session(45, id)
		_explain(session, id)
		session.open_talks(id)
		var before: int = session.contract_score(id)
		for attempt: int in _people.max_counters:
			if _talks(session, id).is_open():
				check_eq(_propose(session, 60, id), OK, "要求 60%")
		check_eq(_last(session, id), ContractTalks.Kind.BROKE, "談判破裂")
		check(session.contract_score(id) < before, "%s 關係變差" % id)
		check_eq(session.counters_left(id), 0, "破裂後沒有次數")
		check_eq(session.open_talks(id), GameSession.Outcome.TOO_SOON, "當天不能再談")
		session.end_day()
		check_eq([session.open_talks(id), session.counters_left(id)], [OK, 1], "隔天多一次機會")
		check(_talks(session, id).offer() <= session.share_ceiling(id), "條件不超過現在的上限")
		_propose(session, 60, id)
		check_eq([_talks(session, id).is_open(), session.counters_left(id)], [true, 0], "用掉之後不會再破裂")
		for again: int in 4:
			session.end_talks(id)
			session.end_day()
			session.open_talks(id)
			check_eq(session.counters_left(id), 0, "結束再重談不會再給次數")
		check_eq(session.sign_artist(id, _talks(session, id).offer()), OK, "仍然可以成交")


## 結算與存檔前會先複製狀態。複製之後各自談判，互不影響。
func test_a_copied_state_keeps_its_own_talks() -> void:
	var session: GameSession = _session(45)
	session.open_talks("mu")
	var copy: ContractTalks = session.state.copy().candidates["mu"].talks
	check_eq([copy.offer(), copy.basis, copy.moves.size()], [_talks(session).offer(), _talks(session).basis, 1], "內容相同")
	session.hear_terms("mu")
	check_eq([copy.moves.size(), _talks(session).moves.size()], [1, 2], "原本的繼續談，複本不變")


## 同一輪破裂再多次，也只多一次機會。目前的耐心不會破裂第二次，日後調整數值時仍要成立。
func test_breaking_twice_still_gives_only_one_chance() -> void:
	var talks: ContractTalks = ContractTalks.new()
	var left: Array[int] = []
	for kind: ContractTalks.Kind in [ContractTalks.Kind.OPENED, ContractTalks.Kind.BROKE, ContractTalks.Kind.REOPENED, ContractTalks.Kind.BROKE, ContractTalks.Kind.REOPENED, ContractTalks.Kind.OPENED]:
		talks.moves.append(ContractTalks.Move.new(1, kind, 40, 60 if kind == ContractTalks.Kind.BROKE else 0))
		left.append(ContractRules.counters_left(_people, talks))
	check_eq(left, [3, 0, 1, 0, 0, 3] as Array[int], "每一步之後的剩餘次數")


## 只有在談判以外加深關係，願意接受的分成真的提高，對方才重新開價。每一級最多一次。
func test_only_a_closer_relationship_reopens_the_offer() -> void:
	var session: GameSession = _session(25)
	var rounds: int = 0
	for ceiling: int in SHARES:
		_set_ceiling(session, "mu", ceiling)
		var before: int = _talks(session).offer()
		check_eq(session.open_talks("mu"), OK, "談")
		rounds += 1
		check_eq([_talks(session).rounds(), session.counters_left("mu")], [rounds, 3], "上限 %d%% 時重新開價" % ceiling)
		check(_talks(session).offer() >= before, "不會比已經同意的條件差")
	for ceiling: int in [30, 60, 45, 60]:
		_set_ceiling(session, "mu", ceiling)
		session.open_talks("mu")
		check_eq(_talks(session).rounds(), rounds, "回到以前到過的程度不重新開價")


## 已經談到上限之後才加深關係，新的開價可能比談到的低，這時保留談到的條件。
func test_reopening_keeps_the_better_agreed_offer() -> void:
	for id: String in IDS:
		var session: GameSession = _session(45, id)
		_explain(session, id)
		session.open_talks(id)
		_propose(session, 45, id)
		check_eq(_talks(session, id).offer(), 45, "談到上限")
		_set_ceiling(session, id, 50)
		check(ContractRules.opening(_people, id, session.state.candidates[id].relationship) < 45, "%s 的新開價本來比較低" % id)
		check_eq([session.open_talks(id), _last(session, id), _talks(session, id).offer(), session.counters_left(id)], [OK, ContractTalks.Kind.OPENED, 45, 3], "保留談到的條件")


## 在談判桌上說對話，只提高還能談到的上限。離開再回來不會重新計算次數。
func test_good_answers_at_the_table_do_not_reset_the_talks() -> void:
	for is_at_table: bool in [true, false]:
		var session: GameSession = _session(45)
		session.open_talks("mu")
		_propose(session, 40)
		var step: Story.Step = Story.Step.new()
		step.id = "good_news"
		step.is_at_table = is_at_table
		step.effects.append(_act("listen"))
		for axis: String in People.AXES:
			session.state.candidates["mu"].relationship.start[axis] += -8 if axis == People.WARINESS else 8
		session.read_step(step)
		check_eq(session.share_ceiling("mu"), 50, "上限提高")
		session.open_talks("mu")
		check_eq([_talks(session).rounds(), session.counters_left("mu")], [1, 2] if is_at_table else [2, 3], "在談判桌上 %s" % is_at_table)


func _act(approach: String) -> Story.Effect:
	var effect: Story.Effect = Story.Effect.new()
	effect.type = Story.EffectType.ACT
	effect.artist = "mu"
	effect.approach = approach
	return effect


## 談到一半說錯話，已經同意的條件也會收回。嚴重時不願意簽約，但仍有修復的方法。
func test_hurting_them_lowers_the_offer() -> void:
	var session: GameSession = _session(45)
	session.open_talks("mu")
	_explain(session)
	_propose(session, 45)
	var step: Story.Step = Story.Step.new()
	step.id = "bad_news"
	step.effects.append(_act("company_first"))
	session.read_step(step)
	check_eq([session.share_ceiling("mu"), _last(session), _talks(session).offer()], [40, ContractTalks.Kind.LOWERED, 35], "收回到比現在的上限再低一點，不會說出上限")
	check_eq([session.sign_artist("mu", 45), session.counters_left("mu")], [GameSession.Outcome.INVALID_SHARE, 2], "不能再以原本的條件簽約，次數不變")
	_set_ceiling(session, "mu", 0)
	check_eq([_propose(session, 45), session.sign_artist("mu", 35), session.open_talks("mu")], [GameSession.Outcome.REFUSED, GameSession.Outcome.REFUSED, GameSession.Outcome.REFUSED], "暫時不願意簽約")
	_set_ceiling(session, "mu", 25)
	check_eq([session.open_talks("mu"), _talks(session).offer(), session.sign_artist("mu", 25)], [OK, 25, OK], "修復之後接著談")


## 暫時拒絕期間拿出誠意而恢復時，不能拿著以前的條件直接簽約。
func test_recovering_does_not_restore_the_old_offer() -> void:
	var session: GameSession = _session(35)
	_explain(session)
	session.open_talks("mu")
	_propose(session, 35)
	_set_ceiling(session, "mu", 0)
	for axis: String in People.AXES:
		session.state.candidates["mu"].relationship.start[axis] = 85 if axis == People.WARINESS else 15
	var effect: Story.Effect = Story.Effect.new()
	effect.type = Story.EffectType.START_OVER
	effect.artist = "mu"
	session._apply([effect], "node")
	check_eq(session.share_ceiling("mu"), 25, "恢復到願意談")
	check_eq([session.sign_artist("mu", 35), _talks(session).offer()], [GameSession.Outcome.INVALID_SHARE, 25], "以前的條件已經收回")


## 任意操作之後，每一項保證都成立。
func test_random_play_never_breaks_the_rules() -> void:
	var rng: SeededRng = SeededRng.new(3)
	for route: int in 300:
		var id: String = IDS[route % 2]
		var session: GameSession = _session(SHARES[rng.roll(0, 7)], id)
		if rng.roll(0, 1):
			_explain(session, id)
		var spent: int = 0
		var given: int = 0
		for step: int in 40:
			var talks: ContractTalks = _talks(session, id)
			var left: int = session.counters_left(id)
			var rounds: int = talks.rounds()
			match rng.roll(0, 6):
				0:
					session.open_talks(id)
				1:
					session.end_talks(id)
				2:
					session.end_day()
				3:
					var step_data: Story.Step = Story.Step.new()
					step_data.id = "step_%d" % step
					step_data.effects.append(_act(["listen", "company_first", "care", "push_sign"][rng.roll(0, 3)]))
					step_data.effects[0].artist = id
					step_data.is_at_table = rng.roll(0, 1) == 1
					session.read_step(step_data)
				_:
					var share: int = rng.roll(4, 13) * 5
					var outcome: GameSession.Outcome = _propose(session, share, id)
					check(outcome != OK or share in SHARES, "只接受合法分成")
			var now: int = session.counters_left(id)
			spent += maxi(0, left - now) if talks.rounds() == rounds else 0
			given += 3 * (talks.rounds() - rounds)
			check(now >= 0 and now <= 3, "次數在範圍內")
			if talks.is_open() and not session.is_refused(id):
				check(talks.offer() <= session.share_ceiling(id) and talks.offer() in SHARES, "同意的條件不超過上限")
		check(_talks(session, id).rounds() <= SHARES.size(), "最多重新開價八次")
		check(spent <= given + _talks(session, id).rounds(), "每次開價最多三次，加上破裂後的一次")


func test_stale_or_repeated_commands_do_nothing() -> void:
	var session: GameSession = _session(45)
	var saved: Array[int] = [0]
	session.explored.connect(func() -> void: saved[0] += 1)
	session.open_talks("mu")
	_explain(session)
	var turn: int = _talks(session).moves.size()
	check_eq(session.propose("mu", 45, turn), OK, "第一次")
	for press: int in 3:
		check_eq(session.propose("mu", 50, turn), GameSession.Outcome.STALE_TALKS, "連點不會重複提案")
	check_eq([_talks(session).moves.size(), session.counters_left("mu"), saved[0]], [turn + 1, 2, 2], "只記錄一次，每一步都通知存檔")
	for share: int in [0, 20, 37, 65, 100, -5, 45]:
		check_eq(_propose(session, share), GameSession.Outcome.INVALID_SHARE, "不接受 %d%%" % share)
	check_eq([session.sign_artist("mu", 40), session.sign_artist("mu", 60)], [GameSession.Outcome.INVALID_SHARE, GameSession.Outcome.INVALID_SHARE], "只能以談妥的條件簽約")
	check_eq(session.sign_artist("mu", 45), OK, "簽約")
	check_eq([session.sign_artist("mu", 45), session.open_talks("mu"), session.open_talks("yuan"), _propose(session, 40), session.end_talks("mu")],
		[GameSession.Outcome.WRONG_PHASE, GameSession.Outcome.WRONG_PHASE, GameSession.Outcome.WRONG_PHASE, GameSession.Outcome.WRONG_PHASE, GameSession.Outcome.WRONG_PHASE], "簽約後全部停止")


## 對方口中的分成與目前的條件一致，說的「我」是藝人那一份。
func test_spoken_shares_match_the_offer() -> void:
	var session: GameSession = _session(45)
	_explain(session)
	session.open_talks("mu")
	_propose(session, 45)
	_propose(session, 60)
	check_eq(SpokenText.fill("公司{offer}，我{theirs}。你要{asked}。", session, "mu"), "公司四成五，我五成五。你要六成。", "口語的分成")
	for share: int in SHARES:
		check(SpokenText.SHARES.has(share) and SpokenText.SHARES.has(100 - share), "%d%% 有口語的說法" % share)


func test_talks_need_an_audition() -> void:
	var session: GameSession = GameSession.new_game(_content.catalog, 42)
	check_eq([session.open_talks("mu"), session.open_talks("nobody"), _propose(session, 40), session.end_talks("mu"), session.propose("nobody", 40, 0), session.end_talks("nobody")],
		[GameSession.Outcome.NOT_AUDITIONED, GameSession.Outcome.UNKNOWN_ARTIST, GameSession.Outcome.TALKS_CLOSED, GameSession.Outcome.TALKS_CLOSED, GameSession.Outcome.UNKNOWN_ARTIST, GameSession.Outcome.TALKS_CLOSED], "還沒試演")
	check_eq(session.sign_artist("mu", 25), GameSession.Outcome.NOT_AUDITIONED, "還沒試演不能簽約")
	Scout.qualify(session, "mu")
	check_eq(session.sign_artist("mu", 25), GameSession.Outcome.TALKS_CLOSED, "沒有談過不能簽約")


## 合約記下分成、日期與答應過的事，簽約後不受關係變化影響。
func test_the_contract_records_what_was_agreed() -> void:
	var session: GameSession = _session(50, "yuan")
	for approach: String in ["fair_chance", "listen", "offer_credit", "fair_chance"]:
		RelationshipRules.act(_people, "yuan", session.state.candidates["yuan"].relationship, approach, "node_%d" % session.state.candidates["yuan"].relationship.events.size())
	session.end_day()
	check_eq(Scout.deal(session, "yuan"), OK, "簽約")
	var contract: Contract = session.state.artist.contract
	check_eq([contract.company_share + contract.artist_share(), contract.signed_day, contract.promises], [100, 2, ["fair_chance", "offer_credit"] as Array[String]], "合約內容")
	check_eq(session.state.copy().artist.contract.company_share, contract.company_share, "複製狀態")


## 兩位新人的八種分成，都有由真實劇情談成的路線，而且實際收入正確。
func test_all_eight_shares_can_really_be_signed() -> void:
	for id: String in IDS:
		var deals: Dictionary[int, Playthrough] = Playthrough.deals(_content.story, _content.catalog, id)
		for share: int in SHARES:
			if not deals.has(share):
				check(false, "%s 沒有談成 %d%% 的路線" % [id, share])
				continue
			var session: GameSession = deals[share].session
			check_eq(session.state.artist.contract.company_share, share, "%s 的合約" % id)
			session.set_slot(0, "shift")
			session.commit_week(session.state.plan)
			check_eq([session.state.ledger[1][0].income, session.state.ledger[1][0].artist_income], [50 * share, 5000 - 50 * share], "%s %d%% 的收入" % [id, share])
