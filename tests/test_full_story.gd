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
	for id: String in IDS:
		var other: String = "yuan" if id == "mu" else "mu"
		for route: int in 400:
			var session: GameSession = GameSession.new_game(_content.catalog, 1)
			var policy: Callable = Playthrough.by_score(1) if route == 0 else Playthrough.at_random(rng)
			# 有時先認識另一位，有時早早試演、婉拒簽約，有時故事聊完才試演。
			var stranger: Playthrough = Playthrough.new(_content.story, session, other, policy)
			if route % 4 == 0:
				stranger.run()
			elif route % 2:
				stranger.play(Story.MEET)
			var journey: Playthrough = Playthrough.new(_content.story, session, id, policy)
			if route % 3 == 0:
				journey.play(Story.MEET)
				journey.play(Story.OBSERVE)
				for day: int in 12:
					session.end_day()
					journey.play(Story.TALK)
			journey.run(route % 5 != 0)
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
	var own_day: Array[String] = ["mu_again_small", "mu_again_price", "mu_rumor_aunt3"]
	var used: int = 0
	for node: Story.Step in _all_steps():
		for word: String in ["昨天", "前天", "前幾天"]:
			check(not node.text.contains(word) or node.id in own_day, "%s 直接寫死「%s」" % [node.id, word])
		if node.text.contains("{ago:") or node.text.contains("{last}"):
			used += 1
	check(used >= 2, "有 %d 句依照實際日期" % used)
