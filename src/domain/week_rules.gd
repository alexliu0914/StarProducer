class_name WeekRules
extends RefCounted
## 一週結算的純規則。預覽與正式執行共用 settle，因此結果必定一致。


## 回傳結算後的新狀態，不修改傳入的狀態。plan 必須已通過檢查。
static func settle(catalog: Catalog, before: GameState, plan: WeekPlan) -> GameState:
	var state: GameState = before.copy()
	state.plan = plan.copy()
	finish_week(catalog, state, run_slots(catalog, state, WeekPlan.SLOT_COUNT))
	return state


## 21 格都執行完之後，付租金、寫入帳本並判斷負債。直接修改 state。
static func finish_week(catalog: Catalog, state: GameState, entries: Array[LedgerEntry]) -> void:
	entries.append(_pay_rent(catalog, state))
	entries.make_read_only()
	state.ledger[state.week] = entries
	state.debt_weeks = state.debt_weeks + 1 if state.cash < 0 else 0
	state.phase = GameState.Phase.REPORT


## 依 state 的行程執行前 count 格，直接修改 state。
static func run_slots(catalog: Catalog, state: GameState, count: int) -> Array[LedgerEntry]:
	var entries: Array[LedgerEntry] = []
	for slot: int in count:
		entries.append(run_slot(catalog, state, slot, state.plan.action_at(slot), entries))
	return entries


## 執行一格，直接修改 state。earlier 為這週更早的紀錄。
static func run_slot(catalog: Catalog, state: GameState, slot: int, planned_id: String, earlier: Array[LedgerEntry]) -> LedgerEntry:
	var artist: ArtistState = state.artist
	var planned: Catalog.Action = catalog.actions[planned_id]
	var reason: LedgerEntry.Reason = _check_slot(catalog, state, planned, earlier)
	var action: Catalog.Action = planned
	if reason != LedgerEntry.Reason.PLANNED:
		action = catalog.actions[Catalog.REST]

	var entry: LedgerEntry = LedgerEntry.new()
	entry.week = state.week
	entry.slot = slot
	entry.reason = reason
	entry.planned_id = planned_id
	entry.action_id = action.id
	entry.expense = action.cost
	entry.income = RevenueShare.company_part(action.gross, artist.contract.company_share)
	entry.artist_income = RevenueShare.artist_part(action.gross, artist.contract.company_share)
	state.cash += entry.income - entry.expense
	entry.cash_after = state.cash

	# 訓練量看動作前的疲勞，因此先成長再改變疲勞。
	if action.course:
		var course: Courses.Course = action.course
		var is_tired: bool = artist.fatigue >= catalog.tired_fatigue
		var candidate: CandidateState = state.candidates[artist.id]
		var lesson: TraitRules.Lesson = TraitRules.lesson(earlier, course.ability, artist.abilities[course.ability], is_tired)
		entry.stat = course.ability
		entry.ability_before = artist.abilities[course.ability]
		entry.formula = LedgerEntry.Formula.SEGMENTED
		entry.gain = course.gain
		entry.stage = catalog.courses.stage_percent(entry.ability_before)
		entry.effect = TraitRules.percent(catalog.traits, candidate.traits, lesson)
		entry.condition = course.tired_percent if is_tired else 100
		var growth: AbilityRules.Growth = AbilityRules.train(entry.ability_before, artist.rests[course.ability], entry.gain * entry.effect * entry.condition,
			catalog.courses.stages_from(entry.ability_before), candidate.potential.caps[course.ability])
		entry.crossed = growth.crossed
		entry.ability_after = growth.value
		entry.rest = growth.rest
		artist.abilities[course.ability] = growth.value
		artist.rests[course.ability] = growth.rest
		# 沒有成長空間的課程不會執行，因此執行的課程一定有成長，至少是零頭。
		TraitRules.learn(catalog.traits, candidate, lesson)
	entry.fatigue_before = artist.fatigue
	entry.fatigue_after = clampi(artist.fatigue + action.fatigue, 0, 100)
	artist.fatigue = entry.fatigue_after
	return entry


## 這週已經成功上了幾堂這項能力的課。改成休息的課不計算，不同等級一起計算。
static func lessons_taken(earlier: Array[LedgerEntry], ability: String) -> int:
	var count: int = 0
	for entry: LedgerEntry in earlier:
		count += int(entry.stat == ability)
	return count


static func _check_slot(catalog: Catalog, state: GameState, planned: Catalog.Action, earlier: Array[LedgerEntry]) -> LedgerEntry.Reason:
	if planned.id == Catalog.REST:
		return LedgerEntry.Reason.PLANNED
	if state.artist.fatigue >= catalog.exhausted_fatigue:
		return LedgerEntry.Reason.EXHAUSTED
	if planned.course:
		var value: int = state.artist.abilities[planned.course.ability]
		# 沒有成長空間時，不必再告訴玩家一個永遠達不到的門檻。
		if value >= state.candidates[state.artist.id].potential.caps[planned.course.ability]:
			return LedgerEntry.Reason.CAPPED
		if lessons_taken(earlier, planned.course.ability) >= catalog.courses.weekly_limit:
			return LedgerEntry.Reason.WEEKLY_LIMIT
		if value < planned.course.requires:
			return LedgerEntry.Reason.LOCKED
	# 免費動作在負債時仍可執行。
	if planned.cost > 0 and state.cash < planned.cost:
		return LedgerEntry.Reason.NO_CASH
	return LedgerEntry.Reason.PLANNED


static func _pay_rent(catalog: Catalog, state: GameState) -> LedgerEntry:
	var entry: LedgerEntry = LedgerEntry.new()
	entry.week = state.week
	entry.reason = LedgerEntry.Reason.RENT
	entry.action_id = LedgerEntry.RENT_SOURCE
	entry.expense = catalog.rent
	state.cash -= catalog.rent
	entry.cash_after = state.cash
	return entry
