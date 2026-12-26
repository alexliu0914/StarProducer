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
		check(best.session.share_ceiling(id) >= 55, "%s 用心相處可談到 %d%%" % [id, best.session.share_ceiling(id)])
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
		var middle: int = shares.get(35, 0) + shares.get(40, 0) + shares.get(45, 0)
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
			if session.can_sign(id):
				session.sign_artist(id)
				for action: String in [Story.SIGNED, Story.TALK]:
					journey.play(action)
				stranger.play(Story.TALK)
				stranger.play(Story.TALK)
			for played: Playthrough in [journey, stranger]:
				for node: String in played.seen():
					seen[node] = true
	var missing: Array[String] = []
	for step: Story.Step in _all_steps():
		if not seen.has(step.id):
			missing.append(step.id)
	check_eq(missing, [] as Array[String], "走不到的台詞")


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
					if scene.is_daily:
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
		session.sign_artist(id)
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
