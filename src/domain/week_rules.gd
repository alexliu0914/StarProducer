class_name WeekRules
extends RefCounted
## 一週結算的純規則。預覽與正式執行共用 settle，因此結果必定一致。


## 回傳結算後的新狀態，不修改傳入的狀態。plan 必須已通過檢查。
static func settle(catalog: Catalog, before: GameState, plan: WeekPlan) -> GameState:
	var state: GameState = before.copy()
	state.plan = plan.copy()
	var entries: Array[LedgerEntry] = []
	for slot: int in WeekPlan.SLOT_COUNT:
		entries.append(_run_slot(catalog, state, slot, plan.action_at(slot), entries))
	entries.append(_pay_rent(catalog, state))
	entries.make_read_only()
	state.ledger[state.week] = entries
	state.debt_weeks = state.debt_weeks + 1 if state.cash < 0 else 0
	state.phase = GameState.Phase.REPORT
	return state


static func _run_slot(catalog: Catalog, state: GameState, slot: int, planned_id: String, earlier: Array[LedgerEntry]) -> LedgerEntry:
	var artist: ArtistState = state.artist
	var planned: Catalog.Action = catalog.actions[planned_id]
	var reason: LedgerEntry.Reason = _check_slot(catalog, state, planned)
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
	if action.stat:
		var is_tired: bool = artist.fatigue >= catalog.tired_fatigue
		var candidate: CandidateState = state.candidates[artist.id]
		var lesson: TraitRules.Lesson = TraitRules.lesson(earlier, action.stat, artist.abilities[action.stat], is_tired)
		entry.stat = action.stat
		entry.ability_before = artist.abilities[action.stat]
		entry.effect = TraitRules.percent(catalog.traits, candidate.traits, lesson)
		var growth: AbilityRules.Growth = AbilityRules.train(entry.ability_before, artist.rests[action.stat], action.gain_tired if is_tired else action.gain, candidate.potential.caps[action.stat], entry.effect)
		entry.ability_after = growth.value
		entry.rest = growth.rest
		artist.abilities[action.stat] = growth.value
		artist.rests[action.stat] = growth.rest
		# 已經到達上限時沒有成長，也就看不出天賦有沒有作用。
		if entry.ability_after > entry.ability_before or entry.rest > 0:
			TraitRules.learn(catalog.traits, candidate, lesson)
	entry.fatigue_before = artist.fatigue
	entry.fatigue_after = clampi(artist.fatigue + action.fatigue, 0, 100)
	artist.fatigue = entry.fatigue_after
	return entry


static func _check_slot(catalog: Catalog, state: GameState, planned: Catalog.Action) -> LedgerEntry.Reason:
	if planned.id == Catalog.REST:
		return LedgerEntry.Reason.PLANNED
	if state.artist.fatigue >= catalog.exhausted_fatigue:
		return LedgerEntry.Reason.EXHAUSTED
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
