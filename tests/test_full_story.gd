extends TestCase
## 正式劇本的內容測試：兩位新人都能以不同方式從頭玩到簽約，且記得玩家做過的事。

const IDS: Array[String] = ["mu", "yuan"]
## 只有取得足夠信任才會看到的隱藏故事。
const HIDDEN: Dictionary[String, Array] = {"mu": ["mu_offer", "mu_studio", "mu_stop"], "yuan": ["yuan_program", "yuan_matinee"]}
const CONFLICT: Dictionary[String, String] = {"mu": "mu_rumor", "yuan": "yuan_order"}
const RANDOM_ROUTES: int = 120

var _content: ContentLoader = ContentLoader.load_all()


func _play(id: String, policy: Callable, watch: bool = true, gap: int = 1) -> Playthrough:
	return Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, policy).run(watch, gap)


func _scene_ids(journey: Playthrough) -> Array:
	return journey.chapters.map(func(chapter: Playthrough.Chapter) -> String: return chapter.scene)


func _all_steps() -> Array[Story.Step]:
	var result: Array[Story.Step] = []
	for scene: Story.Scene in _content.story.scenes.values():
		result.append_array(scene.steps)
	return result


## 依題目指定答案，沒有指定時選第一個。
func _answers(picks: Dictionary) -> Callable:
	return func(journey: Playthrough, options: Array[Story.Option]) -> Story.Option:
		var step: Story.Step = journey.chapters[-1].lines[-1]
		for option: Story.Option in options:
			if option.id == picks.get(step.id, ""):
				return option
		return options[0]


func test_the_content_meets_the_agreed_size() -> void:
	for id: String in IDS:
		var scenes: Array = _content.story.scenes.values().filter(func(scene: Story.Scene) -> bool: return scene.artist == id)
		var nodes: int = 0
		var questions: int = 0
		for scene: Story.Scene in scenes:
			nodes += scene.steps.size()
			for step: Story.Step in scene.steps:
				if step.options.any(func(option: Story.Option) -> bool: return not option.effects.is_empty()):
					questions += 1
		check(nodes >= 200, "%s 有 %d 個節點" % [id, nodes])
		check(questions >= 15, "%s 有 %d 個有影響的選擇" % [id, questions])
		check(scenes.filter(func(scene: Story.Scene) -> bool: return scene.is_daily).size() >= 4, "%s 至少三次不同的再訪" % id)


func test_careful_careless_and_mixed_players_get_different_relationships() -> void:
	for id: String in IDS:
		var best: Playthrough = _play(id, Playthrough.by_score(1))
		var worst: Playthrough = _play(id, Playthrough.by_score(-1))
		check(best.session.share_ceiling(id) >= 80, "%s 用心相處可談到 %d%%" % [id, best.session.share_ceiling(id)])
		check_eq(worst.session.share_ceiling(id), 0, "%s 一再冒犯時不願意簽約" % id)
		check(best.session.can_sign(id), "%s 走得到簽約" % id)
		for scene: String in HIDDEN[id]:
			check(scene in _scene_ids(best), "%s 高信任看得到" % scene)
			check(not scene in _scene_ids(worst), "%s 低信任看不到" % scene)
		var rng: SeededRng = SeededRng.new(11)
		var shares: Dictionary[int, int] = {}
		for route: int in RANDOM_ROUTES:
			var share: int = _play(id, Playthrough.at_random(rng), rng.roll(0, 1) == 1, rng.roll(1, 4)).session.share_ceiling(id)
			shares[share] = shares.get(share, 0) + 1
		var middle: int = shares.get(60, 0) + shares.get(65, 0) + shares.get(70, 0)
		check(middle * 2 > RANDOM_ROUTES, "%s 隨意相處多半落在中間：%s" % [id, shares])
		check(shares.size() >= 5, "%s 結果有層次：%s" % [id, shares])


func test_every_route_has_a_conflict_and_at_least_three_revisits() -> void:
	for id: String in IDS:
		var rng: SeededRng = SeededRng.new(3)
		for route: int in 40:
			var journey: Playthrough = _play(id, Playthrough.at_random(rng))
			var days: Dictionary[int, String] = {}
			for chapter: Playthrough.Chapter in journey.chapters:
				if _content.story.scenes[chapter.scene].is_daily:
					check(not days.has(chapter.day), "%s 第 %d 天同時有 %s 與 %s" % [id, chapter.day, days.get(chapter.day), chapter.scene])
					days[chapter.day] = chapter.scene
			check(days.size() >= 4, "%s 只有 %d 段" % [id, days.size()])
			check(CONFLICT[id] in _scene_ids(journey), "%s 發生過衝突" % id)


## 得罪之後道歉，關係會回升，但是補不回全部。不道歉則不會自己變好。
func test_apologising_repairs_part_of_the_damage() -> void:
	var rude: Dictionary[String, Dictionary] = {
		"mu": {"mu_again_ask": "scout", "mu_again_family_ask": "push"},
		"yuan": {"yuan_first_ask": "hard", "yuan_again_family_ask": "push", "yuan_again_turn": "family"},
	}
	var sorry: Dictionary[String, Dictionary] = {
		"mu": {"mu_repair_ask": "sorry", "mu_repair_again_open": "sorry"},
		"yuan": {"yuan_repair_ask": "talk", "yuan_repair_sit_ask": "sorry", "yuan_repair_again_open": "sorry"},
	}
	for id: String in IDS:
		var journey: Playthrough = _play(id, _answers(rude[id].merged(sorry[id])))
		var repairs: Array = _scene_ids(journey).filter(func(scene: String) -> bool: return scene.contains("repair"))
		check(not repairs.is_empty(), "%s 有修復劇情" % id)
		check(journey.relationship().events.any(func(event: RelationshipState.Event) -> bool: return event.approach == "apologize"), "%s 道過歉" % id)
		check(journey.session.can_sign(id), "%s 修復後仍可談簽約" % id)


## 願意看合約不代表願意簽。評價不到 20 時，任何入口都簽不了，由對方親口拒絕。
func test_a_refused_contract_cannot_be_signed() -> void:
	for id: String in IDS:
		var journey: Playthrough = _play(id, Playthrough.by_score(-1))
		var session: GameSession = journey.session
		check(session.can_sign(id) and session.is_refused(id), "%s 肯看合約，但評價 %d 太低" % [id, journey.score()])
		check_eq(Scout.deal(session, id), GameSession.Outcome.REFUSED, "%s 不能簽約" % id)
		check(session.state.artist == null and session.state.phase == GameState.Phase.SCOUTING, "%s 仍在準備期" % id)
		journey.play(Story.REFUSE)
		check(not journey.chapters[-1].lines.is_empty(), "%s 說明拒絕" % id)
		check_eq(session.contract_score(id), journey.score(), "被拒絕不影響關係")


## 兩位都冒犯到底，仍然能在幾天內回到願意談的程度，但只回到最低的分成。
func test_even_the_worst_relationship_can_start_over() -> void:
	var session: GameSession = GameSession.new_game(_content.catalog, 1)
	var journeys: Array[Playthrough] = []
	for id: String in IDS:
		journeys.append(Playthrough.new(_content.story, session, id, Playthrough.by_score(-1)).run())
	for journey: Playthrough in journeys:
		var id: String = journey.artist_id
		check(session.is_refused(id), "%s 冒犯到底會被拒絕" % id)
		var days: int = journey.start_over()
		check(days >= 1 and days <= 4, "%s 用了 %d 天" % [id, days])
		check_eq(session.share_ceiling(id), 50, "%s 只回到最低的分成" % id)
	check_eq(Scout.deal(session, "yuan"), GameSession.Outcome.OK, "可以簽約")


## 關係在每個可能的低點都回得來，包含所有項目都見底。
func test_no_relationship_is_beyond_repair() -> void:
	for id: String in IDS:
		var rng: SeededRng = SeededRng.new(4)
		for route: int in 60:
			var careless: Callable = func(journey: Playthrough, options: Array[Story.Option]) -> Story.Option:
				return (Playthrough.by_score(-1) if rng.roll(1, 10) <= 8 else Playthrough.at_random(rng)).call(journey, options)
			var journey: Playthrough = _play(id, careless, rng.roll(0, 1) == 1)
			check(journey.start_over() >= 0, "%s 第 %d 條路線" % [id, route])
		var bottom: Playthrough = _play(id, Playthrough.by_score(-1))
		for axis: String in People.AXES:
			bottom.relationship().start[axis] = 100 if axis == People.WARINESS else 0
		bottom.relationship().events.clear()
		check_eq(bottom.score(), 0, "全部見底")
		check(bottom.start_over() in [3, 4], "%s 由 0 分回來" % id)


## 每天的回應不同，沒談過合約就不會提到合約，被拒絕過也不會像第一次看到合約。
func test_starting_over_and_refusals_match_what_happened() -> void:
	for id: String in IDS:
		for refused_before: bool in [false, true]:
			var journey: Playthrough = _play(id, Playthrough.by_score(-1))
			if refused_before:
				journey.play(Story.REFUSE)
			else:
				# 沒有談過簽約。
				for node: String in journey.session.state.story.read.keys():
					if node.begins_with("%s_pitch" % id) or node.begins_with("%s_invite" % id):
						journey.session.state.story.read.erase(node)
			var days: Array[Array] = []
			while journey.session.is_refused(id) and days.size() < 5:
				journey.start_over(1)
				days.append(journey.chapters[-1].texts)
			check(not journey.session.is_refused(id), "%s 願意談了" % id)
			check(days[0] != days[1] and days[1] != days[2], "%s 每天都不同" % id)
			for texts: Array in days:
				check(texts.size() >= 6, "%s 每天都有回應 %s" % [id, texts])
			var mentions: bool = days[-1].any(func(text: String) -> bool: return text.contains("合約"))
			check_eq(mentions, refused_before, "%s 談過合約才會提到" % id)
			journey.play(Story.INVITE)
			check_eq("%s_invite_remember" % id in journey.seen(), refused_before, "%s 記得看過" % id)


## 被拒絕的新人成為對手之後，筆記不再暗示還有機會簽約。
func test_impressions_of_a_rival_offer_no_false_hope() -> void:
	for id: String in IDS:
		var journey: Playthrough = _play(id, Playthrough.by_score(-1))
		journey.start_over(1)
		check(journey.session.is_refused(id), "%s 仍被拒絕" % id)
		var hopeful: String = _content.story.impression_of(journey.session, id)
		Scout.sign(journey.session, "yuan" if id == "mu" else "mu")
		check(journey.session.is_rival(id), "%s 成為對手" % id)
		check(_content.story.impression_of(journey.session, id) != hopeful, "%s 的印象「%s」不再出現" % [id, hopeful])


## 同樣的問題與回答，冷淡、普通與熟悉三種關係說出來的話明顯不同。
func test_three_levels_of_closeness_sound_different() -> void:
	for id: String in IDS:
		var seen: Array[Array] = []
		for level: int in [30, 55, 90]:
			var session: GameSession = GameSession.new_game(_content.catalog, 1)
			Scout.qualify(session, id)
			for axis: String in People.AXES:
				session.state.candidates[id].relationship.start[axis] = 100 - level if axis == People.WARINESS else level
			var journey: Playthrough = Playthrough.new(_content.story, session, id, func(_player: Playthrough, options: Array[Story.Option]) -> Story.Option: return options[0])
			journey.sit_down()
			journey.play(Story.CONCERN)
			journey.play(Story.DIRECTION)
			seen.append(journey.seen())
		for pair: Array in [[0, 1], [1, 2], [0, 2]]:
			var shared: int = seen[pair[0]].filter(func(node: String) -> bool: return node in seen[pair[1]]).size()
			check(shared * 100 <= seen[pair[1]].size() * 75, "%s 第 %d 與第 %d 級相同 %d／%d 句" % [id, pair[0], pair[1], shared, seen[pair[1]].size()])


## 第一次還價時，對方不會說得像已經問過好幾次。
func test_first_replies_do_not_mention_earlier_ones() -> void:
	for id: String in IDS:
		for level: int in [30, 55, 70, 90]:
			for asked: int in [45, 50, 55, 60]:
				var session: GameSession = GameSession.new_game(_content.catalog, 1)
				Scout.qualify(session, id)
				for axis: String in People.AXES:
					session.state.candidates[id].relationship.start[axis] = 100 - level if axis == People.WARINESS else level
				var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1))
				journey.sit_down()
				if journey.propose(asked) != GameSession.Outcome.OK:
					continue
				var spoken: String = "".join(journey.chapters[-1].texts)
				for word: String in ["一直往", "一直在加", "每次都", "問過", "高過", "同一個笑話", "再重來"]:
					check(not spoken.contains(word), "%s 第一次要求 %d%% 就說「%s」：%s" % [id, asked, word, spoken])


## 誠意每天只算一次，而且只在被拒絕時有用。單純拜訪、換日或中途離開都不會增加任何數值。
func test_starting_over_cannot_be_farmed() -> void:
	for id: String in IDS:
		var journey: Playthrough = _play(id, Playthrough.by_score(-1))
		var session: GameSession = journey.session
		var before: int = journey.score()
		for day: int in 20:
			session.end_day()
			session.visit(id)
			journey.play(Story.OBSERVE)
			journey.play(Story.INVITE)
			journey.play(Story.REFUSE)
		check_eq(journey.score(), before, "%s 只拜訪不會加分" % id)
		journey.policy = func(_journey: Playthrough, options: Array[Story.Option]) -> Story.Option: return options[-1]
		journey.play(Story.TALK)
		check_eq(journey.score(), before, "%s 選擇先離開沒有效果" % id)
		journey.policy = Playthrough.by_score(1)
		journey.play(Story.TALK)
		var once: int = journey.score()
		check(once > before, "%s 同一天可以改變主意" % id)
		for again: int in 5:
			journey.play(Story.TALK)
		check_eq(journey.score(), once, "%s 每天只算一次" % id)
		journey.start_over()
		var accepted: int = journey.score()
		check(accepted >= 20 and accepted < 30, "%s 回到 %d 分" % [id, accepted])
		for day: int in 20:
			session.end_day()
			session.visit(id)
			check(not _content.story.has_news(session, id), "%s 不再出現" % id)
			journey.play(Story.TALK)
		check_eq(journey.score(), accepted, "%s 願意談之後不再增加" % id)


## 對方提問時說了讓人失望的話，關係一定變差。說得好則不會，因此台詞與結果一致。
func test_disappointing_answers_have_a_price() -> void:
	var bad: Dictionary[String, String] = {"mu_yes_top_ask": "own", "mu_yes_high_ask": "fast", "yuan_yes_top_ask": "money", "yuan_yes_high_ask": "look"}
	for scene: Story.Scene in _content.story.scenes.values():
		for step: Story.Step in scene.steps:
			if not bad.has(step.id):
				continue
			for option: Story.Option in step.options:
				var journey: Playthrough = _play(scene.artist, Playthrough.by_score(1))
				var before: int = journey.score()
				journey.session._apply(option.effects, "answer")
				if option.id == bad[step.id]:
					check(journey.score() < before, "%s 選 %s：%d → %d" % [step.id, option.id, before, journey.score()])
				else:
					check(journey.score() >= before, "%s 選 %s：%d → %d" % [step.id, option.id, before, journey.score()])


## 八種分成上限都有實際走得到的路線。
func test_every_share_ceiling_is_reachable() -> void:
	for id: String in IDS:
		var found: Dictionary[int, bool] = {}
		var policies: Array[Callable] = [Playthrough.by_score(1), Playthrough.in_the_middle()]
		var rng: SeededRng = SeededRng.new(1)
		for route: int in 200:
			found[_play(id, policies[route] if route < policies.size() else Playthrough.at_random(rng), route % 2 == 0).session.share_ceiling(id)] = true
		for share: int in range(50, 90, 5):
			check(found.has(share), "%s 沒有走到 %d%% 的路線" % [id, share])


## 一位玩家的情報與事件，不會因為等待或反覆拜訪而增加。
func test_waiting_and_repeating_gains_nothing() -> void:
	for id: String in IDS:
		var journey: Playthrough = _play(id, Playthrough.by_score(1))
		var before: Array = [journey.score(), journey.relationship().events.size(), journey.session.state.candidates[id].facts.keys()]
		for day: int in 20:
			journey.session.end_day()
			journey.session.visit(id)
			for action: String in [Story.TALK, Story.OBSERVE, Story.AUDITION, Story.INVITE]:
				journey.play(action)
		check_eq([journey.score(), journey.relationship().events.size(), journey.session.state.candidates[id].facts.keys()], before, "%s 不會改變" % id)


## 三十多種情境合起來，每一句台詞都走得到。
func test_every_line_can_be_reached() -> void:
	var seen: Dictionary[String, bool] = {}
	var rng: SeededRng = SeededRng.new(7)
	# 用心相處，但沒有影響的問題隨便選，才走得到高信任之後的各種試演題目。
	var careful: Callable = func(journey: Playthrough, options: Array[Story.Option]) -> Story.Option:
		var matters: bool = options.any(func(option: Story.Option) -> bool: return not option.effects.is_empty())
		return (Playthrough.by_score(1) if matters else Playthrough.at_random(rng)).call(journey, options)
	for id: String in IDS:
		var other: String = "yuan" if id == "mu" else "mu"
		for route: int in 400:
			# 全部走到之後，再多走也不會改變結果。
			if route % 20 == 0 and _missing(seen, id).is_empty():
				break
			var session: GameSession = GameSession.new_game(_content.catalog, 1)
			var policy: Callable = careful if route < 40 else Playthrough.at_random(rng)
			# 有時先認識另一位，有時早早試演、婉拒簽約，有時故事聊完才試演。
			var stranger: Playthrough = Playthrough.new(_content.story, session, other, policy)
			if route % 4 == 0:
				stranger.run()
			elif route % 2:
				stranger.play(Story.MEET)
			var journey: Playthrough = Playthrough.new(_content.story, session, id, policy)
			if route % 3 == 0:
				journey.play(Story.MEET)
				if route % 2:
					journey.play(Story.OBSERVE)
				journey.play(Story.TALK)
			if route % 3 == 0 and route % 5 == 0:
				# 很早就談簽約，之後才慢慢認識。
				for action: String in [Story.TALK, Story.AUDITION, Story.INVITE, Story.OBSERVE]:
					session.end_day()
					journey.play(action)
			if route % 3 == 0:
				for day: int in 12:
					session.end_day()
					journey.play(Story.TALK)
					journey.play(Story.TALK)
			journey.run(route % 5 != 0, 1 if route % 4 else 8)
			journey.play(Story.INVITE)
			if session.can_sign(id) and session.is_refused(id):
				journey.play(Story.REFUSE)
			elif session.can_sign(id):
				Scout.deal(session, id)
				for action: String in [Story.SIGNED, Story.TALK]:
					journey.play(action)
				stranger.play(Story.TALK)
				stranger.play(Story.TALK)
			for played: Playthrough in [journey, stranger]:
				for node: String in played.seen():
					seen[node] = true
		for route: int in 240:
			if route % 20 == 0 and _missing(seen, id).is_empty():
				break
			var talker: Playthrough = _talk_at_random(id, route, rng)
			for node: String in talker.seen():
				seen[node] = true
		# 關係最好時談到 85%，每一種回答都試過。
		for pick: int in 4:
			var close: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.by_score(1)).run()
			close.sit_down()
			close.play(Story.DIRECTION)
			close.policy = func(_player: Playthrough, options: Array[Story.Option]) -> Story.Option: return options[mini(pick, options.size() - 1)]
			close.bargain()
			close.sign()
			for node: String in close.seen():
				seen[node] = true
		# 不熟的時候，每天提高又讓回來，直到次數用完。
		var cold: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.by_score(-1)).run()
		cold.start_over()
		cold.sit_down()
		for day: int in 3:
			cold.propose(55 if cold.session.share_ceiling(id) > 50 else 60)
			cold.propose(50)
			cold.session.end_day()
			if day == 0:
				cold.relationship().start["preference"] += 60
		for node: String in cold.seen():
			seen[node] = true
		# 舊存檔裡還在談的條件，讓利到 25%。
		var old: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.in_the_middle()).run()
		Scout.agree(old.session, id, 35)
		old.propose(30)
		old.propose(25)
		old.session.end_day()
		old.propose(30)
		old.propose(25)
		old.sign()
		for node: String in old.seen():
			seen[node] = true
		# 一路冒犯，每天都談簽約而被拒絕，最後重新來過。
		for route: int in 8:
			var worst: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.by_score(-1))
			worst.play(Story.MEET)
			for day: int in 24:
				worst.session.end_day()
				if _content.story.scene_for(worst.session, id, Story.TALK).id.ends_with("_start_over"):
					worst.policy = Playthrough.at_random(rng)
				worst.play(Story.TALK)
				if worst.session.knows(id, CandidateState.Mark.TALKED) and not worst.session.can_sign(id):
					worst.play(Story.AUDITION)
				if worst.session.can_sign(id) and worst.session.is_refused(id):
					worst.play(Story.REFUSE)
					worst.play(Story.INVITE)
			for node: String in worst.seen():
				seen[node] = true
	for id: String in IDS:
		check_eq(_missing(seen, id), [] as Array[String], "走不到的台詞")


func _missing(seen: Dictionary[String, bool], id: String) -> Array[String]:
	var missing: Array[String] = []
	for scene: Story.Scene in _content.story.scenes.values():
		for step: Story.Step in scene.steps:
			if scene.artist == id and not seen.has(step.id):
				missing.append(step.id)
	return missing


## 以不同的相處方式坐上談判桌，再隨意提案、問話、暫緩、結束與重新接觸。
func _talk_at_random(id: String, route: int, rng: SeededRng) -> Playthrough:
	# 大多用心，偶爾說錯話，也不提規劃，才走得到熟悉之後仍被拒絕的說法。
	var mostly_kind: Callable = func(player: Playthrough, options: Array[Story.Option]) -> Story.Option:
		var quiet: Array[Story.Option] = options.filter(func(option: Story.Option) -> bool:
			return not option.effects.any(func(effect: Story.Effect) -> bool: return _content.catalog.people.has_tag(effect.approach, People.PLAN)))
		return Playthrough.by_score(1).call(player, quiet) if rng.roll(0, 5) and not quiet.is_empty() else Playthrough.at_random(rng).call(player, options)
	var picker: Callable = [Playthrough.by_score(1), mostly_kind, Playthrough.at_random(rng), Playthrough.by_score(-1)][route % 4]
	var journey: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, picker)
	for action: String in [Story.MEET, Story.OBSERVE]:
		journey.play(action)
	@warning_ignore("integer_division")
	for day: int in [2, 6, 14, 20][route / 4 % 4]:
		if day == 4 and route % 5 == 0:
			# 還沒很熟就先談過一次，之後對方才會重新開價。
			journey.play(Story.AUDITION)
			journey.sit_down()
		journey.session.end_day()
		journey.session.visit(id)
		journey.play(Story.TALK)
	journey.play(Story.AUDITION)
	journey.policy = mostly_kind if route % 3 else Playthrough.at_random(rng)
	for day: int in 7:
		journey.play(Story.INVITE)
		journey.sit_down()
		for step: int in 5:
			if not journey.talks().is_open() or journey.session.is_refused(id):
				break
			match rng.roll(0, 7):
				0, 1:
					journey.play(Story.CONCERN)
				2:
					journey.play(Story.DIRECTION)
				3:
					journey.play(Story.PAUSE)
				4:
					journey.session.end_talks(id)
					journey.play(Story.END_TALKS)
				_ when route % 6 == 0 and day == 0:
					# 同一天一直小幅提高，都不說明規劃。
					journey.propose(mini(journey.talks().offer() + 5, 85))
				_:
					journey.propose(clampi(journey.talks().offer() + [-10, 5, 5, 10, 10, 15, 25][rng.roll(0, 6)], 50, 85))
		journey.play(Story.INVITE)
		for passed: int in [1, 1, 4][rng.roll(0, 2)]:
			journey.session.end_day()
		journey.session.visit(id)
		if day % 2:
			journey.play(Story.TALK)
	journey.play(Story.INVITE)
	if journey.sit_down() == GameSession.Outcome.OK:
		journey.sign()
	return journey


## 成為對手後，不會忘記曾經為玩家好好唱過或演過。
func test_rivals_remember_having_performed_for_you() -> void:
	for sample: Array in [["mu", "mu_studio_end", "mu_rival_unheard"], ["yuan", "yuan_matinee_end", "yuan_rival_unseen"]]:
		var id: String = sample[0]
		var other: String = "yuan" if id == "mu" else "mu"
		for performed: bool in [false, true]:
			var session: GameSession = GameSession.new_game(_content.catalog, 1)
			session.state.candidates[id].add(CandidateState.Mark.MET)
			if performed:
				session.state.story.read[sample[1]] = 1
			Scout.sign(session, other)
			var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1))
			journey.play(Story.TALK)
			check_eq(sample[2] in journey.seen(), not performed, "%s 表演過：%s" % [id, performed])


## 還沒聽到的事不會先出現在新人筆記。
func test_notes_only_contain_what_was_learned() -> void:
	for id: String in IDS:
		var person: People.Person = _content.catalog.people.persons[id]
		var journey: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), id, Playthrough.by_score(1))
		check(_content.story.impression_of(journey.session, id).is_empty(), "%s 還沒見面沒有印象" % id)
		journey.play(Story.MEET)
		check(not _content.story.impression_of(journey.session, id).is_empty(), "%s 見面後有印象" % id)
		check(journey.session.state.candidates[id].facts.size() < person.facts.size(), "%s 一開始只知道一部分" % id)
		var impressions: Dictionary[String, bool] = {}
		for policy: Callable in [Playthrough.by_score(1), Playthrough.by_score(-1)]:
			impressions[_content.story.impression_of(_play(id, policy).session, id)] = true
		check_eq(impressions.size(), 2, "%s 相處方式不同，印象不同" % id)


## 相隔一天與相隔很多天，說法不同。
func test_the_past_is_mentioned_by_its_real_distance() -> void:
	# 角色說自己昨天遇到的事，與玩家何時來過無關。
	var own_day: Array[String] = ["mu_again_price", "mu_rumor_aunt3"]
	for step: Story.Step in _all_steps():
		for word: String in ["昨天", "前天", "前幾天"]:
			check(not step.text.contains(word) or step.id in own_day, "%s 直接寫死「%s」" % [step.id, word])
	for id: String in IDS:
		for policy: Callable in [Playthrough.by_score(1), Playthrough.in_the_middle(), Playthrough.by_score(-1)]:
			var told: Array[Array] = []
			for gap: int in [1, 4, 30]:
				var texts: Array[String] = []
				for chapter: Playthrough.Chapter in _play(id, policy, false, gap).chapters:
					texts.append_array(chapter.texts)
				told.append(texts)
			check(told[0] != told[1], "%s 隔四天再來，說法不同" % id)
			check(told[1] != told[2], "%s 隔一個月再來，說法又不同" % id)


## 說過的話可能已經改變關係，但中途離開後一定能接著看完，結果與沒有離開時相同。
func test_leaving_midway_never_loses_a_chapter() -> void:
	for id: String in IDS:
		var rng: SeededRng = SeededRng.new(21)
		for route: int in 60:
			var session: GameSession = GameSession.new_game(_content.catalog, 1)
			var left: int = 0
			session.visit(id)
			_walk_until(session, _content.story.scene_for(session, id, Story.MEET), rng, 999)
			for day: int in 14:
				session.end_day()
				session.visit(id)
				var scene: Story.Scene = _content.story.scene_for(session, id, Story.TALK)
				if not _walk_until(session, scene, rng, rng.roll(1, 14)):
					if scene.is_daily and scene.is_remembered:
						left += 1
						check_eq(_content.story.scene_for(session, id, Story.TALK).id, scene.id, "%s 當天可以接著看" % scene.id)
						session.end_day()
						check_eq(_content.story.scene_for(session, id, Story.TALK).id, scene.id, "%s 隔天也可以接著看" % scene.id)
						_walk_until(session, _content.story.scene_for(session, id, Story.TALK), rng, 999)
						check(_content.story.scene_for(session, id, Story.TALK).id != scene.id, "%s 只會看完一次" % scene.id)
						check(not _content.story.scene_for(session, id, Story.TALK).is_daily, "%s 接著看完也算當天的一段" % scene.id)
			check(left > 0, "%s 第 %d 次有離開過" % [id, route])


## 簽約前沒看完的段落，不會在簽約後接著播放。
func test_signing_drops_an_unfinished_chapter() -> void:
	for id: String in IDS:
		var session: GameSession = GameSession.new_game(_content.catalog, 1)
		var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1))
		journey.play(Story.MEET)
		session.end_day()
		journey.play(Story.TALK)
		journey.play(Story.AUDITION)
		session.end_day()
		session.end_day()
		var chapter: Story.Scene = _content.story.scene_for(session, id, Story.TALK)
		check(chapter.is_daily and not _walk_until(session, chapter, SeededRng.new(1), 2), "%s 看到一半" % id)
		Scout.deal(session, id)
		check_eq(_content.story.scene_for(session, id, Story.TALK).id, "%s_partner" % id, "%s 簽約後的對話" % id)


## 最多走 limit 句。回傳是否走完。
func _walk_until(session: GameSession, scene: Story.Scene, rng: SeededRng, limit: int) -> bool:
	var player: StoryPlayer = StoryPlayer.new(_content.story, session, scene)
	for count: int in limit:
		if player.step == null:
			return true
		if player.is_waiting_for_choice():
			player.choose(player.options()[rng.roll(0, player.options().size() - 1)].id)
		else:
			player.advance()
	# 已經看到最後一句時也算看完。
	return player.step == null or (player.step.next == Story.END and player.step.options.is_empty() and player.scene.next_scene.is_empty())


## 道歉時說得出真正得罪對方的那句話，而且無論得罪幾次，都有機會說抱歉或被清楚告知。
func test_apologies_name_what_went_wrong() -> void:
	for id: String in IDS:
		var lines: Array = _content.story.scenes["%s_repair" % id].steps.filter(func(step: Story.Step) -> bool: return step.id.contains("_which_"))
		var covered: Array = lines.map(func(step: Story.Step) -> String: return step.when[0].approach)
		var person: People.Person = _content.catalog.people.persons[id]
		for step: Story.Step in _all_steps():
			for option: Story.Option in step.options:
				for effect: Story.Effect in option.effects:
					if effect.artist != id or effect.type != Story.EffectType.ACT:
						continue
					# 同一種做法在不同情況下反應不同，任何一種會讓他失望就要有對應的道歉。
					var may_hurt: bool = person.reactions[effect.approach].any(func(reaction: People.Reaction) -> bool:
						return reaction.change.get("trust", 0) <= -_content.catalog.people.setback_trust)
					check(not may_hurt or effect.approach in covered, "%s 的 %s 沒有對應的道歉" % [step.id, effect.approach])


## 筆記的情報必須在劇情中說過或看過才會出現，兩人的媽媽與歌名都留到最後。
func test_secrets_are_revealed_late() -> void:
	for sample: Array in [["mu", ["own_name", "refused_credit"], "mu_offer"], ["yuan", ["family_unaware", "credit_wish", "mother_knew"], "yuan_favor"]]:
		var journey: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 1), sample[0], Playthrough.by_score(1))
		journey.session.visit(sample[0])
		journey.play(Story.MEET)
		while _content.story.scene_for(journey.session, sample[0], Story.TALK).id != sample[2] and journey.session.state.prep_day < 30:
			for fact: String in sample[1]:
				check(not fact in journey.session.state.candidates[sample[0]].facts, "%s 太早知道 %s" % [sample[0], fact])
			journey.session.end_day()
			if _content.story.scene_for(journey.session, sample[0], Story.TALK).id in ["mu_company", sample[2]]:
				break
			journey.play(Story.TALK)
