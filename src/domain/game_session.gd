class_name GameSession
extends RefCounted
## 持有當前遊戲狀態，並檢查每個指令是否合法。畫面只透過這裡改變遊戲。

## 完成簽約、結算或關閉週報後發出，此時狀態已更新完畢。排程與預覽不會發出。
signal progressed
## 探索有了值得保存的進展後發出：得到標記、揭露能力或做出選擇。
signal explored

enum Outcome {
	OK,
	WRONG_PHASE,
	STALE_WEEK,
	UNKNOWN_ARTIST,
	UNKNOWN_ACTION,
	SLOT_OUT_OF_RANGE,
	EVENT_ONLY,
	WEEKLY_LIMIT,
	NOT_AUDITIONED,
	## 對方暫時不願意簽約。
	REFUSED,
}

## 還沒揭露的能力。
const UNKNOWN: int = -1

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
	for id: String in game_catalog.artists:
		initial.candidates[id] = CandidateState.new()
		initial.candidates[id].relationship = RelationshipRules.begin(game_catalog.people.persons[id])
	return GameSession.new(game_catalog, initial, SeededRng.new(seed_value))


func sign_artist(artist_id: String) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not catalog.artists.has(artist_id):
		return Outcome.UNKNOWN_ARTIST
	if not knows(artist_id, CandidateState.Mark.AUDITIONED):
		return Outcome.NOT_AUDITIONED
	if is_refused(artist_id):
		return Outcome.REFUSED
	state.artist = ArtistState.from_catalog(catalog.artists[artist_id])
	state.rival_id = other_artist(artist_id)
	state.phase = GameState.Phase.PLANNING
	progressed.emit()
	return Outcome.OK


## 首月只有兩位新人，簽下一位後另一位加入競爭公司。
func other_artist(artist_id: String) -> String:
	for id: String in catalog.artists:
		if id != artist_id:
			return id
	return ""


func can_sign(artist_id: String) -> bool:
	return state.phase == GameState.Phase.SCOUTING and knows(artist_id, CandidateState.Mark.AUDITIONED)


## 評價太低，看完合約也不會答應。這是規則，不論由哪個畫面簽約都一樣。
func is_refused(artist_id: String) -> bool:
	return share_ceiling(artist_id) == People.REFUSED


## 暫時拒絕，而且今天還沒重新拿出誠意。
func can_start_over(artist_id: String) -> bool:
	return state.phase == GameState.Phase.SCOUTING and is_refused(artist_id) \
		and not state.candidates[artist_id].relationship.has_event(_start_over_source())


func _start_over_source() -> String:
	return "start_over@%d" % state.prep_day


func is_signed(artist_id: String) -> bool:
	return state.artist != null and state.artist.id == artist_id


func is_rival(artist_id: String) -> bool:
	return state.rival_id != "" and state.rival_id == artist_id


func knows(artist_id: String, mark: CandidateState.Mark) -> bool:
	return state.candidates.has(artist_id) and state.candidates[artist_id].has(mark)


## 玩家目前看得到的能力值，沒有揭露時為 UNKNOWN。已簽約的藝人全部公開，並反映訓練後的數值。
func known_ability(artist_id: String, ability: String) -> int:
	if is_signed(artist_id):
		return state.artist.abilities[ability]
	if state.candidates.has(artist_id) and state.candidates[artist_id].revealed.has(ability):
		return catalog.artists[artist_id].abilities[ability]
	return UNKNOWN


## 由地圖前往新人所在的地點。只記錄日期，同一天來回多少次都一樣，也不會增加任何好感。
func visit(artist_id: String) -> void:
	if state.phase == GameState.Phase.SCOUTING and state.candidates.has(artist_id) and not state.prep_day in state.candidates[artist_id].visits:
		state.candidates[artist_id].visits.append(state.prep_day)


## 結束今日探索，進入準備期的下一天。不花錢、不過週，也不改變任何關係。
func end_day() -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	state.prep_day += 1
	explored.emit()
	return Outcome.OK


## 讀到這個節點是幾天前。沒讀過時為 -1。
func days_since_read(node: String) -> int:
	return state.prep_day - state.story.read[node] if state.story.read.has(node) else -1


## 今天之前，最近一次拜訪是幾天前。沒有時為 -1。
func days_since_visit(artist_id: String) -> int:
	var earlier: Array = state.candidates[artist_id].visits.filter(func(day: int) -> bool: return day < state.prep_day)
	return -1 if earlier.is_empty() else state.prep_day - earlier[-1]


## 合約評價，0 到 100。不可顯示給玩家。
func contract_score(artist_id: String) -> int:
	return RelationshipRules.score(catalog.people, state.candidates[artist_id].relationship)


## 這位新人目前願意接受的公司分成上限，People.REFUSED 代表暫時拒絕。不可顯示給玩家。
func share_ceiling(artist_id: String) -> int:
	return RelationshipRules.share_ceiling(catalog.people, contract_score(artist_id))


## 全部成立才算符合。沒有條件時一律符合。
func meets(conditions: Array[Story.Condition]) -> bool:
	return conditions.all(func(condition: Story.Condition) -> bool: return _holds(condition) == condition.expected)


## 記錄已讀。效果只在第一次讀到時執行，因此重看劇情不會重複獲得任何東西。
## 回傳是否有值得保存的進展。explored 由 StoryPlayer 在玩家的整個動作處理完後發出，自動存檔才不會只存到一半。
func read_step(step: Story.Step) -> bool:
	if state.story.read.has(step.id):
		return false
	state.story.read[step.id] = state.prep_day
	_apply(step.effects, step.id)
	return not step.effects.is_empty()


## 記住這個節點當時被略過，之後條件成立也不補播。
func skip_step(step: Story.Step) -> void:
	state.story.skipped[step.id] = true


## 記錄選擇。重複選擇時以最近一次為準，效果都可以安全地重複執行。
## 影響關係的選擇只有第一次算數，否則重看劇情就能改寫說過的話。
## 回傳值與 read_step 相同。
func choose(step: Story.Step, option: Story.Option) -> bool:
	if decided_option(step):
		return false
	state.story.choices[step.id] = option.id
	_apply(option.effects, step.id)
	return true


## 影響關係的節點先前已決定的選項。還沒決定，或該選項已從劇情移除時為 null。
func decided_option(step: Story.Step) -> Story.Option:
	if step.is_final:
		for option: Story.Option in step.options:
			if state.story.choices.get(step.id, "") == option.id:
				return option
	return null


func _holds(condition: Story.Condition) -> bool:
	match condition.type:
		Story.ConditionType.MARK:
			return knows(condition.target, condition.mark)
		Story.ConditionType.CHOSE:
			return state.story.choices.get(condition.target, "") == condition.option
		Story.ConditionType.READ:
			return state.story.read.has(condition.target)
		Story.ConditionType.SIGNED:
			return is_signed(condition.target)
		Story.ConditionType.RIVAL:
			return is_rival(condition.target)
		Story.ConditionType.DID:
			return _relationship(condition).did(condition.approach)
		Story.ConditionType.ORDER:
			var first: int = _relationship(condition).first_index(condition.approach)
			var then: int = _relationship(condition).first_index(condition.then)
			return first >= 0 and first < then
		Story.ConditionType.SETBACK:
			return RelationshipRules.history(catalog.people, _relationship(condition)).has_setback
		Story.ConditionType.REPAIRED:
			return RelationshipRules.history(catalog.people, _relationship(condition)).is_repaired()
		Story.ConditionType.RELATION:
			return _relationship(condition).value(condition.axis) >= condition.at_least
		Story.ConditionType.FACT:
			return state.candidates[condition.target].facts.has(condition.fact)
		Story.ConditionType.VISITS:
			return state.candidates[condition.target].visits.size() >= condition.at_least
		Story.ConditionType.PASSED:
			return days_since_read(condition.target) >= condition.at_least
		Story.ConditionType.HURT_BY:
			return state.candidates[condition.target].relationship.last_setback() == condition.approach
		Story.ConditionType.REFUSED:
			return is_refused(condition.target)
		Story.ConditionType.START_OVER:
			return can_start_over(condition.target)
		Story.ConditionType.AWAY:
			return days_since_visit(condition.target) >= condition.at_least
	return false


func _relationship(condition: Story.Condition) -> RelationshipState:
	return state.candidates[condition.target].relationship


## 劇情只能透過這些效果改變遊戲，不能動用金錢、能力或週次。source 為所在的節點。
func _apply(effects: Array[Story.Effect], source: String) -> void:
	for effect: Story.Effect in effects:
		match effect.type:
			Story.EffectType.MARK:
				state.candidates[effect.artist].add(effect.mark)
			Story.EffectType.REVEAL:
				state.candidates[effect.artist].revealed[effect.ability] = true
			Story.EffectType.ACT:
				RelationshipRules.act(catalog.people, effect.artist, state.candidates[effect.artist].relationship, effect.approach, source)
			Story.EffectType.LEARN:
				state.candidates[effect.artist].facts[effect.fact] = true
			Story.EffectType.START_OVER:
				if can_start_over(effect.artist):
					RelationshipRules.start_over(catalog.people, state.candidates[effect.artist].relationship, _start_over_source())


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
