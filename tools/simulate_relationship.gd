extends SceneTree
## 開發用診斷：依序使用幾種做法，列出六項數值、評價與可接受的公司分成上限。
## 用法：godot --headless --script res://tools/simulate_relationship.gd -- mu quiet_watch ask_work


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var people: People = ContentLoader.load_catalog().catalog.people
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


func _print_row(people: People, state: RelationshipState, label: String) -> void:
	var score: int = RelationshipRules.score(people, state)
	var values: Array = People.AXES.map(func(axis: String) -> String: return "%s %d" % [axis, state.value(axis)])
	print("評價 %d，公司上限 %d%%%s｜%s｜%s" % [score, RelationshipRules.share_ceiling(people, score),
		"，有未修復的失望" if RelationshipRules.history(people, state).has_setback else "", "，".join(values), label])
