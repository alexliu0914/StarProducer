extends SceneTree
## 開發用：以正式規則模擬 4 到 156 週的培訓，輸出 Markdown。只在模擬中延長週數，不修改任何資料。
## A 為不受資金與疲勞限制的純成長公式，B 為遵守工作、資金與疲勞的正式結算，兩者分開呈現。
## 用法：godot --headless --script res://tools/simulate_courses.gd -- 輸出.md

const CHECKPOINTS: Array[int] = [4, 12, 26, 52, 104, 156]
const GOALS: Array[int] = [400, 550, 600, 700, 850, 900, 950]
const LAST_WEEK: int = 156
const SHARE: int = 70
const BASIC_COST: int = 1500
const MAIN: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}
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

enum Pick { BASIC, HIGHEST, MIXED }
## 名稱、打工次數、課程數、選課方式、培養的能力（main 主能力、core 兩項核心、all 六項輪流）、是否控制資金。
const STRATEGIES: Array[Array] = [
	["低成本長期：每週 2 堂基礎", 6, 2, Pick.BASIC, "main", true],
	["工作優先：每週 1 堂基礎", 6, 1, Pick.BASIC, "main", true],
	["每週 6 堂基礎", 6, 6, Pick.BASIC, "main", true],
	["每週 2 堂最高級", 6, 2, Pick.HIGHEST, "main", true],
	["單項專精：每週 6 堂最高級", 6, 6, Pick.HIGHEST, "main", true],
	["混合：每週 3 堂基礎、3 堂最高級", 6, 6, Pick.MIXED, "main", true],
	["課程優先：2 份打工、9 堂最高級", 2, 9, Pick.HIGHEST, "main", true],
	["天賦優勢：兩項核心能力各 3 堂", 6, 6, Pick.HIGHEST, "core", true],
	["六維平均：六項各 1 堂", 6, 6, Pick.HIGHEST, "all", true],
	["不顧資金：0 份打工、9 堂最高級", 0, 9, Pick.HIGHEST, "main", false],
]

var _catalog: Catalog = ContentLoader.load_catalog().catalog
## 替代方案庚。
var _weak_basics: bool = false


## 一次模擬的結果。
class Result extends RefCounted:
	## 每個檢查週的六項能力。
	var values: Array[Dictionary] = []
	var cash: Array[int] = []
	var reached: Dictionary[int, int] = {}
	var capped: int = 0
	var fees: int = 0
	## 主能力到達 900 時已經花的課程費用。
	var goal_fees: int = 0
	var income: int = 0
	var lessons: int = 0
	var tired: int = 0
	var points: int = 0
	var stops: Dictionary[LedgerEntry.Reason, int] = {}
	var found: Array[String] = []
	var bankrupt: int = 0


func _initialize() -> void:
	var lines: PackedStringArray = ["# 培訓課程的長期模擬", "",
		"由 `tools/simulate_courses.gd` 以正式規則產生，請重新執行工具而不是修改這份文件。規則見 [COURSE_SYSTEM](COURSE_SYSTEM.md)，分析與建議見該文件的「平衡分析」。",
		"正式遊戲仍然只有四週，這裡只在模擬中延長到 156 週。兩位角色的初始能力與上限都取各自範圍的中間值：", "",
		"|人物|" + "|".join(Abilities.IDS.map(func(id: String) -> String: return Abilities.NAMES[id])) + "|", "|---|---|---|---|---|---|---|"]
	for id: String in MAIN:
		var middle: Potential = _middle(id)
		lines.append("|%s|%s|" % [_catalog.artists[id].name, "|".join(Abilities.IDS.map(func(ability: String) -> String: return "%d，上限 %d" % [middle.start[ability], middle.caps[ability]]))])
	lines.append("")
	lines.append_array(_formula_part())
	lines.append_array(_business_part())
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _middle(id: String) -> Potential:
	var potential: Potential = Potential.new()
	potential.generation = _catalog.abilities.generation
	potential.aptitude = "promising"
	var template: Abilities.Template = _catalog.abilities.templates[_catalog.artists[id].template]
	for ability: String in Abilities.IDS:
		var span: Abilities.Span = template.spans[ability]
		@warning_ignore("integer_division")
		potential.start[ability] = (span.start_from + span.start_to) / 2
		@warning_ignore("integer_division")
		potential.caps[ability] = (span.cap_from + span.cap_to) / 2
	return potential


func _kit(id: String, picks: Array, has_cores: bool = true) -> TraitSet:
	var traits: TraitSet = TraitSet.new()
	traits.generation = _catalog.traits.generation
	traits.cores.assign(_catalog.artists[id].core_traits if has_cores else ([] as Array[String]))
	traits.positives.assign(picks.slice(0, 2))
	traits.negative = picks[2]
	return traits


# ---- A 純成長公式 ----

func _formula_part() -> PackedStringArray:
	var lines: PackedStringArray = ["# A. 純成長公式", "",
		"**不是正式遊玩結果。** 假設資金無限、從不疲勞，每堂課都照排程完成，只用來觀察公式。課程之間都有間隔，因此「連上」的天賦不生效。", "",
		"## 新舊公式的速度", "主能力由 320 到 900 需要的週數，上限 1000。舊公式為 P1.3F-3 的每堂 12 點乘以天賦倍率，沒有能力階段。",
		"|每週課程|天賦倍率|舊公式|新公式，只上基礎|新公式，最高等級|", "|---|---|---|---|---|"]
	for amount: int in [2, 6]:
		for percent: int in [100, 120, 150, 180]:
			lines.append("|%d 堂|%d%%|%d 週|%s|%s|" % ([amount, percent, ceili(580.0 / (0.12 * percent * amount))] + [Pick.BASIC, Pick.HIGHEST].map(func(pick: Pick) -> String: return _weeks(_flat(320, 1000, amount, pick, percent, 900)))))
	lines.append_array(["", "## 六項能力各自專精", "每週 6 堂，達到門檻就上最高等級，只計算核心天賦。每一列都是把全部課程用在這一項能力的結果。"] + _header("人物|能力"))
	for id: String in MAIN:
		for ability: String in Abilities.IDS:
			lines.append(_formula_row("%s|%s" % [_catalog.artists[id].name, Abilities.NAMES[ability]], id, ability, _kit(id, IDLE[id]), 6, Pick.HIGHEST))
	for setup: Array in [["每週 2 堂基礎課程", 2, Pick.BASIC], ["每週 6 堂基礎課程", 6, Pick.BASIC], ["每週 6 堂，達到門檻就上最高等級", 6, Pick.HIGHEST], ["每週 6 堂，基礎與最高等級各半", 6, Pick.MIXED]]:
		lines.append_array(["", "## 主能力與天賦：%s" % setup[0]] + _header("人物|天賦"))
		for id: String in MAIN:
			lines.append(_formula_row("%s|無天賦基準" % _catalog.artists[id].name, id, MAIN[id], _kit(id, IDLE[id], false), setup[1], setup[2]))
			for kit: Array in KITS:
				lines.append(_formula_row("%s|%s" % [_catalog.artists[id].name, kit[0]], id, MAIN[id], _kit(id, kit[1 if id == "mu" else 2]), setup[1], setup[2]))
	lines.append("")
	return lines


func _header(first: String) -> Array:
	return ["|%s|%s|%s|到達上限|" % [first, "|".join(CHECKPOINTS.map(func(week: int) -> String: return "%d 週" % week)), "|".join(GOALS.map(func(goal: int) -> String: return "到 %d" % goal))],
		"|" + "---|".repeat(first.count("|") + 2 + CHECKPOINTS.size() + GOALS.size())]


func _formula_row(label: String, id: String, ability: String, traits: TraitSet, amount: int, pick: Pick) -> String:
	var potential: Potential = _middle(id)
	var cap: int = potential.caps[ability]
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = potential.start[ability]
	var reached: Dictionary[int, int] = {}
	var values: Array[int] = []
	var capped: int = 0
	for week: int in range(1, LAST_WEEK + 1):
		for order: int in range(1, amount + 1):
			if growth.value < cap:
				var course: Courses.Course = _best(ability, growth.value, pick, order, 1 << 30)
				var lesson: TraitRules.Lesson = TraitRules.Lesson.new()
				lesson.ability = ability
				lesson.value = growth.value
				lesson.order = order
				growth = AbilityRules.grow(growth.value, growth.rest, AbilityRules.growth_of(course.gain, _catalog.courses.stage_percent(growth.value), TraitRules.percent(_catalog.traits, traits, lesson), 100), cap)
		_mark(reached, growth.value, week)
		capped = week if capped == 0 and growth.value == cap else capped
		if week in CHECKPOINTS:
			values.append(growth.value)
	return "|%s|%s|%s|%s|" % [label, "|".join(values), _goal_cells(reached, cap), "第 %d 週（%d）" % [capped, cap] if capped else "超過 156 週（%d）" % cap]


func _mark(reached: Dictionary[int, int], value: int, week: int) -> void:
	for goal: int in GOALS:
		if value >= goal and not reached.has(goal):
			reached[goal] = week


func _goal_cells(reached: Dictionary[int, int], cap: int) -> String:
	return "|".join(GOALS.map(func(goal: int) -> String: return str(reached[goal]) if reached.has(goal) else ("上限不足" if cap < goal else "超過")))


## 固定倍率下，由 value 練到 goal 需要的週數。
func _flat(value: int, cap: int, amount: int, pick: Pick, percent: int, goal: int) -> int:
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = value
	for week: int in range(1, 1000):
		for order: int in range(1, amount + 1):
			growth = AbilityRules.grow(growth.value, growth.rest, AbilityRules.growth_of(_best("sing", growth.value, pick, order, 1 << 30).gain, _catalog.courses.stage_percent(growth.value), percent, 100), cap)
		if growth.value >= goal:
			return week
	return 0


func _weeks(week: int) -> String:
	return "%d 週" % week if week else "超過 1000 週"


## 這堂課選哪一門。budget 為可以花的錢，連基礎課程都付不起時為 null。
func _best(ability: String, value: int, pick: Pick, order: int, budget: int) -> Courses.Course:
	var result: Courses.Course = null
	for course: Courses.Course in _catalog.courses.all:
		if course.ability == ability and value >= course.requires and course.cost <= budget and (result == null or pick == Pick.HIGHEST or pick == Pick.MIXED and order % 2 == 0):
			result = course
	return result


# ---- B 正式經營 ----

func _business_part() -> PackedStringArray:
	var lines: PackedStringArray = ["# B. 遵守正式工作、資金與疲勞的經營", "",
		"以正式結算逐週執行：開局 60,000 元、每週租金 8,000 元、打工每次 5,000 元且每週最多 6 次。排程時疲勞達 50 就先休息，控制資金的方案至少保留 16,000 元，並替當週其餘的課保留基礎課程的費用。付不起高階課程就改上基礎課程，再不夠就不上課。",
		"徵選與作品還沒有實作，因此只有打工收入。各週的能力為主能力，六維平均則為六項的總和。「到 400」到「到達上限」與「練到 900 的費用」一律只看主能力。", ""]
	for id: String in MAIN:
		var name: String = _catalog.artists[id].name
		var kit: TraitSet = _kit(id, TYPICAL[id])
		var labels: Array = TYPICAL[id].map(func(trait_id: String) -> String: return _catalog.traits.all[trait_id].name)
		for share: int in [50, 70, 85]:
			lines.append_array(["## %s，公司 %d%%" % [name, share], "天賦：核心兩項、%s。" % "、".join(labels)] + _business_header("經營方式"))
			for strategy: Array in STRATEGIES:
				lines.append_array(_business_rows(strategy[0], _run(id, share, kit, strategy), id, strategy[4]))
			lines.append("")
	lines.append_array(["## 天賦差異：公司 %d%%，單項專精" % SHARE] + _business_header("人物與天賦"))
	for id: String in MAIN:
		lines.append_array(_business_rows("%s，無天賦基準" % _catalog.artists[id].name, _run(id, SHARE, _kit(id, IDLE[id], false), STRATEGIES[4]), id, "main"))
		for kit: Array in KITS:
			lines.append_array(_business_rows("%s，%s" % [_catalog.artists[id].name, kit[0]], _run(id, SHARE, _kit(id, kit[1 if id == "mu" else 2]), STRATEGIES[4]), id, "main"))
	lines.append("")
	lines.append_array(_six_part())
	lines.append_array(_search_part())
	lines.append_array(_limit_part())
	lines.append_array(_alternatives_part())
	return lines


func _business_header(first: String) -> Array:
	var header: String = "|%s|%s|%s|到達上限|練到 900 的費用|課程費用|打工收入|156 週現金|每點成本|疲勞上課|疲勞停課|沒錢停課|門檻停課|發現天賦|結果|" % [first, "|".join(CHECKPOINTS.map(func(week: int) -> String: return "%d 週" % week)), "|".join(GOALS.map(func(goal: int) -> String: return "到 %d" % goal))]
	return [header, "|" + "---|".repeat(header.count("|") - 1)]


func _business_rows(label: String, result: Result, id: String, target: String) -> Array:
	var ability: String = MAIN[id]
	var cells: Array = CHECKPOINTS.map(func(week: int) -> String:
		var index: int = CHECKPOINTS.find(week)
		if index >= result.values.size():
			return "—"
		return str(result.values[index].values().reduce(func(sum: int, value: int) -> int: return sum + value) if target == "all" else result.values[index][ability]))
	return ["|%s|%s|%s|%s|%s|%d|%d|%s|%s|%d|%d|%d|%d|%s|%s|" % [label, "|".join(cells), _goal_cells(result.reached, _middle(id).caps[ability]), "第 %d 週" % result.capped if result.capped else "—", str(result.goal_fees) if result.goal_fees else "—",
		result.fees, result.income, str(result.cash[-1]) if result.cash.size() == CHECKPOINTS.size() else "—", "%d 元" % (float(result.fees) / result.points) if result.points else "—", result.tired,
		result.stops.get(LedgerEntry.Reason.EXHAUSTED, 0), result.stops.get(LedgerEntry.Reason.NO_CASH, 0), result.stops.get(LedgerEntry.Reason.LOCKED, 0),
		"、".join(result.found) if result.found else "無", "第 %d 週破產" % result.bankrupt if result.bankrupt else "撐過 156 週"]]


## 依經營方式走完全部週數。資金與疲勞只使用排程當下就知道的資訊。
func _run(id: String, share: int, traits: TraitSet, strategy: Array, weeks: int = LAST_WEEK, starting_cash: int = 0) -> Result:
	_catalog.final_week = weeks
	var session: GameSession = Baseline.new_game(_catalog, 42)
	session.state.candidates[id].potential = _middle(id)
	session.state.candidates[id].traits = traits
	Scout.sign(session, id, share)
	if starting_cash:
		session.state.cash = starting_cash
	var result: Result = Result.new()
	var candidate: CandidateState = session.state.candidates[id]
	while session.state.phase != GameState.Phase.FINISHED:
		var week: int = session.state.week
		if _weak_basics:
			_set_courses("basic", 6 if session.state.artist.abilities[MAIN[id]] >= 600 else 12, BASIC_COST)
		_plan(session, strategy, id)
		session.commit_week(session.state.plan)
		for entry: LedgerEntry in session.state.ledger[week]:
			result.income += entry.income
			if entry.stat:
				result.lessons += 1
				result.tired += int(entry.condition < 100)
				result.fees += entry.expense
				result.points += entry.ability_after - entry.ability_before
			if not entry.reason in [LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.RENT]:
				result.stops[entry.reason] = result.stops.get(entry.reason, 0) + 1
		candidate = session.state.candidates[id]
		for trait_id: String in candidate.known_traits:
			var title: String = _catalog.traits.all[trait_id].name
			if _catalog.traits.all[trait_id].kind != Traits.Kind.CORE and not result.found.any(func(text: String) -> bool: return text.begins_with(title)):
				result.found.append("%s第 %d 週" % [title, week])
		var value: int = session.state.artist.abilities[MAIN[id]]
		if value >= 900 and not result.reached.has(900):
			result.goal_fees = result.fees
		_mark(result.reached, value, week)
		result.capped = week if result.capped == 0 and value == candidate.potential.caps[MAIN[id]] else result.capped
		if week in CHECKPOINTS and not session.is_bankrupt():
			result.values.append(session.state.artist.abilities.duplicate())
			result.cash.append(session.state.cash)
		session.close_report()
	result.bankrupt = session.state.week if session.is_bankrupt() else 0
	_catalog.final_week = 4
	return result


func _plan(session: GameSession, strategy: Array, id: String) -> void:
	var artist: ArtistState = session.state.artist
	var caps: Dictionary[String, int] = session.state.candidates[id].potential.caps
	var fatigue: int = artist.fatigue
	var shifts: int = strategy[1]
	var lessons: int = strategy[2]
	var budget: int = 1 << 30
	if strategy[5]:
		budget = session.state.cash + shifts * RevenueShare.company_part(_catalog.actions["shift"].gross, artist.contract.company_share) - _catalog.rent - 16000
	var targets: Array[String] = []
	targets.assign({"main": [MAIN[id]], "core": ["sing", "create"] if id == "mu" else ["act", "speech"], "all": Abilities.IDS}[strategy[4]])
	var order: int = 0
	for slot: int in WeekPlan.SLOT_COUNT:
		var action: String = Catalog.REST
		if shifts > 0 and (slot % 3 == 0 or WeekPlan.SLOT_COUNT - slot <= shifts):
			action = "shift"
			shifts -= 1
		elif order < lessons and fatigue < _catalog.tired_fatigue:
			# 每週由不同的能力開始，並替之後的課保留基礎課程的費用，錢不夠時才會平均。
			var ability: String = targets[(order + session.state.week) % targets.size()]
			order += 1
			var course: Courses.Course = _best(ability, artist.abilities[ability], strategy[3], order, budget - (lessons - order) * BASIC_COST)
			if course == null:
				course = _best(ability, artist.abilities[ability], Pick.BASIC, order, budget)
			if course and artist.abilities[ability] < caps[ability]:
				action = course.id
				budget -= course.cost
		session.set_slot(slot, action)
		fatigue = clampi(fatigue + _catalog.actions[action].fatigue, 0, 100)


## 六維平均與專精在各週的六項能力。
func _six_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 六項能力的長期變化", "公司 %d%%，天賦同上。" % SHARE, "|人物|經營方式|週|%s|總和|" % "|".join(Abilities.IDS.map(func(id: String) -> String: return Abilities.NAMES[id])), "|---|---|---|---|---|---|---|---|---|---|"]
	for id: String in MAIN:
		for strategy: Array in [STRATEGIES[4], STRATEGIES[7], STRATEGIES[8]]:
			var result: Result = _run(id, SHARE, _kit(id, TYPICAL[id]), strategy)
			for index: int in result.values.size():
				var row: Array = result.values[index].values()
				lines.append("|%s|%s|%d|%s|%d|" % [_catalog.artists[id].name, strategy[0].get_slice("：", 0), CHECKPOINTS[index], "|".join(Abilities.IDS.map(func(ability: String) -> int: return result.values[index][ability])), row.reduce(func(sum: int, value: int) -> int: return sum + value)])
	lines.append("")
	return lines


## 不同堂數與選課方式到達 900 的時間與費用，用來找有沒有唯一的最佳排程。
func _search_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 有沒有唯一的最佳排程", "江沐禾，6 份打工，天賦同上。每一格為歌藝到達 900 的「週次／當時已經花的課程費用」。",
		"|公司分成|選課|2 堂|4 堂|6 堂|8 堂|10 堂|12 堂|", "|---|---|---|---|---|---|---|---|"]
	for share: int in [50, 70, 85]:
		for pick: Pick in Pick.values():
			var cells: Array = [2, 4, 6, 8, 10, 12].map(func(amount: int) -> String:
				var result: Result = _run("mu", share, _kit("mu", TYPICAL["mu"]), ["", 6, amount, pick, "main", true], 104)
				return "第 %d 週／%d 元" % [result.reached[900], result.goal_fees])
			lines.append("|%d%%|%s|%s|" % [share, ["只上基礎", "最高級", "基礎與最高級各半"][pick], "|".join(cells)])
	lines.append("")
	return lines


## 最快可以多快：資金無限、最好的天賦、上限 1000，仍然遵守疲勞。
func _limit_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 極限速度", "江沐禾，傳奇天賦 180%，不打工，**資金無限（不是正式遊玩結果）**，仍然遵守疲勞。上限 940。", "|每週課程上限|4 週|12 週|26 週|到 700|到 850|到 900|", "|---|---|---|---|---|---|---|"]
	for amount: int in [6, 9, 12, 21]:
		var result: Result = _run("mu", 85, _kit("mu", KITS[4][1]), ["", 0, amount, Pick.HIGHEST, "main", false], 52, 100000000)
		lines.append("|%d 堂|%s|%s|" % [amount, "|".join(result.values.slice(0, 3).map(func(values: Dictionary) -> int: return values["sing"])), "|".join([700, 850, 900].map(func(goal: int) -> String: return "第 %d 週" % result.reached[goal] if result.reached.has(goal) else "超過 52 週"))])
	lines.append("")
	return lines


## 只供比較的替代數值，沒有套用到正式資料。
func _alternatives_part() -> PackedStringArray:
	var lines: PackedStringArray = ["## 替代方案的比較", "**只供決定參考，正式數值沒有改變。** 江沐禾，公司 %d%%，天賦同上。己以每週最多 3 堂模擬「同一項能力每週最多 3 堂」。庚在每週開始時依主能力決定基礎課程的成長。" % SHARE,
		"|方案|經營方式|4 週|12 週|26 週|52 週|104 週|到 700|到 850|到 900|課程費用|每點成本|", "|---|---|---|---|---|---|---|---|---|---|---|---|"]
	var stages: Array[Courses.Stage] = _catalog.courses.stages
	var official: Array = stages.map(func(stage: Courses.Stage) -> int: return stage.percent)
	for option: Array in [
		["正式數值", official, 6000, 6, false], ["甲：850 以上放寬為 15%、8%", [120, 110, 100, 75, 50, 25, 15, 8], 6000, 6, false],
		["乙：700 以上放寬為 35%、20%、10%", [120, 110, 100, 75, 50, 35, 20, 10], 6000, 6, false],
		["丙：550 以上收緊為 40%、20%、10%、5%", [120, 110, 100, 75, 40, 20, 10, 5], 6000, 6, false],
		["丁：專業課程改為 4,500 元", official, 4500, 6, false],
		["戊：700 以上收緊為 12%、5%、2%", [120, 110, 100, 75, 50, 12, 5, 2], 6000, 6, false],
		["己：同一項能力每週最多 3 堂", official, 6000, 3, false], ["庚：能力 600 以上時基礎課程成長減半", official, 6000, 6, true],
		["己加庚", official, 6000, 3, true],
	]:
		for index: int in stages.size():
			stages[index].percent = option[1][index]
		_set_courses("professional", 26, option[2])
		_weak_basics = option[4]
		for strategy: Array in [STRATEGIES[0], STRATEGIES[2], STRATEGIES[4]]:
			var limited: Array = strategy.duplicate()
			limited[2] = mini(strategy[2], option[3])
			var result: Result = _run("mu", SHARE, _kit("mu", TYPICAL["mu"]), limited)
			lines.append("|%s|%s|%s|%s|%d|%d 元|" % [option[0], ["每週 2 堂基礎", "每週 6 堂基礎", "每週 6 堂最高級"][[0, 2, 4].find(STRATEGIES.find(strategy))], "|".join(result.values.slice(0, 5).map(func(values: Dictionary) -> int: return values["sing"])), "|".join([700, 850, 900].map(func(goal: int) -> String: return str(result.reached[goal]) if result.reached.has(goal) else "超過")), result.fees, float(result.fees) / result.points])
	return lines


func _set_courses(level: String, gain: int, cost: int) -> void:
	for action: Catalog.Action in _catalog.actions.values():
		if action.course and action.course.level == level:
			action.cost = cost
			action.course.cost = cost
			action.course.gain = gain
