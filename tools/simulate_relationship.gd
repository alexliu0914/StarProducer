extends SceneTree
## 開發用診斷：依序使用幾種做法，列出六項數值、評價與可接受的公司分成上限。
## 用法：godot --headless --script res://tools/simulate_relationship.gd -- mu quiet_watch ask_work
##       godot --headless --script res://tools/simulate_relationship.gd -- --difficulty

const CHOICE_COUNTS: Array[int] = [10, 12, 16, 24]
const RUNS: int = 150


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var people: People = ContentLoader.load_catalog().catalog.people
	if "--difficulty" in arguments:
		_print_difficulty(people)
		quit()
		return
	if arguments.is_empty() or not people.persons.has(arguments[0]):
		print("用法：-- 新人ID 做法ID...\n新人：%s\n做法：%s" % [", ".join(people.persons.keys()), ", ".join(people.approaches.keys())])
		quit(1)
		return
	var state: RelationshipState = RelationshipRules.begin(people.persons[arguments[0]])
	_print_row(people, state, "初始")
	for index: int in range(1, arguments.size()):
		if not people.approaches.has(arguments[index]):
			print("不存在的做法 %s" % arguments[index])
			quit(1)
			return
		RelationshipRules.act(people, arguments[0], state, arguments[index], "step_%d" % index)
		_print_row(people, state, people.approaches[arguments[index]])
	quit()


## 每題隨機給三種做法，比較每次都挑最好與隨便選的結果。違反承諾必須先承諾過，因此不列入。
func _print_difficulty(people: People) -> void:
	var pool: Array = people.approaches.keys().filter(func(id: String) -> bool: return not people.has_tag(id, People.BREACH))
	var rng: SeededRng = SeededRng.new(1)
	print("|人物|選擇數|作答|各分成上限的比例|\n|---|---|---|---|")
	for artist_id: String in people.persons:
		for count: int in CHOICE_COUNTS:
			for careful: bool in [true, false]:
				var totals: Dictionary[int, int] = {}
				for run: int in RUNS:
					var share: int = RelationshipRules.share_ceiling(people, RelationshipRules.score(people, _answer(people, artist_id, pool, count, careful, rng)))
					totals[share] = totals.get(share, 0) + 1
				totals.sort()
				var parts: Array = totals.keys().map(func(share: int) -> String:
					return "%s %d%%" % ["拒絕" if share == People.REFUSED else "%d%%：" % share, roundi(100.0 * totals[share] / RUNS)])
				print("|%s|%d|%s|%s|" % [artist_id, count, "挑最好" if careful else "隨便選", "、".join(parts)])


func _answer(people: People, artist_id: String, pool: Array, count: int, careful: bool, rng: SeededRng) -> RelationshipState:
	var state: RelationshipState = RelationshipRules.begin(people.persons[artist_id])
	for step: int in count:
		var best: RelationshipState = null
		for option: int in 3 if careful else 1:
			var next: RelationshipState = state.copy()
			RelationshipRules.act(people, artist_id, next, pool[rng.roll(0, pool.size() - 1)], "step_%d" % step)
			if best == null or RelationshipRules.score(people, next) > RelationshipRules.score(people, best):
				best = next
		state = best
	return state


func _print_row(people: People, state: RelationshipState, label: String) -> void:
	var score: int = RelationshipRules.score(people, state)
	var values: Array = People.AXES.map(func(axis: String) -> String: return "%s %d" % [axis, state.value(axis)])
	print("評價 %d，公司上限 %d%%%s｜%s｜%s" % [score, RelationshipRules.share_ceiling(people, score),
		"，有未修復的失望" if RelationshipRules.history(people, state).has_setback else "", "，".join(values), label])
