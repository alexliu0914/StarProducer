extends TestCase
## 人格、關係變化、事件記憶與合約評價的規則。

const DRAFT: String = "res://docs/drafts/p1-3e-meetings.json"
## 兩條做法幾乎不同、但都能得到高評價的路線。
const GOOD_ROUTES: Dictionary[String, Array] = {
	"mu": [
		["quiet_watch", "ask_work", "listen", "ask_story", "respect_choice", "creative_freedom", "offer_credit", "honest_small"],
		["ask_work", "give_space", "respect_choice", "recall_detail", "clear_plan", "share_cost", "expert_analysis", "honest_small", "joke", "creative_freedom"],
	],
	"yuan": [
		["ask_work", "expert_analysis", "direct_critique", "clear_plan", "fair_chance", "ask_story", "joke", "respect_choice"],
		["clear_plan", "respect_choice", "listen", "offer_credit", "share_cost", "quiet_watch", "recall_detail", "ask_income", "ask_work", "joke"],
	],
}

var _catalog: Catalog = ContentLoader.load_catalog().catalog
var _people: People = _catalog.people


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.PEOPLE_PATH))


func _after(artist_id: String, approaches: Array) -> RelationshipState:
	var state: RelationshipState = RelationshipRules.begin(_people.persons[artist_id])
	for index: int in approaches.size():
		RelationshipRules.act(_people, artist_id, state, approaches[index], "node_%d" % index)
	return state


func _values(state: RelationshipState) -> Array:
	return People.AXES.map(state.value)


## 加權後的變化。正數代表這個做法拉近了關係。
func _effect(artist_id: String, approach: String, before: Array = []) -> int:
	var earlier: RelationshipState = _after(artist_id, before)
	var later: RelationshipState = _after(artist_id, before + [approach])
	var total: int = 0
	for axis: String in People.AXES:
		total += (later.value(axis) - earlier.value(axis)) * (-_people.weights[axis] if axis == People.WARINESS else _people.weights[axis])
	return total


func _state_with(value: int, wariness: int) -> RelationshipState:
	var state: RelationshipState = RelationshipState.new()
	for axis: String in People.AXES:
		state.start[axis] = wariness if axis == People.WARINESS else value
	return state


func test_released_people_are_valid() -> void:
	check_eq(PeopleValidator.validate(_data(), _catalog.artists.keys()), PackedStringArray(), "正式人格資料")
	check_eq(_people.persons.keys(), ["mu", "yuan"], "兩位新人")
	check(_people.approaches.size() >= 25, "做法數量")


func test_starting_values() -> void:
	check_eq(_values(_after("mu", [])), [25, 30, 35, 0, 30, 60], "江沐禾")
	check_eq(_values(_after("yuan", [])), [30, 30, 30, 0, 35, 45], "許知遠")


## 企劃指定的喜好方向，正負號不可被改掉。
func test_each_person_has_their_own_taste() -> void:
	for sample: Array in [
		["creative_freedom", 1, 1], ["quiet_watch", 1, 1], ["expert_analysis", 1, 1], ["joke", 1, 1],
		["honest_small", 1, 1], ["respect_choice", 1, 1], ["direct_critique", -1, 1], ["stress_income", -1, 1],
		["promise_fame", -1, -1], ["ask_income", -1, -1], ["pity", -1, -1], ["treat_backup", -1, -1],
	]:
		check_eq(signi(_effect("mu", sample[0])), sample[1], "江沐禾對 %s" % sample[0])
		check_eq(signi(_effect("yuan", sample[0])), sample[2], "許知遠對 %s" % sample[0])
	check(_effect("mu", "creative_freedom") > _effect("yuan", "creative_freedom"), "江沐禾更在意創作自由")
	check(_effect("yuan", "expert_analysis") > _effect("mu", "expert_analysis"), "許知遠更在意專業")
	check(_effect("yuan", "direct_critique") > 0 and _effect("mu", "direct_critique") < 0, "同一句批評，兩人反應相反")


func test_the_same_words_work_differently_in_another_order() -> void:
	for sample: Array in [
		["mu", "ask_income", ["honest_small", "listen"]], ["mu", "demand_audition", ["quiet_watch"]], ["mu", "push_sign", ["listen", "respect_choice"]],
		["mu", "direct_critique", ["quiet_watch", "listen"]], ["yuan", "ask_income", ["expert_analysis"]], ["yuan", "push_sign", ["clear_plan"]],
	]:
		check(_effect(sample[0], sample[1]) < 0, "%s 一開始就 %s 會反感" % [sample[0], sample[1]])
		check(_effect(sample[0], sample[1], sample[2]) > 0, "%s 在 %s 之後 %s 可以接受" % [sample[0], sample[2], sample[1]])
	check(_effect("mu", "joke") > 0 and _effect("mu", "joke", ["push_sign"]) < 0, "急著簽約之後開玩笑會弄巧成拙")
	check(_effect("mu", "joke", ["push_sign", "apologize"]) > 0, "道歉之後又可以開玩笑")
	var first: RelationshipState = _after("mu", ["listen", "ask_story"])
	var second: RelationshipState = _after("mu", ["ask_story", "listen"])
	check(RelationshipRules.score(_people, first) > RelationshipRules.score(_people, second), "先聽再問，比先問再聽好")


func test_values_never_leave_their_range() -> void:
	for artist_id: String in _people.persons:
		for approach: String in _people.approaches:
			var state: RelationshipState = RelationshipRules.begin(_people.persons[artist_id])
			for index: int in 40:
				RelationshipRules.act(_people, artist_id, state, approach, "node_%d" % index)
				for value: int in _values(state):
					if value < 0 or value > 100:
						check(false, "%s 對 %s 第 %d 次超出範圍 %s" % [artist_id, approach, index, _values(state)])
						return
	var worst: RelationshipState = _after("mu", ["break_promise", "break_promise", "break_promise", "treat_backup", "promise_fame"])
	check_eq([worst.value("trust"), worst.value("wariness")], [0, 100], "跌到底")
	check(_effect("mu", "listen", ["break_promise", "break_promise", "break_promise"]) > 0, "跌到底之後仍能回升")


func test_one_event_counts_only_once() -> void:
	var state: RelationshipState = _after("mu", ["listen"])
	var before: Array = _values(state)
	for approach: String in ["listen", "creative_freedom", "promise_fame"]:
		RelationshipRules.act(_people, "mu", state, approach, "node_0")
	check_eq(_values(state), before, "同一個來源不再改變任何數值")
	check_eq(state.events.size(), 1, "也不留下紀錄")


## 正面效果遞減到零，負面效果每次都完整計算。
func test_repeating_the_same_trick_stops_working() -> void:
	var gains: Array = []
	for count: int in 5:
		var earlier: Array = []
		earlier.resize(count)
		earlier.fill("listen")
		var before: RelationshipState = _after("mu", earlier)
		var after: RelationshipState = _after("mu", earlier + ["listen"])
		gains.append([after.value("trust") - before.value("trust"), after.value("wariness") - before.value("wariness")])
	check_eq(gains, [[9, -8], [5, -4], [2, -2], [0, 0], [0, 0]], "第 1 到第 5 次的信任與戒心")
	var hurt: RelationshipState = _after("yuan", ["pity", "pity", "pity"])
	check_eq(hurt.events.map(func(event: RelationshipState.Event) -> int: return event.change["trust"]), [-5, -5, -5], "傷害不打折")


func test_setback_can_be_repaired() -> void:
	for artist_id: String in ["mu", "yuan"]:
		var state: RelationshipState = _after(artist_id, ["respect_choice"])
		check(not RelationshipRules.has_setback(_people, state), "%s 沒有失望" % artist_id)
		RelationshipRules.act(_people, artist_id, state, "brush_off", "bad")
		RelationshipRules.act(_people, artist_id, state, "listen", "later")
		check(RelationshipRules.has_setback(_people, state), "%s 不會因為下一句好話就忘記" % artist_id)
		var before: int = state.value("trust")
		RelationshipRules.act(_people, artist_id, state, "apologize", "sorry")
		check(state.value("trust") > before and not RelationshipRules.has_setback(_people, state), "%s 接受道歉" % artist_id)
		RelationshipRules.act(_people, artist_id, state, "brush_off", "again")
		check(RelationshipRules.has_setback(_people, state), "%s 再次失望" % artist_id)
	check(_effect("mu", "apologize") < _effect("mu", "apologize", ["brush_off"]) / 5.0, "沒做錯事時道歉幾乎沒有效果")
	check(_effect("mu", "brush_off") + _effect("mu", "apologize", ["brush_off"]) < _effect("mu", "listen"), "先傷害再道歉，不會比好好相處划算")


## 用手算的數字固定公式，權重、方向或捨去方式改變都會失敗。
func test_contract_score_formula() -> void:
	var state: RelationshipState = RelationshipState.new()
	state.start.assign({"trust": 71, "preference": 63, "respect": 58, "familiarity": 47, "affinity": 39, "wariness": 22})
	# 71*30 + 63*25 + 58*15 + 47*10 + 39*10 + 78*10 = 6215
	check_eq(RelationshipRules.score(_people, state), 62, "無條件捨去")
	state.start["familiarity"] = 55
	check_eq(RelationshipRules.score(_people, state), 62, "6295 仍為 62")
	state.start["wariness"] = 21
	check_eq(RelationshipRules.score(_people, state), 63, "戒心越低越好，6305")
	check_eq(RelationshipRules.score(_people, _state_with(100, 0)), 100, "滿分")
	check_eq(RelationshipRules.score(_people, _state_with(0, 100)), 0, "零分")
	for axis: String in People.AXES:
		var single: RelationshipState = _state_with(0, 100)
		single.start[axis] = 0 if axis == People.WARINESS else 100
		check_eq(RelationshipRules.score(_people, single), {"trust": 30, "preference": 25, "respect": 15, "familiarity": 10, "affinity": 10, "wariness": 10}[axis], "%s 的權重" % axis)


func test_share_ceiling_at_every_boundary() -> void:
	for sample: Array in [
		[0, 0], [19, 0], [20, 25], [29, 25], [30, 30], [39, 30], [40, 35], [49, 35], [50, 40], [64, 40],
		[65, 45], [74, 45], [75, 50], [84, 50], [85, 55], [94, 55], [95, 60], [100, 60],
	]:
		check_eq(RelationshipRules.share_ceiling(_people, sample[0]), sample[1], "評價 %d" % sample[0])


func test_low_middle_and_high_results_are_all_reachable() -> void:
	for artist_id: String in GOOD_ROUTES:
		for route: Array in GOOD_ROUTES[artist_id]:
			var ceiling: int = RelationshipRules.share_ceiling(_people, RelationshipRules.score(_people, _after(artist_id, route)))
			check(ceiling >= 50, "%s 的高評價路線 %s 只有 %d%%" % [artist_id, route, ceiling])
		var other: String = "yuan" if artist_id == "mu" else "mu"
		var own: int = RelationshipRules.score(_people, _after(artist_id, GOOD_ROUTES[artist_id][0]))
		var borrowed: int = RelationshipRules.score(_people, _after(artist_id, GOOD_ROUTES[other][0]))
		check(own - borrowed >= 10, "%s 套用另一位的攻略應明顯較差：%d 與 %d" % [artist_id, own, borrowed])
	var middle: int = RelationshipRules.share_ceiling(_people, RelationshipRules.score(_people, _after("mu", ["ask_work", "listen", "honest_small", "joke"])))
	check(middle >= 35 and middle <= 45, "普通路線 %d%%" % middle)
	for route: Array in [["mu", "ask_income", "demand_audition", "push_sign"], ["yuan", "pity", "promise_fame", "treat_backup"]]:
		check_eq(RelationshipRules.share_ceiling(_people, RelationshipRules.score(_people, _after(route[0], route.slice(1)))), People.REFUSED, "%s 拒絕簽約" % route[0])


func test_copies_do_not_affect_each_other() -> void:
	var session: GameSession = GameSession.new_game(_catalog, 42)
	var original: CandidateState = session.state.candidates["mu"]
	var copy: CandidateState = session.state.copy().candidates["mu"]
	RelationshipRules.act(_people, "mu", copy.relationship, "listen", "node")
	copy.facts["cafe_job"] = true
	copy.visits = 3
	check_eq([original.relationship.events.size(), original.facts.size(), original.visits], [0, 0, 0], "原本的紀錄不變")
	check(session.state.copy().candidates["mu"].relationship.start == original.relationship.start, "起點一併複製")


## 每一項都從正式資料改壞一處。
func test_rejects_illegal_people() -> void:
	var person: Callable = func(d: Dictionary) -> Dictionary: return d["people"][0]
	var cases: Array[Array] = [
		["版本", func(d: Dictionary) -> void: d["version"] = 2.0, "version"],
		["未知欄位", func(d: Dictionary) -> void: d["script"] = "x", "未知欄位 script"],
		["權重總和", func(d: Dictionary) -> void: d["score_weights"]["trust"] = 31.0, "總和必須是 100"],
		["缺少權重", func(d: Dictionary) -> void: d["score_weights"].erase("trust"), "缺少 trust"],
		["重複越來越有效", func(d: Dictionary) -> void: d["repeat_percent"] = [50.0, 100.0], "由大到小"],
		["門檻順序", func(d: Dictionary) -> void: d["share_bands"].reverse(), "由高到低"],
		["門檻沒有到 0", func(d: Dictionary) -> void: d["share_bands"].pop_back(), "必須是 0"],
		["分成不是 5 的倍數", func(d: Dictionary) -> void: d["share_bands"][0]["company_share"] = 58.0, "倍數"],
		["分成過高", func(d: Dictionary) -> void: d["share_bands"][0]["company_share"] = 65.0, "company_share"],
		["分成過低", func(d: Dictionary) -> void: d["share_bands"][7]["company_share"] = 20.0, "倍數"],
		["做法重複", func(d: Dictionary) -> void: d["approaches"].append(d["approaches"][0]), "做法重複"],
		["未知分類", func(d: Dictionary) -> void: d["approaches"][0]["tags"] = ["magic"], "不存在的分類"],
		["未知新人", func(d: Dictionary) -> void: person.call(d)["artist"] = "nobody", "不存在的新人"],
		["少一位新人", func(d: Dictionary) -> void: d["people"].pop_back(), "yuan 沒有人格資料"],
		["人格重複", func(d: Dictionary) -> void: d["people"].append(d["people"][0]), "人格重複"],
		["起點超出範圍", func(d: Dictionary) -> void: person.call(d)["initial"]["trust"] = 101.0, "0 到 100"],
		["缺少設定", func(d: Dictionary) -> void: person.call(d)["profile"].erase("bottom_lines"), "缺少 bottom_lines"],
		["空白設定", func(d: Dictionary) -> void: person.call(d)["profile"]["dream"] = [" "], "dream 必須是文字"],
		["情報重複", func(d: Dictionary) -> void: person.call(d)["facts"].append(person.call(d)["facts"][0]), "情報重複"],
		["缺少反應", func(d: Dictionary) -> void: person.call(d)["reactions"].erase("joke"), "缺少 joke"],
		["未知數值", func(d: Dictionary) -> void: person.call(d)["reactions"]["listen"][0]["change"]["love"] = 1.0, "未知欄位 love"],
		["變化過大", func(d: Dictionary) -> void: person.call(d)["reactions"]["listen"][0]["change"]["trust"] = 31.0, "-30 到 30"],
		["變化有小數", func(d: Dictionary) -> void: person.call(d)["reactions"]["listen"][0]["change"]["trust"] = 1.5, "整數"],
		["條件指向未知做法", func(d: Dictionary) -> void: person.call(d)["reactions"]["joke"][0]["after"] = ["dance"], "不存在的做法 dance"],
		["沒有預設反應", func(d: Dictionary) -> void: person.call(d)["reactions"]["joke"].pop_back(), "最後一種反應"],
		["預設反應放在前面", func(d: Dictionary) -> void: person.call(d)["reactions"]["joke"].reverse(), "最後一種反應"],
	]
	for sample: Array in cases:
		var data: Dictionary = _data()
		(sample[1] as Callable).call(data)
		var errors: String = "；".join(PeopleValidator.validate(data, _catalog.artists.keys()))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors.left(200)])
	for content: Variant in [null, [], {}, {"version": []}]:
		check(not PeopleValidator.validate(content, _catalog.artists.keys()).is_empty(), "型別錯誤 %s" % [content])


# ── 劇情草稿 ──

func _draft() -> Story:
	var errors: PackedStringArray = []
	var story: Story = StoryWalker.load_draft(DRAFT, _catalog, errors)
	check_eq(errors, PackedStringArray(), "草稿可由正式規則載入")
	return story


func _new_game() -> GameSession:
	return GameSession.new_game(_catalog, 42)


func test_draft_routes_end_and_lead_to_different_relationships() -> void:
	var story: Story = _draft()
	for artist_id: String in ["mu", "yuan"]:
		var routes: Array[StoryWalker.Route] = StoryWalker.routes(story, _new_game, artist_id, Story.MEET)
		check(routes.size() >= 10, "%s 有 %d 條路線" % [artist_id, routes.size()])
		var visited: Dictionary[String, bool] = {}
		var ceilings: Dictionary[int, bool] = {}
		for route: StoryWalker.Route in routes:
			var candidate: CandidateState = route.session.state.candidates[artist_id]
			check(candidate.has(CandidateState.Mark.MET), "%s 認識了新人" % [route.picks])
			check(candidate.relationship.events.size() == route.picks.size(), "%s 每個選擇都有影響" % [route.picks])
			ceilings[route.session.share_ceiling(artist_id)] = true
			for id: String in route.seen:
				visited[id] = true
		for step: Story.Step in story.scenes["%s_first" % artist_id].steps:
			check(visited.has(step.id), "走得到 %s" % step.id)
		check(ceilings.size() >= 3, "%s 第一次見面就拉開差距 %s" % [artist_id, ceilings.keys()])


## 再次拜訪只提發生過的事，而且每條路線都有專屬的回應。
func test_draft_return_visit_remembers_the_first_meeting() -> void:
	var story: Story = _draft()
	for artist_id: String in ["mu", "yuan"]:
		var visited: Dictionary[String, bool] = {}
		for route: StoryWalker.Route in StoryWalker.routes(story, _new_game, artist_id, Story.MEET):
			var session: GameSession = route.session
			session.visit(artist_id)
			check_eq(story.scene_for(session, artist_id, Story.TALK).id, "%s_talk" % artist_id, "同一次拜訪不會突然說「又來了」")
			session.visit(artist_id)
			var scene: Story.Scene = story.scene_for(session, artist_id, Story.TALK)
			check_eq(scene.id, "%s_again" % artist_id, "第二次拜訪")
			var seen: Array[String] = Scout.play(story, session, artist_id, Story.TALK)
			for id: String in seen:
				visited[id] = true
			check(seen.size() >= 3, "%s 之後有專屬回應" % [route.picks])
			check(story.scene_for(session, artist_id, Story.TALK).id != scene.id, "只發生一次")
		for step: Story.Step in story.scenes["%s_again" % artist_id].steps:
			check(visited.has(step.id), "走得到 %s" % step.id)


func test_a_relationship_choice_cannot_be_rewritten() -> void:
	var story: Story = _draft()
	var session: GameSession = _new_game()
	var scene: Story.Scene = story.scenes["mu_first"]
	Scout.play(story, session, "mu", Story.MEET, ["song", "wait"])
	var choices: Dictionary = session.state.story.choices.duplicate()
	for picks: Array in [["money", "price"], ["stay", "slow"], ["song", "part"]]:
		var player: StoryPlayer = StoryPlayer.new(story, session, scene)
		while player.step:
			if player.is_waiting_for_choice():
				player.choose(picks.pop_front())
			else:
				player.advance()
	check_eq(session.state.story.choices.get("mu_first_ask"), "song", "記得第一次說的話")
	check_eq(session.state.story.choices.get("mu_first_song_ask"), choices["mu_first_song_ask"], "後續選擇也一樣")
	var relationship: RelationshipState = session.state.candidates["mu"].relationship
	check_eq(relationship.events.filter(func(event: RelationshipState.Event) -> bool: return event.source in ["mu_first_ask", "mu_first_song_ask"]).size(), 2, "每個選擇只算一次")


func test_story_conditions_read_the_relationship() -> void:
	var session: GameSession = _new_game()
	var relationship: RelationshipState = session.state.candidates["mu"].relationship
	var holds: Callable = func(condition: Dictionary) -> bool:
		condition["artist"] = condition.get("artist", "mu")
		return session.meets(Story._conditions({"when": [condition]}))
	check(not holds.call({"type": "did", "approach": "listen"}), "還沒發生")
	check(holds.call({"type": "did", "approach": "listen", "is": false}), "反轉")
	RelationshipRules.act(_people, "mu", relationship, "listen", "a")
	check(not holds.call({"type": "order", "first": "listen", "then": "ask_story"}), "後者還沒發生")
	check(not holds.call({"type": "order", "first": "ask_work", "then": "listen"}), "前者沒有發生")
	RelationshipRules.act(_people, "mu", relationship, "ask_story", "b")
	check(holds.call({"type": "did", "approach": "listen"}), "發生過")
	check(not holds.call({"type": "did", "artist": "yuan", "approach": "listen"}), "只屬於那位新人")
	check(holds.call({"type": "order", "first": "listen", "then": "ask_story"}), "順序正確")
	check(not holds.call({"type": "order", "first": "ask_story", "then": "listen"}), "順序相反")
	var trust: int = relationship.value("trust")
	check(holds.call({"type": "relation", "axis": "trust", "at_least": trust}), "剛好達到")
	check(not holds.call({"type": "relation", "axis": "trust", "at_least": trust + 1}), "差一點")
	check(not holds.call({"type": "setback"}), "沒有失望")
	RelationshipRules.act(_people, "mu", relationship, "promise_fame", "c")
	check(holds.call({"type": "setback"}), "失望")
	check(not holds.call({"type": "fact", "fact": "cafe_job"}), "還不知道")
	session.state.candidates["mu"].facts["cafe_job"] = true
	check(holds.call({"type": "fact", "fact": "cafe_job"}), "已知道")
	check(not holds.call({"type": "visits", "at_least": 1}), "沒去過")
	session.visit("mu")
	check(holds.call({"type": "visits", "at_least": 1}) and not holds.call({"type": "visits", "at_least": 2}), "去過一次")


func test_visits_only_count_while_exploring() -> void:
	var session: GameSession = _new_game()
	var score: int = session.contract_score("mu")
	for count: int in 10:
		session.visit("mu")
	session.visit("nobody")
	check_eq([session.state.candidates["mu"].visits, session.state.candidates["yuan"].visits], [10, 0], "各自計算")
	check_eq(session.contract_score("mu"), score, "一直來回不會增加好感")
	Scout.sign(session, "mu")
	session.visit("yuan")
	check_eq(session.state.candidates["yuan"].visits, 0, "簽約後不再計算")
