extends TestCase
## 人格、關係變化、事件記憶與合約評價的規則。

const DRAFT: String = Stories.MEETINGS
## 兩條做法幾乎不同、但都能得到高評價的路線。
const GOOD_ROUTES: Dictionary[String, Array] = {
	"mu": [
		["quiet_watch", "ask_work", "listen", "ask_story", "respect_choice", "creative_freedom", "offer_credit", "honest_small", "recall_detail"],
		["ask_work", "give_space", "respect_choice", "recall_detail", "listen", "offer_credit", "honest_small", "share_cost", "creative_freedom"],
	],
	"yuan": [
		["ask_work", "expert_analysis", "direct_critique", "clear_plan", "fair_chance", "ask_income", "joke", "demand_audition"],
		["clear_plan", "offer_credit", "share_cost", "ask_work", "ask_income", "fair_chance", "expert_analysis", "direct_critique", "stand_firm"],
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
		["promise_fame", -1, -1], ["ask_income", -1, -1], ["pity", -1, -1], ["treat_backup", -1, -1], ["praise_vague", -1, -1],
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
	for before: Array in [["praise_looks", "apologize", "push_sign"], ["honest_small", "push_sign"]]:
		check(_effect("mu", "joke", before) < 0, "先前的好表現不會讓 %s 之後的玩笑變好笑" % [before])
	check(_effect("yuan", "joke", ["ask_story", "pity"]) < 0, "剛被同情時開玩笑")
	check(_effect("mu", "joke", ["listen", "respect_choice", "push_sign"]) > 0, "邀約被接受時可以開玩笑")
	check(_effect("yuan", "ask_story", ["listen"]) > _effect("yuan", "ask_story", ["pity"]), "先聽他說，比先同情再追問好")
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


## 越熟越難再加分，因此長路線不會輕易滿分。進步時至少加 1，傷害則不受影響。
func test_gains_shrink_near_the_top() -> void:
	for sample: Array in [[40, 9], [50, 9], [60, 7], [75, 5], [90, 2], [99, 1], [100, 0]]:
		var state: RelationshipState = _state_with(sample[0], 100 - sample[0])
		RelationshipRules.act(_people, "mu", state, "listen", "node")
		check_eq(state.value("trust") - sample[0], sample[1], "信任 %d 時" % sample[0])
	var hurt: RelationshipState = _state_with(90, 10)
	RelationshipRules.act(_people, "mu", hurt, "brush_off", "node")
	check_eq(hurt.value("trust"), 83, "接近頂點時傷害不變")


func _history(state: RelationshipState) -> RelationshipRules.History:
	return RelationshipRules.history(_people, state)


func test_setback_can_be_repaired() -> void:
	for artist_id: String in ["mu", "yuan"]:
		var state: RelationshipState = _after(artist_id, ["respect_choice"])
		check(not _history(state).has_setback and not _history(state).is_repaired(), "%s 沒有失望" % artist_id)
		RelationshipRules.act(_people, artist_id, state, "apologize", "nothing_wrong")
		check(not _history(state).is_repaired(), "%s 沒做錯事時道歉，不算修復過" % artist_id)
		RelationshipRules.act(_people, artist_id, state, "brush_off", "bad")
		RelationshipRules.act(_people, artist_id, state, "listen", "later")
		check(_history(state).has_setback, "%s 不會因為下一句好話就忘記" % artist_id)
		var before: int = state.value("trust")
		RelationshipRules.act(_people, artist_id, state, "apologize", "sorry")
		check(state.value("trust") > before, "%s 接受道歉" % artist_id)
		var without: RelationshipState = _after(artist_id, ["respect_choice", "brush_off", "listen", "apologize"])
		check_eq(state.value("trust"), without.value("trust"), "%s 先前多餘的道歉不影響效果" % artist_id)
		check(_history(state).is_repaired(), "%s 已修復" % artist_id)
		RelationshipRules.act(_people, artist_id, state, "brush_off", "again")
		check(_history(state).has_setback and not _history(state).is_repaired(), "%s 再次失望" % artist_id)


## 每一種會讓人失望的做法，加上道歉後，任何一項都不會比原本更好。
func test_hurting_then_apologising_never_pays() -> void:
	for artist_id: String in ["mu", "yuan"]:
		var offences: int = 0
		for approach: String in _people.approaches:
			var hurt: RelationshipState = _after(artist_id, [approach])
			if hurt.events[0].change.get("trust", 0) >= 0:
				continue
			offences += 1
			# 小失言不算失望，道歉只是一句普通的話，因此和沒失言但同樣說了抱歉相比。
			var start: RelationshipState = _after(artist_id, [] if _history(hurt).has_setback else ["apologize"])
			var repaired: RelationshipState = _after(artist_id, [approach, "apologize"])
			for axis: String in People.AXES:
				var change: int = repaired.value(axis) - start.value(axis)
				check(change >= 0 if axis == People.WARINESS else change <= 0, "%s 對 %s 道歉後 %s 變好 %d" % [artist_id, approach, axis, change])
			if _history(hurt).has_setback:
				check(RelationshipRules.score(_people, repaired) >= RelationshipRules.score(_people, hurt), "%s 對 %s 道歉有幫助" % [artist_id, approach])
		check(offences >= 10, "%s 檢查了 %d 種" % [artist_id, offences])


## 一句空泛的稱讚只會少一點好感，不會讓對方心灰意冷，也不能靠道歉補回。
func test_a_small_slip_is_not_a_betrayal() -> void:
	for artist_id: String in ["mu", "yuan"]:
		var slip: RelationshipState = _after(artist_id, ["praise_vague", "praise_vague", "praise_vague"])
		check(slip.value("trust") < _after(artist_id, []).value("trust"), "%s 信任仍會下降" % artist_id)
		check(not _history(slip).has_setback, "%s 不算失望" % artist_id)
		var sorry: RelationshipState = _after(artist_id, ["praise_vague", "praise_vague", "praise_vague", "apologize"])
		check(sorry.value("trust") <= slip.value("trust"), "%s 沒有可以補回的失望" % artist_id)
		check(not _history(sorry).is_repaired(), "%s 不會觸發和好" % artist_id)
		check_eq(_history(_after(artist_id, ["pry"])).has_setback, true, "%s 追問私事會失望" % artist_id)


## 信任見底時再得罪對方，仍然是一次失望。道歉之後也記得是哪一種話造成的。
func test_the_last_offence_is_remembered() -> void:
	var state: RelationshipState = _state_with(0, 100)
	check_eq(state.last_setback(), "", "還沒有得罪過")
	RelationshipRules.act(_people, "yuan", state, "pry", "first")
	check(state.events[0].change.is_empty() and _history(state).has_setback, "無法再下降，仍算失望")
	RelationshipRules.act(_people, "yuan", state, "treat_backup", "second")
	RelationshipRules.act(_people, "yuan", state, "apologize", "sorry")
	var session: GameSession = _new_game()
	session.state.candidates["yuan"].relationship = state
	for sample: Array in [["treat_backup", true], ["pry", false]]:
		check_eq(session.meets(Story._conditions({"when": [{"type": "hurt_by", "artist": "yuan", "approach": sample[0]}]})), sample[1], "最近一次是 %s" % sample[0])


## 用手算的數字固定公式，權重、方向或捨去方式改變都會失敗。
## 誠意算是為先前的失望道過歉，數值也不會超出範圍。
func test_starting_over_mends_the_setback_and_stays_in_range() -> void:
	var hurt: RelationshipState = _state_with(20, 80)
	var event: RelationshipState.Event = RelationshipState.Event.new()
	event.source = "hurt"
	event.approach = "promise"
	event.is_setback = true
	event.change = {"trust": -5}
	hurt.events.append(event)
	check(_history(hurt).has_setback, "失望")
	RelationshipRules.start_over(_people, hurt, "start_over@9")
	check(not _history(hurt).has_setback and _history(hurt).is_repaired(), "已經修復")
	var edge: RelationshipState = _state_with(98, 4)
	RelationshipRules.start_over(_people, edge, "start_over@9")
	for axis: String in People.AXES:
		check(edge.value(axis) >= 0 and edge.value(axis) <= People.AXIS_MAX, "%s 是 %d" % [axis, edge.value(axis)])
	var low: RelationshipState = _state_with(0, 100)
	RelationshipRules.start_over(_people, low, "start_over@9")
	for axis: String in _people.start_over:
		check_eq(low.value(axis), (100 if axis == People.WARINESS else 0) + _people.start_over[axis], "%s 加上完整的誠意" % axis)


## 劇情資料寫錯而提早套用時，規則層仍只在暫時拒絕時接受，同一天只算一次。
func test_the_session_only_accepts_sincerity_when_refused() -> void:
	var session: GameSession = _new_game()
	var effect: Story.Effect = Story.Effect.new()
	effect.type = Story.EffectType.START_OVER
	effect.artist = "mu"
	var state: RelationshipState = session.state.candidates["mu"].relationship
	for axis: String in state.start:
		state.start[axis] = 0 if axis == People.WARINESS else 100
	session._apply([effect], "node")
	check_eq(state.events.size(), 0, "願意談的時候沒有作用")
	for axis: String in state.start:
		state.start[axis] = 100 if axis == People.WARINESS else 0
	session._apply([effect], "node")
	session._apply([effect], "node")
	check_eq(state.events.size(), 1, "同一天只算一次")
	session.end_day()
	session._apply([effect], "node")
	check_eq(state.events.size(), 2, "隔天可以再來")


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
		[0, 0, 0], [19, 0, 0], [20, 50, 25], [29, 50, 25], [30, 55, 30], [39, 55, 30], [40, 60, 35], [49, 60, 35], [50, 65, 40], [64, 65, 40],
		[65, 70, 45], [74, 70, 45], [75, 75, 50], [84, 75, 50], [85, 80, 55], [94, 80, 55], [95, 85, 60], [100, 85, 60],
	]:
		check_eq(RelationshipRules.share_ceiling(_people.current(), sample[0]), sample[1], "新合約，評價 %d" % sample[0])
		check_eq(RelationshipRules.share_ceiling(_people.terms["trial"], sample[0]), sample[2], "舊合約，評價 %d" % sample[0])


func test_low_middle_and_high_results_are_all_reachable() -> void:
	for artist_id: String in GOOD_ROUTES:
		for route: Array in GOOD_ROUTES[artist_id]:
			var ceiling: int = RelationshipRules.share_ceiling(_people.current(), RelationshipRules.score(_people, _after(artist_id, route)))
			check(ceiling >= 75, "%s 的高評價路線 %s 只有 %d%%" % [artist_id, route, ceiling])
		var other: String = "yuan" if artist_id == "mu" else "mu"
		var own: int = RelationshipRules.score(_people, _after(artist_id, GOOD_ROUTES[artist_id][0]))
		var borrowed: int = RelationshipRules.score(_people, _after(artist_id, GOOD_ROUTES[other][0]))
		check(own - borrowed >= 10, "%s 套用另一位的攻略應明顯較差：%d 與 %d" % [artist_id, own, borrowed])
	var middle: int = RelationshipRules.share_ceiling(_people.current(), RelationshipRules.score(_people, _after("mu", ["ask_work", "listen", "honest_small", "joke"])))
	check(middle >= 60 and middle <= 70, "普通路線 %d%%" % middle)
	for route: Array in [["mu", "ask_income", "demand_audition", "push_sign"], ["yuan", "pity", "promise_fame", "treat_backup"]]:
		check_eq(RelationshipRules.share_ceiling(_people.current(), RelationshipRules.score(_people, _after(route[0], route.slice(1)))), People.REFUSED, "%s 拒絕簽約" % route[0])


## 在任何相處過程中插入一次得罪與之後的道歉，都不會讓任何一項比沒有得罪時更好。
func test_an_offence_never_helps_wherever_it_happens() -> void:
	var rng: SeededRng = SeededRng.new(7)
	for artist_id: String in ["mu", "yuan"]:
		var offences: Array = _people.approaches.keys().filter(func(id: String) -> bool: return _history(_after(artist_id, [id])).has_setback)
		var others: Array = _people.approaches.keys().filter(func(id: String) -> bool: return not id in offences and not _people.has_tag(id, People.REPAIR))
		var compared: int = 0
		for attempt: int in 400:
			var calm: Array = []
			for step: int in rng.roll(3, 12):
				calm.append(others[rng.roll(0, others.size() - 1)])
			var stormy: Array = calm.duplicate()
			var at: int = rng.roll(0, stormy.size())
			stormy.insert(at, offences[rng.roll(0, offences.size() - 1)])
			# 有些話在對的時機會被接受，例如先聽過她的想法再邀約，那就不是得罪。
			if not _history(_after(artist_id, stormy.slice(0, at + 1))).has_setback:
				continue
			stormy.insert(rng.roll(at + 1, stormy.size()), "apologize")
			var better: Array = People.AXES.filter(func(axis: String) -> bool:
				var change: int = _after(artist_id, stormy).value(axis) - _after(artist_id, calm).value(axis)
				return change < 0 if axis == People.WARINESS else change > 0)
			compared += 1
			if not better.is_empty():
				check(false, "%s 因為得罪而受益 %s：%s" % [artist_id, better, stormy])
				break
		check(compared > 250, "%s 比較了 %d 次" % [artist_id, compared])


## 真正的道歉也會越來越沒用，而且只補回最近一次的損失。
func test_repeated_repairs_wear_out() -> void:
	var restored: Array = []
	var route: Array = []
	for count: int in 4:
		route.append("brush_off")
		var hurt: int = _after("mu", route).value("trust")
		route.append("apologize")
		restored.append(_after("mu", route).value("trust") - hurt)
	check_eq(restored, [5, 4, 2, 0], "第 1 到第 4 次道歉補回的信任")
	var route_before: Array = ["treat_backup", "apologize", "pry"]
	var before: RelationshipState = _after("mu", route_before)
	var after: RelationshipState = _after("mu", route_before + ["apologize"])
	var lost: int = _after("mu", ["treat_backup", "apologize"]).value("trust") - before.value("trust")
	check(_history(before).has_setback and lost > 0, "第二次失望比第一次小")
	check(after.value("trust") - before.value("trust") < lost, "第二次道歉不能補回先前已經道歉過的損失")


## 對誰都客氣，不能取代了解對方。以搜尋找出兩人都適用的最佳攻略，仍要輸給各自的最佳攻略。
func test_one_polite_script_does_not_fit_everyone() -> void:
	var polite: Array = ["ask_work", "listen", "expert_analysis", "ask_story", "recall_detail", "respect_choice", "clear_plan", "offer_credit", "share_cost"]
	for artist_id: String in ["mu", "yuan"]:
		var score: int = RelationshipRules.score(_people, _after(artist_id, polite))
		check(RelationshipRules.share_ceiling(_people.current(), score) <= 70, "%s 對九句客氣話的評價 %d" % [artist_id, score])
	var both: Array[int] = _best_scores(["mu", "yuan"])
	for index: int in 2:
		var own: int = _best_scores([["mu", "yuan"][index]])[0]
		check(own - both[index] >= 4, "%s 專屬 %d，通用 %d" % [["mu", "yuan"][index], own, both[index]])


## 八步之內的最佳結果，每一步保留表現最好的幾條路線，以最差的那位為準。
func _best_scores(artists: Array) -> Array[int]:
	var routes: Array = [artists.map(func(id: String) -> RelationshipState: return RelationshipRules.begin(_people.persons[id]))]
	for step: int in 8:
		var next: Dictionary[String, Array] = {}
		for route: Array in routes:
			for approach: String in _people.approaches:
				var states: Array = []
				var totals: Array = []
				for index: int in artists.size():
					var state: RelationshipState = (route[index] as RelationshipState).copy()
					RelationshipRules.act(_people, artists[index], state, approach, "step_%d" % step)
					states.append(state)
					totals.append(_total(state))
				next[str([totals, states[0].count(approach)])] = [totals.min(), states]
		var ranked: Array = next.values()
		ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		routes = ranked.slice(0, 12).map(func(entry: Array) -> Array: return entry[1])
	var result: Array[int] = []
	result.assign(routes[0].map(func(state: RelationshipState) -> int: return RelationshipRules.score(_people, state)))
	return result


func _total(state: RelationshipState) -> int:
	return People.AXES.reduce(func(total: int, axis: String) -> int:
		return total + _people.weights[axis] * (100 - state.value(axis) if axis == People.WARINESS else state.value(axis)), 0)


func test_copies_do_not_affect_each_other() -> void:
	var session: GameSession = GameSession.new_game(_catalog, 42)
	var original: CandidateState = session.state.candidates["mu"]
	var copy: CandidateState = session.state.copy().candidates["mu"]
	RelationshipRules.act(_people, "mu", copy.relationship, "listen", "node")
	copy.facts["cafe_job"] = true
	copy.visits.append(3)
	check_eq(copy.copy().visits, [3] as Array[int], "拜訪日期一併複製")
	check_eq([original.relationship.events.size(), original.facts.size(), original.visits.size()], [0, 0, 0], "原本的紀錄不變")
	check(session.state.copy().candidates["mu"].relationship.start == original.relationship.start, "起點一併複製")


## 每一項都從正式資料改壞一處。
func test_rejects_illegal_people() -> void:
	var person: Callable = func(d: Dictionary) -> Dictionary: return d["people"][0]
	var terms: Callable = func(d: Dictionary) -> Dictionary: return d["contract_terms"][1]
	var style: Callable = func(d: Dictionary) -> Dictionary: return d["contract_terms"][1]["talk_styles"]["mu"]
	var cases: Array[Array] = [
		["版本", func(d: Dictionary) -> void: d["version"] = 2.0, "version"],
		["未知欄位", func(d: Dictionary) -> void: d["script"] = "x", "未知欄位 script"],
		["權重總和", func(d: Dictionary) -> void: d["score_weights"]["trust"] = 31.0, "總和必須是 100"],
		["缺少權重", func(d: Dictionary) -> void: d["score_weights"].erase("trust"), "缺少 trust"],
		["重複越來越有效", func(d: Dictionary) -> void: d["repeat_percent"] = [50.0, 100.0], "由大到小"],
		["門檻順序", func(d: Dictionary) -> void: terms.call(d)["share_bands"].reverse(), "由高到低"],
		["門檻沒有到 0", func(d: Dictionary) -> void: terms.call(d)["share_bands"].pop_back(), "必須是 0"],
		["分成不是 5 的倍數", func(d: Dictionary) -> void: terms.call(d)["share_bands"][0]["company_share"] = 83.0, "倍數"],
		["分成過高", func(d: Dictionary) -> void: terms.call(d)["share_bands"][0]["company_share"] = 100.0, "company_share"],
		["分成過低", func(d: Dictionary) -> void: terms.call(d)["share_bands"][7]["company_share"] = 3.0, "倍數"],
		["兩套條款開始願意談的評價不同", func(d: Dictionary) -> void: terms.call(d)["share_bands"][7]["score"] = 25.0, "開始願意談的評價必須相同"],
		["目前的條款不存在", func(d: Dictionary) -> void: d["current_terms"] = "star", "current_terms 不存在 star"],
		["條款重複", func(d: Dictionary) -> void: terms.call(d)["id"] = "trial", "條款重複"],
		["條款少一位新人", func(d: Dictionary) -> void: terms.call(d)["talk_styles"].erase("yuan"), "缺少 yuan"],
		["三次談不到上限", func(d: Dictionary) -> void: style.call(d)["gaps"][2] = 35.0, "談不到上限"],
		["說不清楚的代價", func(d: Dictionary) -> void: style.call(d)["vague_strain"] = -1.0, "vague_strain"],
		["談判次數", func(d: Dictionary) -> void: d["talks"]["counters"] = 0.0, "counters"],
		["缺少耐心", func(d: Dictionary) -> void: d["talks"].erase("patience"), "缺少 patience"],
		["開價差距不是 5 的倍數", func(d: Dictionary) -> void: style.call(d)["gaps"][0] = 7.0, "gaps 必須是 5 的倍數"],
		["開價差距由大到小", func(d: Dictionary) -> void: style.call(d)["gaps"].reverse(), "gaps 必須由小到大"],
		["開價依據越低越好的數值", func(d: Dictionary) -> void: style.call(d)["open_axis"] = "wariness", "open_axis"],
		["承諾沒有合約上的說法", func(d: Dictionary) -> void: person.call(d)["promises"].erase("offer_credit"), "缺少 offer_credit"],
		["承諾是空白", func(d: Dictionary) -> void: person.call(d)["promises"]["offer_credit"] = " ", "promises 必須是文字"],
		["缺少談判破裂的做法", func(d: Dictionary) -> void: d["approaches"] = d["approaches"].filter(func(a: Dictionary) -> bool: return a["id"] != "overreach"), "缺少談判破裂使用的 overreach"],
		["做法重複", func(d: Dictionary) -> void: d["approaches"].append(d["approaches"][0]), "做法重複"],
		["修復比例", func(d: Dictionary) -> void: d["repair_percent"] = 101.0, "repair_percent"],
		["失望門檻", func(d: Dictionary) -> void: d["setback_trust"] = 0.0, "setback_trust"],
		["誠意有一項變差", func(d: Dictionary) -> void: d["start_over"]["wariness"] = 5.0, "wariness 必須變好"],
		["誠意加太多", func(d: Dictionary) -> void: d["start_over"]["trust"] = 30.0, "增加 1 到 10 分"],
		["誠意缺一項", func(d: Dictionary) -> void: d["start_over"].erase("trust"), "start_over"],
		["遞減距離", func(d: Dictionary) -> void: d["taper_room"] = 0.0, "taper_room"],
		["得罪人還有好處", func(d: Dictionary) -> void: person.call(d)["reactions"]["brush_off"][0]["change"]["affinity"] = 1.0, "不可變好"],
		["得罪人還降低戒心", func(d: Dictionary) -> void: person.call(d)["reactions"]["brush_off"][0]["change"]["wariness"] = -1.0, "不可變好"],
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
			check_eq(story.scene_for(session, artist_id, Story.TALK).id, "%s_talk" % artist_id, "同一次拜訪不會突然說「又是你」")
			session.end_day()
			var scene: Story.Scene = story.scene_for(session, artist_id, Story.TALK)
			check_eq(scene.id, "%s_again" % artist_id, "再次拜訪")
			var seen: Array[String] = Scout.play(story, session, artist_id, Story.TALK)
			for id: String in seen:
				visited[id] = true
			check(seen.size() >= 3, "%s 之後有專屬回應" % [route.picks])
			check(story.scene_for(session, artist_id, Story.TALK).id != scene.id, "只發生一次")
		for step: Story.Step in story.scenes["%s_again" % artist_id].steps:
			check(visited.has(step.id), "走得到 %s" % step.id)


## 走一段相遇，走到指定節點就中途離開。
func _walk(story: Story, session: GameSession, artist_id: String, picks: Array, stop: String = "") -> Array[String]:
	var seen: Array[String] = []
	var player: StoryPlayer = Stories.play(story, session, "%s_first" % artist_id)
	while player.step and player.step.id != stop:
		seen.append(player.step.id)
		if player.is_waiting_for_choice():
			player.choose(picks.pop_front())
		else:
			player.advance()
	return seen


## 中途退出再重來、換一條路線走，或重看已完成的相遇，都不能多拿任何效果。
func test_a_relationship_choice_cannot_be_rewritten() -> void:
	var story: Story = _draft()
	for artist_id: String in ["mu", "yuan"]:
		for first: StoryWalker.Route in StoryWalker.routes(story, _new_game, artist_id, Story.MEET):
			var session: GameSession = _new_game()
			_walk(story, session, artist_id, first.picks.duplicate(), "%s_first_wrap1" % artist_id)
			check(not session.knows(artist_id, CandidateState.Mark.MET), "還沒認識就離開")
			var candidate: CandidateState = session.state.candidates[artist_id]
			var before: Array = [candidate.relationship.events.size(), _values(candidate.relationship), candidate.facts.duplicate(), session.state.story.choices.duplicate()]
			for attempt: Array in [["money", "price"], ["stay", "slow"], ["differ", "keep"], []]:
				var seen: Array[String] = _walk(story, session, artist_id, attempt)
				check_eq(seen, first.seen, "%s 重來時沿著原本的路線" % [first.picks])
			check_eq([candidate.relationship.events.size(), _values(candidate.relationship), candidate.facts, session.state.story.choices], before, "%s 沒有多拿任何效果" % [first.picks])


func test_choices_teach_facts() -> void:
	var story: Story = _draft()
	for sample: Array in [["mu", ["money", "same"], ["cafe_job"]], ["mu", ["stay", "slow"], []], ["yuan", ["hard", "why"], ["saved_show"]]]:
		var session: GameSession = _new_game()
		Scout.play(story, session, sample[0], Story.MEET, sample[1].duplicate())
		check_eq(session.state.candidates[sample[0]].facts.keys(), sample[2], "%s 得知的情報" % [sample[1]])


## 規則層也不接受改寫，不只是畫面不再詢問。
func test_the_session_refuses_to_rewrite_a_decided_choice() -> void:
	var story: Story = _draft()
	var session: GameSession = _new_game()
	Stories.play(story, session, "mu_first").skip()
	var options: Array[Story.Option] = session.options_at("mu_first_ask")
	check(session.choose("mu_first_ask", options[0].id), "第一次接受")
	check(not session.choose("mu_first_ask", options[3].id), "第二次拒絕")
	# 從頭重看，走到同一個問題時也一樣。
	session.start_scene("mu_first")
	while session.current_step_id() != "mu_first_ask":
		if not session.skip_step(session.current_step_id()):
			session.read_step(session.current_step_id())
			session.leave_step(session.current_step_id())
	session.read_step("mu_first_ask")
	check(not session.choose("mu_first_ask", options[3].id), "重看時也拒絕")
	check_eq(session.state.story.choices["mu_first_ask"], options[0].id, "保留第一次的選擇")


## 不論劇情怎麼寫，離開再重來都只會重演當時的路線。
## 在草稿隨機放入條件與效果，並移除部分選項的做法，再隨機中斷與重選。
func test_replays_always_repeat_the_first_route() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
	var rng: SeededRng = SeededRng.new(11)
	var conditions: Array[Dictionary] = [
		{"type": "setback", "artist": "mu"}, {"type": "repaired", "artist": "mu"}, {"type": "did", "artist": "mu", "approach": "ask_income"},
		{"type": "relation", "artist": "mu", "axis": "trust", "at_least": 25}, {"type": "fact", "artist": "mu", "fact": "cafe_job"},
		{"type": "chose", "node": "mu_first_ask", "option": "money"}, {"type": "chose", "node": "mu_first_ask", "option": "song"},
	]
	var facts: Array = _people.persons["mu"].facts.keys()
	var changed: int = 0
	for attempt: int in 150:
		var data: Dictionary = source.duplicate(true)
		for node: Dictionary in data["scenes"][0]["nodes"]:
			node.erase("once")
			if rng.roll(0, 3) == 0:
				node["when"] = [conditions[rng.roll(0, conditions.size() - 1)].merged({"is": rng.roll(0, 1) == 0})]
			if rng.roll(0, 3) == 0:
				node.get_or_add("effects", []).append({"type": "learn", "artist": "mu", "fact": facts[rng.roll(0, facts.size() - 1)]})
			for choice: Dictionary in node.get("choices", []):
				if rng.roll(0, 1) == 0:
					choice.erase("effects")
		# 隨機組合的劇情沒有經過 StoryValidator，只有測試可以這樣注入。
		var story: Story = Story.from_data(data)
		var session: GameSession = _new_game()
		var longest: Array[String] = []
		var finished: bool = false
		for visit: int in 6:
			# 每次離開之後，其他地方發生的事都可能改變條件。
			if rng.roll(0, 1) == 0:
				RelationshipRules.act(_people, "mu", session.state.candidates["mu"].relationship, _people.approaches.keys()[rng.roll(0, _people.approaches.size() - 1)], "outside_%d" % visit)
			if rng.roll(0, 1) == 0:
				session.state.candidates["mu"].facts["cafe_job"] = true
			var player: StoryPlayer = Stories.play(story, session, "mu_first")
			var seen: Array[String] = []
			var stop: int = rng.roll(1, 40)
			while player.step and seen.size() < stop:
				seen.append(player.step.id)
				if player.is_waiting_for_choice():
					player.choose(player.step.options[rng.roll(0, player.step.options.size() - 1)].id)
				else:
					player.advance()
			var shared: int = mini(seen.size(), longest.size())
			if seen.slice(0, shared) != longest.slice(0, shared):
				check(false, "第 %d 組第 %d 次走了不同路線：%s，原本 %s" % [attempt, visit, seen, longest])
				return
			if finished and seen.size() > longest.size():
				check(false, "第 %d 組已經走完，重看卻多了 %s" % [attempt, seen.slice(longest.size())])
				return
			finished = finished or player.step == null
			if seen.size() > longest.size():
				longest = seen
				changed += 1
	check(changed > 200, "有 %d 次走得比先前更遠，重來後也確實能往下走" % changed)


## 停在兩種說法的第一種時離開，回來時條件已改變，也不可再看到另一種。
func test_leaving_between_alternatives_does_not_show_both() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
	var again: Array = [{"type": "visits", "artist": "mu", "at_least": 2}]
	var first: Array = [{"type": "visits", "artist": "mu", "at_least": 2, "is": false}]
	data["scenes"][0]["nodes"][0].merge({"when": first, "effects": [{"type": "act", "artist": "mu", "approach": "give_space"}]})
	data["scenes"][0]["nodes"][1].merge({"when": again, "effects": [{"type": "learn", "artist": "mu", "fact": "cafe_job"}]})
	var story: Story = Story.from_data(data)
	var session: GameSession = _new_game()
	session.visit("mu")
	check_eq(Stories.play(story, session, "mu_first").step.id, "mu_first_open1", "第一種說法")
	session.end_day()
	session.visit("mu")
	var player: StoryPlayer = Stories.play(story, session, "mu_first")
	player.advance()
	check_eq(player.step.id, "mu_first_open3", "另一種說法仍然略過")
	check(session.state.candidates["mu"].facts.is_empty(), "沒有多拿情報")
	var restored: GameSession = SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 1, "0"))), _catalog).session
	check_eq(restored.state.story.skipped.keys(), ["mu_first_open2"], "存檔記得略過的節點")


## 劇情改版後，當時的選項已不存在：重新詢問，但不重複計算好感。
func test_a_removed_option_is_asked_again() -> void:
	var story: Story = _draft()
	var session: GameSession = _new_game()
	session.state.story.choices["mu_first_ask"] = "removed_option"
	RelationshipRules.act(_people, "mu", session.state.candidates["mu"].relationship, "listen", "mu_first_ask")
	var player: StoryPlayer = Stories.play(story, session, "mu_first")
	player.skip()
	check(player.is_waiting_for_choice() and player.step.id == "mu_first_ask", "重新詢問")
	player.choose("song")
	check_eq(session.state.story.choices["mu_first_ask"], "song", "記下新的選擇")
	check_eq(session.state.candidates["mu"].relationship.events.size(), 1, "同一個節點不再計算")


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
	check(holds.call({"type": "setback"}) and not holds.call({"type": "repaired"}), "失望")
	RelationshipRules.act(_people, "mu", relationship, "apologize", "d")
	check(holds.call({"type": "repaired"}) and not holds.call({"type": "setback"}), "已修復")
	check(not holds.call({"type": "fact", "fact": "cafe_job"}), "還不知道")
	session.state.candidates["mu"].facts["cafe_job"] = true
	check(holds.call({"type": "fact", "fact": "cafe_job"}), "已知道")
	session.visit("mu")
	check(not holds.call({"type": "visits", "at_least": 2}), "同一天只算一次")
	session.visit("mu")
	check(not holds.call({"type": "visits", "at_least": 2}), "來回切換畫面不會增加")
	session.end_day()
	session.visit("mu")
	check(holds.call({"type": "visits", "at_least": 2}) and not holds.call({"type": "visits", "at_least": 3}), "第二天")
	var passed: Callable = func(days: int) -> bool: return session.meets(Story._conditions({"when": [{"type": "passed", "node": "some_node", "at_least": days}]}))
	check(not passed.call(1), "沒讀過的節點不算經過")
	session.state.story.read["some_node"] = 2
	check(not passed.call(1), "今天讀的")
	session.end_day()
	check(passed.call(1) and not passed.call(2), "昨天讀的")


func test_ending_a_day_changes_nothing_but_the_date() -> void:
	var session: GameSession = _new_game()
	session.visit("mu")
	RelationshipRules.act(_people, "mu", session.state.candidates["mu"].relationship, "listen", "node")
	var before: Array = [session.state.cash, session.state.week, session.state.debt_weeks, session.contract_score("mu"), session.state.ledger.size()]
	for count: int in 30:
		check_eq(session.end_day(), GameSession.Outcome.OK, "結束今天")
	check_eq(session.state.prep_day, 31, "第 31 天")
	check_eq([session.state.cash, session.state.week, session.state.debt_weeks, session.contract_score("mu"), session.state.ledger.size()], before, "不花錢、不過週、不改變好感")
	session.visit("nobody")
	Scout.sign(session, "mu")
	check_eq(session.end_day(), GameSession.Outcome.WRONG_PHASE, "簽約後不再有準備期")
	check_eq([session.state.prep_day, session.state.week, session.state.phase], [31, 1, GameState.Phase.PLANNING], "由養成第 1 週開始")
	session.visit("yuan")
	check(session.state.candidates["yuan"].visits.is_empty(), "簽約後不再記錄拜訪")


func test_days_are_spoken_naturally() -> void:
	for sample: Array in [[0, "剛才"], [1, "昨天"], [2, "前天"], [3, "前幾天"], [6, "前幾天"], [7, "上次"], [90, "上次"], [-1, "剛才"]]:
		check_eq(DayWords.ago(sample[0]), sample[1], "%d 天前" % sample[0])
	var session: GameSession = _new_game()
	session.state.prep_day = 9
	session.state.story.read.assign({"near": 8, "far": 1})
	check_eq(DayWords.fill("{ago:far}說過，{ago:near}又說。{rival}", session), "上次說過，昨天又說。{rival}", "依各自的日期代換")
	session = _new_game()
	check_eq(session.days_since_visit("mu"), -1, "第一次見面")
	session.visit("mu")
	check_eq(session.days_since_visit("mu"), -1, "今天不算上次")
	for count: int in 4:
		session.end_day()
	session.visit("mu")
	check_eq(session.days_since_visit("mu"), 4, "相隔四天")
