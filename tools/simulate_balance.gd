extends SceneTree
## 開發用：以正式結算規則比較「同一項能力每週重複上課」的候選方案，輸出 CSV。正式遊戲採用其中的方案 B。
## 用法：godot --headless --script res://tools/simulate_balance.gd -- 輸出.csv 第幾份/總份數
## 完整流程見 tools/simulate_balance.sh，會平行執行並產生 docs/COURSE_BALANCE.md。

## O 為正式結算，用來和方案 B 當時的模擬核對。
const RULES: Array[String] = ["A", "B", "C", "D", "E", "O"]
const PICKS: Dictionary[TrainingLab.Pick, String] = {TrainingLab.Pick.BASIC: "basic", TrainingLab.Pick.HIGHEST: "highest", TrainingLab.Pick.MIXED: "mixed"}
## 江沐禾與許知遠的兩項正面天賦與一項弱點。前兩種沒有任何影響主能力的隨機天賦。
const KITS: Dictionary[String, Array] = {
	"none": [["fluent", "supple", "camera_shy"], ["supple", "ideas", "shaky_pitch"]],
	"core": [["fluent", "supple", "camera_shy"], ["supple", "ideas", "shaky_pitch"]],
	"typical": [["sensitive", "good_memory", "perfectionist"], ["observant", "adaptable", "slow_starter"]],
	"legend": [["heavenly_voice", "stage_king", "camera_shy"], ["theatre_soul", "all_rounder", "shaky_pitch"]],
	"negative": [["fluent", "supple", "slow_starter"], ["supple", "ideas", "slow_starter"]],
}
## 每一列最前面的編號只用來合併，合併後移除。
const COLUMNS: String = "artist,focus,share,kit,lessons,pick,rule,budget,shifts,careful,v4,v12,v26,v52,v104,v156,sum52,sum156,w400,w600,w700,w850,w900,w950,capped,fees,fees900,income,cash156,taken,tired,stop_tired,stop_cash,stop_locked,stop_rule,bankrupt,points"

var _lab: TrainingLab = TrainingLab.new()


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var part: PackedStringArray = arguments[1].split("/")
	var rows: PackedStringArray = []
	var index: int = 0
	for row: Array in _matrix():
		index += 1
		if index % part[1].to_int() == part[0].to_int() % part[1].to_int():
			rows.append("%05d,%s" % [index, _simulate.callv(row)])
	var file: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
	file.store_string("\n".join(rows) + "\n")
	quit()


## 人物、重心、分成、天賦、每週堂數、選課、方案、課程總預算。
func _matrix() -> Array[Array]:
	var rows: Array[Array] = []
	for artist: String in TrainingLab.MAIN:
		for share: int in [50, 70, 85]:
			for pick: TrainingLab.Pick in PICKS:
				for rule: String in RULES:
					for kit: String in KITS:
						for lessons: int in [2, 3, 4, 6, 12]:
							rows.append([artist, "main", share, kit, lessons, pick, rule])
					for kit: String in ["core", "typical", "legend"]:
						for lessons: int in [4, 6]:
							rows.append([artist, "pair", share, kit, lessons, pick, rule])
						rows.append([artist, "all", share, kit, 6, pick, rule])
			# 不控制資金，只看當下付不付得起。
			for rule: String in RULES:
				for plan: Array in [[6, 6], [4, 6], [2, 9]]:
					rows.append([artist, "main", share, "typical", plan[1], TrainingLab.Pick.HIGHEST, rule, 0, plan[0], false])
		for budget: int in [30000, 60000, 90000, 120000]:
			for pick: TrainingLab.Pick in PICKS:
				for rule: String in RULES:
					for lessons: int in [2, 3, 4, 6, 12]:
						rows.append([artist, "main", 70, "typical", lessons, pick, rule, budget])
	for percent: String in ["100", "120", "180"]:
		for lessons: int in [2, 3, 4, 6]:
			for pick: TrainingLab.Pick in PICKS:
				for rule: String in RULES.filter(func(id: String) -> bool: return id != "O"):
					rows.append(["mu", "formula", 0, percent, lessons, pick, rule])
	return rows


## 純數學：資金無限、從不疲勞、天賦倍率固定、上限 1000，由 320 開始。
func _formula(artist: String, percent: int, lessons: int, pick: TrainingLab.Pick, rules: TrialRules) -> String:
	var stages: Array[Vector2i] = _lab.catalog.courses.stages_from(0)
	for index: int in rules.stages.size():
		stages[index].y = rules.stages[index]
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = 320
	var values: Array = []
	var reached: Dictionary[int, int] = {}
	for week: int in range(1, TrainingLab.LAST_WEEK + 1):
		for order: int in range(1, lessons + 1):
			if rules.percent_of(order) and growth.value < Abilities.MAXIMUM:
				var course: Courses.Course = _lab.best(TrainingLab.MAIN[artist], growth.value, pick, order, TrainingLab.UNLIMITED)
				var current: Array[Vector2i] = stages.filter(func(stage: Vector2i) -> bool: return stage.x > growth.value)
				current.push_front(stages.filter(func(stage: Vector2i) -> bool: return stage.x <= growth.value).back())
				growth = AbilityRules.train(growth.value, growth.rest, course.gain * percent * 100 * rules.percent_of(order), current, Abilities.MAXIMUM, 100)
		for goal: int in TrainingLab.GOALS:
			if growth.value >= goal and not reached.has(goal):
				reached[goal] = week
		if week in TrainingLab.CHECKPOINTS:
			values.append(growth.value)
	return ",".join(([artist, "formula", 0, percent, lessons, PICKS[pick], rules.id, 0, 0, 1] + values + ["", ""] + [400, 600, 700, 850, 900, 950].map(func(goal: int) -> Variant: return reached.get(goal, "")) + range(13).map(func(_index: int) -> String: return "")).map(func(cell: Variant) -> String: return str(cell)))


func _simulate(artist: String, focus: String, share: int, kit: String, lessons: int, pick: TrainingLab.Pick, rule: String, budget: int = 0, shifts: int = 6, is_careful: bool = true) -> String:
	if focus == "formula":
		return _formula(artist, kit.to_int(), lessons, pick, TrialRules.create(rule))
	var setup: TrainingLab.Setup = TrainingLab.Setup.new()
	setup.artist = artist
	setup.share = share
	setup.traits = _lab.kit(artist, KITS[kit][0 if artist == "mu" else 1], kit != "none")
	setup.lessons = lessons
	setup.pick = pick
	setup.shifts = shifts
	setup.is_careful = is_careful
	setup.targets.assign({"main": [TrainingLab.MAIN[artist]], "pair": TrainingLab.PAIR[artist], "all": Abilities.IDS}[focus])
	if budget:
		setup.fee_limit = budget
		setup.weeks = 52
	var result: TrainingLab.Result = _lab.run(setup, TrialRules.create(rule) if rule != "O" else null)
	var main: String = TrainingLab.MAIN[artist]
	var cells: Array = [artist, focus, share, kit, lessons, PICKS[pick], rule, budget, shifts, int(is_careful)]
	for index: int in TrainingLab.CHECKPOINTS.size():
		cells.append(result.values[index][main] if index < result.values.size() else "")
	for index: int in [3, 5]:
		cells.append(result.values[index].values().reduce(func(sum: int, value: int) -> int: return sum + value) if index < result.values.size() else "")
	for goal: int in [400, 600, 700, 850, 900, 950]:
		cells.append(result.reached.get(goal, ""))
	cells.append_array([result.capped if result.capped else "", result.fees, result.goal_fees if result.goal_fees else "", result.income, result.cash[-1] if result.cash.size() == 6 else "", result.lessons, result.tired,
		result.stops.get(LedgerEntry.Reason.EXHAUSTED, 0), result.stops.get(LedgerEntry.Reason.NO_CASH, 0), result.stops.get(LedgerEntry.Reason.LOCKED, 0), result.limited, result.bankrupt if result.bankrupt else "", result.points])
	return ",".join(cells.map(func(cell: Variant) -> String: return str(cell)))
