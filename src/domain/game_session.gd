class_name GameSession
extends RefCounted
## 持有當前遊戲狀態，並檢查每個指令是否合法。畫面只透過這裡改變遊戲。

## 完成簽約、結算或關閉週報後發出，此時狀態已更新完畢。排程與預覽不會發出。
signal progressed

enum Outcome {
	OK,
	WRONG_PHASE,
	STALE_WEEK,
	UNKNOWN_ARTIST,
	UNKNOWN_ACTION,
	SLOT_OUT_OF_RANGE,
	EVENT_ONLY,
	WEEKLY_LIMIT,
}

var catalog: Catalog
var state: GameState
var rng: SeededRng


func _init(game_catalog: Catalog, game_state: GameState, game_rng: SeededRng) -> void:
	catalog = game_catalog
	state = game_state
	rng = game_rng


static func new_game(game_catalog: Catalog, seed_value: int) -> GameSession:
	var initial: GameState = GameState.new()
	initial.cash = game_catalog.starting_cash
	return GameSession.new(game_catalog, initial, SeededRng.new(seed_value))


func sign_artist(artist_id: String) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not catalog.artists.has(artist_id):
		return Outcome.UNKNOWN_ARTIST
	state.artist = ArtistState.from_catalog(catalog.artists[artist_id])
	state.phase = GameState.Phase.PLANNING
	progressed.emit()
	return Outcome.OK


## 填入目前這週的排程。填入休息等同清空該格。
func set_slot(slot: int, action_id: String) -> Outcome:
	if state.phase != GameState.Phase.PLANNING:
		return Outcome.WRONG_PHASE
	if not WeekPlan.has_slot(slot):
		return Outcome.SLOT_OUT_OF_RANGE
	var plan: WeekPlan = state.plan.copy()
	if action_id == Catalog.REST:
		plan.slots.erase(slot)
	else:
		plan.slots[slot] = action_id
	var outcome: Outcome = check_plan(plan)
	if outcome == Outcome.OK:
		state.plan = plan
	return outcome


func check_plan(plan: WeekPlan) -> Outcome:
	if state.phase != GameState.Phase.PLANNING:
		return Outcome.WRONG_PHASE
	if plan.week != state.week:
		return Outcome.STALE_WEEK
	var counts: Dictionary[String, int] = {}
	for slot: int in plan.slots:
		if not WeekPlan.has_slot(slot):
			return Outcome.SLOT_OUT_OF_RANGE
		var action: Catalog.Action = catalog.actions.get(plan.slots[slot])
		if action == null:
			return Outcome.UNKNOWN_ACTION
		if action.event_only:
			return Outcome.EVENT_ONLY
		counts[action.id] = counts.get(action.id, 0) + 1
		if action.weekly_limit > 0 and counts[action.id] > action.weekly_limit:
			return Outcome.WEEKLY_LIMIT
	return Outcome.OK


## 試算一週，不改變正式狀態。計畫不合法時回傳 null，原因由 check_plan 取得。
func preview(plan: WeekPlan) -> WeekReport:
	if check_plan(plan) != Outcome.OK:
		return null
	return WeekReport.from_ledger(WeekRules.settle(catalog, state, plan).ledger, plan.week)


func commit_week(plan: WeekPlan) -> Outcome:
	var outcome: Outcome = check_plan(plan)
	if outcome == Outcome.OK:
		state = WeekRules.settle(catalog, state, plan)
		progressed.emit()
	return outcome


## 尚未結算的週次回傳 null。
func report(week: int) -> WeekReport:
	return WeekReport.from_ledger(state.ledger, week)


## 看完週報後進入下一週，或結束遊戲。
func close_report() -> Outcome:
	if state.phase != GameState.Phase.REPORT:
		return Outcome.WRONG_PHASE
	if is_bankrupt() or state.week >= catalog.final_week:
		state.phase = GameState.Phase.FINISHED
	else:
		state.week += 1
		state.plan = WeekPlan.new(state.week)
		state.phase = GameState.Phase.PLANNING
	progressed.emit()
	return Outcome.OK


func is_bankrupt() -> bool:
	return state.debt_weeks > catalog.debt_grace_weeks
