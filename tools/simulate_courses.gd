extends SceneTree
## 開發用：以正式規則模擬 4 到 156 週的培訓，輸出 Markdown。只在模擬中延長週數，不修改任何資料。
## A 為不受資金與疲勞限制的純成長公式，B 為遵守工作、資金與疲勞的正式結算，兩者分開呈現。
## 用法：godot --headless --script res://tools/simulate_courses.gd -- 輸出.md

const SHARE: int = 70
## 只影響其他能力的天賦，用來填滿不需要的位置。
const IDLE: Dictionary[String, Array] = {"mu": ["fluent", "supple", "camera_shy"], "yuan": ["supple", "ideas", "shaky_pitch"]}
## 名稱、江沐禾與許知遠的正面天賦與負面特質。核心天賦固定。
const KITS: Array[Array] = [
	["只有核心天賦", ["fluent", "supple", "camera_shy"], ["supple", "ideas", "shaky_pitch"]],
	["普通天賦", ["sensitive", "rhythm", "camera_shy"], ["observant", "natural_face", "shaky_pitch"]],
	["稀有天賦", ["musicality", "many_voices", "camera_shy"], ["emotion_control", "improviser", "shaky_pitch"]],
	["史詩天賦", ["absolute_pitch", "one_take", "camera_shy"], ["photographic", "chameleon", "shaky_pitch"]],
	["傳奇天賦（180% 上限）", ["heavenly_voice", "stage_king", "camera_shy"], ["theatre_soul", "all_rounder", "shaky_pitch"]],
	["正負混合：史詩與完美主義", ["absolute_pitch", "supple", "perfectionist"], ["photographic", "supple", "perfectionist"]],
	["只有負面：慢熱", ["fluent", "supple", "slow_starter"], ["supple", "ideas", "slow_starter"]],
	["只有負面：容易緊張", ["fluent", "supple", "nervous"], ["supple", "ideas", "nervous"]],
]
## 一般新人的例子，用在經營模擬：兩項常見天賦與一項弱點。
const TYPICAL: Dictionary[String, Array] = {"mu": ["sensitive", "good_memory", "perfectionist"], "yuan": ["observant", "adaptable", "slow_starter"]}

## 名稱、打工次數、課程數、選課方式、培養的能力（main 主能力、core 兩項核心、all 六項輪流）、是否控制資金。
const STRATEGIES: Array[Array] = [
	["低成本長期：每週 2 堂基礎", 6, 2, TrainingLab.Pick.BASIC, "main", true],
	["工作優先：每週 1 堂基礎", 6, 1, TrainingLab.Pick.BASIC, "main", true],
	["單項專精：每週 3 堂基礎", 6, 3, TrainingLab.Pick.BASIC, "main", true],
	["每週 2 堂最高級", 6, 2, TrainingLab.Pick.HIGHEST, "main", true],
	["單項專精：每週 3 堂最高級", 6, 3, TrainingLab.Pick.HIGHEST, "main", true],
	["混合：每週 3 堂，基礎與最高級交替", 6, 3, TrainingLab.Pick.MIXED, "main", true],
	["排太多：每週 6 堂最高級，超額 3 堂改為休息", 6, 6, TrainingLab.Pick.HIGHEST, "main", true],
	["課程優先：2 份打工、兩項核心能力共 6 堂最高級", 2, 6, TrainingLab.Pick.HIGHEST, "core", true],
	["天賦優勢：兩項核心能力各 3 堂", 6, 6, TrainingLab.Pick.HIGHEST, "core", true],
	["六維平均：六項各 1 堂", 6, 6, TrainingLab.Pick.HIGHEST, "all", true],
	["不顧資金：0 份打工、兩項核心能力共 6 堂最高級", 0, 6, TrainingLab.Pick.HIGHEST, "core", false],
]

var _lab: TrainingLab = TrainingLab.new()
var _catalog: Catalog = _lab.catalog


func _initialize() -> void:
	var lines: PackedStringArray = ["# 培訓課程的長期模擬", "",
		"由 `tools/simulate_courses.gd` 以正式規則產生，請重新執行工具而不是修改這份文件。規則見 [COURSE_SYSTEM](COURSE_SYSTEM.md)，分析見該文件的「平衡分析」。正式規則包含「同一項能力每週最多 3 堂」，採用前的方案比較見 [COURSE_BALANCE](COURSE_BALANCE.md)。",
		"正式遊戲仍然只有四週，這裡只在模擬中延長到 156 週。兩位角色的初始能力與上限都取各自範圍的中間值：", "",
		"|人物|" + "|".join(Abilities.IDS.map(func(id: String) -> String: return Abilities.NAMES[id])) + "|", "|---|---|---|---|---|---|---|"]
	for id: String in TrainingLab.MAIN:
		var middle: Potential = _lab.middle(id)
		lines.append("|%s|%s|" % [_catalog.artists[id].name, "|".join(Abilities.IDS.map(func(ability: String) -> String: return "%d，上限 %d" % [middle.start[ability], middle.caps[ability]]))])
	lines.append("")
	lines.append_array(_formula_part())
	lines.append_array(_business_part())
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


# ---- A 純成長公式 ----

func _formula_part() -> PackedStringArray:
	var lines: PackedStringArray = ["# A. 純成長公式", "",
		"**不是正式遊玩結果。** 假設資金無限、從不疲勞，每堂課都照排程完成，只用來觀察公式。課程之間都有間隔，因此「連上」的天賦不生效。", "",
		"## 新舊公式的速度", "主能力由 320 到 900 需要的週數，上限 1000。舊公式為 P1.3F-3 的每堂 12 點乘以天賦倍率，沒有能力階段，也沒有每週上限。舊規則還可以上更多堂，每週 6 堂、120% 時只要 7 週。",
		"|每週課程|天賦倍率|舊公式|新公式，只上基礎|新公式，最高等級|", "|---|---|---|---|---|"]
	for amount: int in [2, 3]:
		for percent: int in [100, 120, 150, 180]:
			lines.append("|%d 堂|%d%%|%d 週|%s|%s|" % ([amount, percent, ceili(580.0 / (0.12 * percent * amount))] + [TrainingLab.Pick.BASIC, TrainingLab.Pick.HIGHEST].map(func(pick: TrainingLab.Pick) -> String: return _weeks(_flat(320, 1000, amount, pick, percent, 900)))))
	lines.append_array(["", "## 六項能力各自專精", "每週 3 堂，也就是每週上限，達到門檻就上最高等級，只計算核心天賦。每一列都是把全部課程用在這一項能力的結果。"] + _header("人物|能力"))
	for id: String in TrainingLab.MAIN:
		for ability: String in Abilities.IDS:
			lines.append(_formula_row("%s|%s" % [_catalog.artists[id].name, Abilities.NAMES[ability]], id, ability, _lab.kit(id, IDLE[id]), 3, TrainingLab.Pick.HIGHEST))
	for setup: Array in [["每週 2 堂基礎課程", 2, TrainingLab.Pick.BASIC], ["每週 3 堂基礎課程", 3, TrainingLab.Pick.BASIC], ["每週 3 堂，達到門檻就上最高等級", 3, TrainingLab.Pick.HIGHEST], ["每週 3 堂，基礎與最高等級交替", 3, TrainingLab.Pick.MIXED]]:
		lines.append_array(["", "## 主能力與天賦：%s" % setup[0]] + _header("人物|天賦"))
		for id: String in TrainingLab.MAIN:
			lines.append(_formula_row("%s|無天賦基準" % _catalog.artists[id].name, id, TrainingLab.MAIN[id], _lab.kit(id, IDLE[id], false), setup[1], setup[2]))
			for kit: Array in KITS:
				lines.append(_formula_row("%s|%s" % [_catalog.artists[id].name, kit[0]], id, TrainingLab.MAIN[id], _lab.kit(id, kit[1 if id == "mu" else 2]), setup[1], setup[2]))
	lines.append("")
	return lines


func _header(first: String) -> Array:
	return ["|%s|%s|%s|到達上限|" % [first, "|".join(TrainingLab.CHECKPOINTS.map(func(week: int) -> String: return "%d 週" % week)), "|".join(TrainingLab.GOALS.map(func(goal: int) -> String: return "到 %d" % goal))],
		"|" + "---|".repeat(first.count("|") + 2 + TrainingLab.CHECKPOINTS.size() + TrainingLab.GOALS.size())]


func _formula_row(label: String, id: String, ability: String, traits: TraitSet, amount: int, pick: TrainingLab.Pick) -> String:
	var potential: Potential = _lab.middle(id)
	var cap: int = potential.caps[ability]
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = potential.start[ability]
	var reached: Dictionary[int, int] = {}
	var values: Array[int] = []
	var capped: int = 0
	for week: int in range(1, TrainingLab.LAST_WEEK + 1):
		for order: int in range(1, amount + 1):
			if growth.value < cap:
				var course: Courses.Course = _lab.best(ability, growth.value, pick, order, TrainingLab.UNLIMITED)
				var lesson: TraitRules.Lesson = TraitRules.Lesson.new()
				lesson.ability = ability
				lesson.value = growth.value
				lesson.order = order
				growth = AbilityRules.train(growth.value, growth.rest, course.gain * TraitRules.percent(_catalog.traits, traits, lesson) * 100, _catalog.courses.stages_from(growth.value), cap)
		for goal: int in TrainingLab.GOALS:
			if growth.value >= goal and not reached.has(goal):
				reached[goal] = week
		capped = week if capped == 0 and growth.value == cap else capped
		if week in TrainingLab.CHECKPOINTS:
			values.append(growth.value)
	return "|%s|%s|%s|%s|" % [label, "|".join(values), _goal_cells(reached, cap), "第 %d 週（%d）" % [capped, cap] if capped else "超過 156 週（%d）" % cap]


func _goal_cells(reached: Dictionary[int, int], cap: int) -> String:
	return "|".join(TrainingLab.GOALS.map(func(goal: int) -> String: return str(reached[goal]) if reached.has(goal) else ("上限不足" if cap < goal else "超過")))


## 固定倍率下，由 value 練到 goal 需要的週數。
func _flat(value: int, cap: int, amount: int, pick: TrainingLab.Pick, percent: int, goal: int) -> int:
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = value
	for week: int in range(1, 1000):
		for order: int in range(1, amount + 1):
			growth = AbilityRules.train(growth.value, growth.rest, _lab.best("sing", growth.value, pick, order, TrainingLab.UNLIMITED).gain * percent * 100, _catalog.courses.stages_from(growth.value), cap)
		if growth.value >= goal:
			return week
	return 0


func _weeks(week: int) -> String:
	return "%d 週" % week if week else "超過 1000 週"


# ---- B 正式經營 ----

func _business_part() -> PackedStringArray:
	var lines: PackedStringArray = ["# B. 遵守正式工作、資金與疲勞的經營", "",
		"以正式結算逐週執行：開局 60,000 元、每週租金 8,000 元、打工每次 5,000 元且每週最多 6 次。排程時疲勞達 50 就先休息，控制資金的方案至少保留 16,000 元，並替當週其餘的課保留基礎課程的費用。付不起高階課程就改上基礎課程，再不夠就不上課。",
		"徵選與作品還沒有實作，因此只有打工收入。各週的能力為主能力，六維平均則為六項的總和。「到 400」到「到達上限」與「練到 900 的費用」一律只看主能力。", ""]
	for id: String in TrainingLab.MAIN:
		var name: String = _catalog.artists[id].name
		var kit: TraitSet = _lab.kit(id, TYPICAL[id])
		var labels: Array = TYPICAL[id].map(func(trait_id: String) -> String: return _catalog.traits.all[trait_id].name)
		for share: int in [50, 70, 85]:
			lines.append_array(["## %s，公司 %d%%" % [name, share], "天賦：核心兩項、%s。" % "、".join(labels)] + _business_header("經營方式"))
			for strategy: Array in STRATEGIES:
				lines.append_array(_business_rows(strategy[0], _run(id, share, kit, strategy), id, strategy[4]))
			lines.append("")
	lines.append_array(["## 天賦差異：公司 %d%%，單項專精" % SHARE] + _business_header("人物與天賦"))
	for id: String in TrainingLab.MAIN:
		lines.append_array(_business_rows("%s，無天賦基準" % _catalog.artists[id].name, _run(id, SHARE, _lab.kit(id, IDLE[id], false), STRATEGIES[4]), id, "main"))
		for kit: Array in KITS:
			lines.append_array(_business_rows("%s，%s" % [_catalog.artists[id].name, kit[0]], _run(id, SHARE, _lab.kit(id, kit[1 if id == "mu" else 2]), STRATEGIES[4]), id, "main"))
	lines.append("")
	lines.append_array(_six_part())
	lines.append_array(_search_part())
	lines.append_array(_limit_part())
	return lines


func _business_header(first: String) -> Array:
	var header: String = "|%s|%s|%s|到達上限|練到 900 的費用|課程費用|打工收入|156 週現金|每點成本|疲勞上課|疲勞停課|沒錢停課|門檻停課|超額停課|發現天賦|結果|" % [first, "|".join(TrainingLab.CHECKPOINTS.map(func(week: int) -> String: return "%d 週" % week)), "|".join(TrainingLab.GOALS.map(func(goal: int) -> String: return "到 %d" % goal))]
	return [header, "|" + "---|".repeat(header.count("|") - 1)]


func _business_rows(label: String, result: TrainingLab.Result, id: String, target: String) -> Array:
	var ability: String = TrainingLab.MAIN[id]
	var cells: Array = TrainingLab.CHECKPOINTS.map(func(week: int) -> String:
		var index: int = TrainingLab.CHECKPOINTS.find(week)
		if index >= result.values.size():
			return "—"
		return str(result.values[index].values().reduce(func(sum: int, value: int) -> int: return sum + value) if target == "all" else result.values[index][ability]))
	return ["|%s|%s|%s|%s|%s|%d|%d|%s|%s|%d|%d|%d|%d|%d|%s|%s|" % [label, "|".join(cells), _goal_cells(result.reached, _lab.middle(id).caps[ability]), "第 %d 週" % result.capped if result.capped else "—", str(result.goal_fees) if result.goal_fees else "—",
		result.fees, result.income, str(result.cash[-1]) if result.cash.size() == TrainingLab.CHECKPOINTS.size() else "—", "%d 元" % (float(result.fees) / result.points) if result.points else "—", result.tired,
		result.stops.get(LedgerEntry.Reason.EXHAUSTED, 0), result.stops.get(LedgerEntry.Reason.NO_CASH, 0), result.stops.get(LedgerEntry.Reason.LOCKED, 0), result.limited,
		"、".join(result.found) if result.found else "無", "第 %d 週破產" % result.bankrupt if result.bankrupt else "撐過 156 週"]]


## strategy 的欄位見 STRATEGIES。
func _run(id: String, share: int, traits: TraitSet, strategy: Array, weeks: int = TrainingLab.LAST_WEEK, starting_cash: int = 0) -> TrainingLab.Result:
	var setup: TrainingLab.Setup = TrainingLab.Setup.new()
	setup.artist = id
	setup.share = share
	setup.traits = traits
	setup.shifts = strategy[1]
	setup.lessons = strategy[2]
	setup.pick = strategy[3]
	setup.targets.assign({"main": [TrainingLab.MAIN[id]], "core": TrainingLab.PAIR[id], "all": Abilities.IDS}[strategy[4]])
	setup.is_careful = strategy[5]
	setup.weeks = weeks
	setup.cash = starting_cash
	return _lab.run(setup)


## 六維平均與專精在各週的六項能力。
func _six_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 六項能力的長期變化", "公司 %d%%，天賦同上。" % SHARE, "|人物|經營方式|週|%s|總和|" % "|".join(Abilities.IDS.map(func(id: String) -> String: return Abilities.NAMES[id])), "|---|---|---|---|---|---|---|---|---|---|"]
	for id: String in TrainingLab.MAIN:
		for strategy: Array in [STRATEGIES[4], STRATEGIES[8], STRATEGIES[9]]:
			var result: TrainingLab.Result = _run(id, SHARE, _lab.kit(id, TYPICAL[id]), strategy)
			for index: int in result.values.size():
				var row: Array = result.values[index].values()
				lines.append("|%s|%s|%d|%s|%d|" % [_catalog.artists[id].name, strategy[0].get_slice("：", 0), TrainingLab.CHECKPOINTS[index], "|".join(Abilities.IDS.map(func(ability: String) -> int: return result.values[index][ability])), row.reduce(func(sum: int, value: int) -> int: return sum + value)])
	lines.append("")
	return lines


## 不同堂數與選課方式到達 900 的時間與費用，用來找有沒有唯一的最佳排程。
func _search_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 有沒有唯一的最佳排程", "江沐禾，6 份打工，天賦同上。每一格為歌藝到達 900 的「週次／當時已經花的課程費用」。排 4 堂以上時，超額的課改為免費休息，因此結果和 3 堂相同。",
		"|公司分成|選課|1 堂|2 堂|3 堂|4 堂|6 堂|", "|---|---|---|---|---|---|---|"]
	for share: int in [50, 70, 85]:
		for pick: TrainingLab.Pick in TrainingLab.Pick.values():
			var cells: Array = [1, 2, 3, 4, 6].map(func(amount: int) -> String:
				var result: TrainingLab.Result = _run("mu", share, _lab.kit("mu", TYPICAL["mu"]), ["", 6, amount, pick, "main", true])
				return "第 %d 週／%d 元" % [result.reached[900], result.goal_fees] if result.reached.has(900) else "超過 156 週")
			lines.append("|%d%%|%s|%s|" % [share, ["只上基礎", "最高級", "基礎與最高級各半"][pick], "|".join(cells)])
	lines.append("")
	return lines


## 最快可以多快：資金無限、最好的天賦、上限 1000，仍然遵守疲勞。
func _limit_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 極限速度", "江沐禾，傳奇天賦 180%，不打工，**資金無限（不是正式遊玩結果）**，仍然遵守疲勞。上限 940。", "|每週安排|4 週|12 週|26 週|到 700|到 850|到 900|", "|---|---|---|---|---|---|---|"]
	for amount: int in [2, 3, 6]:
		var result: TrainingLab.Result = _run("mu", 85, _lab.kit("mu", KITS[4][1]), ["", 0, amount, TrainingLab.Pick.HIGHEST, "main", false], 52, 100000000)
		lines.append("|%d 堂|%s|%s|" % [amount, "|".join(result.values.slice(0, 3).map(func(values: Dictionary) -> int: return values["sing"])), "|".join([700, 850, 900].map(func(goal: int) -> String: return "第 %d 週" % result.reached[goal] if result.reached.has(goal) else "超過 52 週"))])
	lines.append("")
	return lines
