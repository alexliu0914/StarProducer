class_name TrainingLab
extends RefCounted
## 只供平衡模擬：以固定的經營方式走完許多週，並記錄結果。沒有指定候選規則時，每一週都由 GameSession 正式結算。

const CHECKPOINTS: Array[int] = [4, 12, 26, 52, 104, 156]
const GOALS: Array[int] = [400, 550, 600, 700, 850, 900, 950]
const LAST_WEEK: int = 156
const BASIC_COST: int = 1500
## 控制資金的經營方式至少保留兩週租金。
const RESERVE: int = 16000
const MAIN: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}
const PAIR: Dictionary[String, Array] = {"mu": ["sing", "create"], "yuan": ["act", "speech"]}
const UNLIMITED: int = 1 << 40

enum Pick { BASIC, HIGHEST, MIXED }


## 一種經營方式。
class Setup extends RefCounted:
	var artist: String
	var share: int = 70
	var traits: TraitSet
	var shifts: int = 6
	var lessons: int = 2
	var pick: Pick = Pick.BASIC
	## 輪流培養的能力。
	var targets: Array[String] = []
	var is_careful: bool = true
	var weeks: int = LAST_WEEK
	## 0 為正式的開局資金。
	var cash: int = 0
	## 全部課程費用的上限。
	var fee_limit: int = UNLIMITED


## 一次模擬的結果。週次與能力都以主能力為準。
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
	## 全部能力增加的點數。
	var points: int = 0
	var stops: Dictionary[LedgerEntry.Reason, int] = {}
	var limited: int = 0
	var found: Array[String] = []
	var bankrupt: int = 0


var catalog: Catalog = ContentLoader.load_catalog().catalog


## 每項能力的初始值與上限都取範圍的中間值。
func middle(id: String) -> Potential:
	var potential: Potential = Potential.new()
	potential.generation = catalog.abilities.generation
	potential.aptitude = "promising"
	var template: Abilities.Template = catalog.abilities.templates[catalog.artists[id].template]
	for ability: String in Abilities.IDS:
		var span: Abilities.Span = template.spans[ability]
		@warning_ignore("integer_division")
		potential.start[ability] = (span.start_from + span.start_to) / 2
		@warning_ignore("integer_division")
		potential.caps[ability] = (span.cap_from + span.cap_to) / 2
	return potential


## picks 為兩項正面天賦與一項負面特質。
func kit(id: String, picks: Array, has_cores: bool = true) -> TraitSet:
	var traits: TraitSet = TraitSet.new()
	traits.generation = catalog.traits.generation
	traits.cores.assign(catalog.artists[id].core_traits if has_cores else ([] as Array[String]))
	traits.positives.assign(picks.slice(0, 2))
	traits.negative = picks[2]
	return traits


## 這堂課選哪一門。連基礎課程都付不起時為 null。
func best(ability: String, value: int, pick: Pick, order: int, budget: int) -> Courses.Course:
	var result: Courses.Course = null
	for course: Courses.Course in catalog.courses.all:
		if course.ability == ability and value >= course.requires and course.cost <= budget and (result == null or pick == Pick.HIGHEST or pick == Pick.MIXED and order % 2 == 0):
			result = course
	return result


func run(setup: Setup, rules: TrialRules = null) -> Result:
	catalog.final_week = setup.weeks
	var official: Array = catalog.courses.stages.map(func(stage: Courses.Stage) -> int: return stage.percent)
	for index: int in rules.stages.size() if rules else 0:
		catalog.courses.stages[index].percent = rules.stages[index]
	var session: GameSession = Baseline.new_game(catalog, 42)
	StateAccess.set_potential(session.state, setup.artist, middle(setup.artist))
	StateAccess.set_traits(session.state, setup.artist, setup.traits)
	Scout.sign(session, setup.artist, setup.share)
	if setup.cash:
		StateAccess.set_cash(session.state, setup.cash)
	if rules:
		rules.stopped = 0
	var result: Result = Result.new()
	while session.state.phase != GameState.Phase.FINISHED:
		_plan(session, setup, rules, result.fees)
		if session.check_plan(session.state.plan) != GameSession.Outcome.OK:
			push_error("模擬排出不合法的行程")
			break
		if rules:
			rules.settle(catalog, session.state, session.state.plan)
		else:
			session.commit_week(session.state.plan)
		_record(result, session, setup)
		# 只需要這一週的紀錄，清掉才不會越跑越慢。
		var week: int = session.state.week
		session.close_report()
		session.state.ledger.erase(week)
	result.limited = rules.stopped if rules else result.stops.get(LedgerEntry.Reason.WEEKLY_LIMIT, 0)
	catalog.final_week = 4
	for index: int in official.size():
		catalog.courses.stages[index].percent = official[index]
	return result


func _record(result: Result, session: GameSession, setup: Setup) -> void:
	var week: int = session.state.week
	for entry: LedgerEntry in session.state.ledger[week]:
		result.income += entry.income
		if entry.stat:
			result.lessons += 1
			result.tired += int(entry.condition < 100)
			result.fees += entry.expense
			result.points += entry.ability_after - entry.ability_before
		if not entry.reason in [LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.RENT]:
			result.stops[entry.reason] = result.stops.get(entry.reason, 0) + 1
	var candidate: CandidateState = session.state.candidates[setup.artist]
	for trait_id: String in candidate.known_traits:
		var item: Traits.Trait = catalog.traits.all[trait_id]
		if item.kind != Traits.Kind.CORE and not result.found.any(func(text: String) -> bool: return text.begins_with(item.name)):
			result.found.append("%s第 %d 週" % [item.name, week])
	var value: int = StateAccess.artist(session.state).abilities[MAIN[setup.artist]]
	for goal: int in GOALS:
		if value >= goal and not result.reached.has(goal):
			result.reached[goal] = week
			if goal == 900:
				result.goal_fees = result.fees
	if result.capped == 0 and value == candidate.potential.caps[MAIN[setup.artist]]:
		result.capped = week
	if session.is_bankrupt():
		result.bankrupt = week
	elif week in CHECKPOINTS:
		result.values.append(StateAccess.artist(session.state).abilities.duplicate())
		result.cash.append(StateAccess.cash(session.state))


## 只使用排程當下就知道的資訊。疲勞達 50 就先休息，並替當週其餘的課保留基礎課程的費用。
func _plan(session: GameSession, setup: Setup, rules: TrialRules, spent: int) -> void:
	var artist: ArtistState = StateAccess.artist(session.state)
	var caps: Dictionary[String, int] = StateAccess.potential(session.state, setup.artist).caps
	var fatigue: int = artist.fatigue
	var shifts: int = setup.shifts
	var budget: int = UNLIMITED
	if setup.is_careful:
		budget = StateAccess.cash(session.state) + shifts * RevenueShare.company_part(catalog.actions["shift"].gross, artist.contract.company_share) - catalog.rent - RESERVE
	budget = mini(budget, setup.fee_limit - spent)
	# 會被規則擋下的課不收費，因此不必替它保留費用。
	var charged: Array[bool] = []
	var counts: Dictionary[String, int] = {}
	for order: int in setup.lessons:
		var target: String = setup.targets[(order + session.state.week) % setup.targets.size()]
		counts[target] = counts.get(target, 0) + 1
		charged.append(rules.percent_of(counts[target]) > 0 if rules else counts[target] <= catalog.courses.weekly_limit)
	var order: int = 0
	for slot: int in WeekPlan.SLOT_COUNT:
		var action: String = Catalog.REST
		if shifts > 0 and (slot % 3 == 0 or WeekPlan.SLOT_COUNT - slot <= shifts):
			action = "shift"
			shifts -= 1
		elif order < setup.lessons and fatigue < catalog.tired_fatigue:
			var ability: String = setup.targets[(order + session.state.week) % setup.targets.size()]
			var reserve: int = charged.slice(order + 1).count(true) * BASIC_COST
			order += 1
			var course: Courses.Course = best(ability, artist.abilities[ability], setup.pick, order, budget - reserve)
			if course == null:
				course = best(ability, artist.abilities[ability], Pick.BASIC, order, budget)
			if course and artist.abilities[ability] < caps[ability]:
				action = course.id
				if charged[order - 1]:
					budget -= course.cost
		session.set_slot(slot, action)
		fatigue = clampi(fatigue + catalog.actions[action].fatigue, 0, 100)
