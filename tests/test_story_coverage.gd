extends TestCase
## 正式劇本的每一句台詞都走得到。最花時間，因此獨立成檔。

const IDS: Array[String] = ["mu", "yuan"]

var _content: ContentLoader = ContentLoader.load_all()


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
