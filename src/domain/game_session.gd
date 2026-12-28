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
	## 課程還沒有開放。
	NOT_OPEN,
	WEEKLY_LIMIT,
	NOT_AUDITIONED,
	## 對方暫時不願意簽約。
	REFUSED,
	## 還沒開始談，或這次談判已經破裂、結束。
	TALKS_CLOSED,
	## 談判今天才破裂或結束，要隔天才能重新接觸。
	TOO_SOON,
	## 不是合法的分成，或和目前的條件相同。
	INVALID_SHARE,
	## 這一輪的反提案次數用完了。
	NO_COUNTERS,
	## 指令依據的是舊的談判進度，例如連點或過期的畫面。
	STALE_TALKS,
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
		initial.candidates[id].potential = AbilityRules.generate(game_catalog.abilities, game_catalog.artists[id].template, seed_value, id)
		initial.candidates[id].traits = TraitRules.generate(game_catalog.traits, game_catalog.artists[id].core_traits, seed_value, id)
		initial.candidates[id].relationship = RelationshipRules.begin(game_catalog.people.persons[id])
	return GameSession.new(game_catalog, initial, SeededRng.new(seed_value))


## 以雙方談定的公司分成簽約。share 必須等於對方目前同意的條件。
func sign_artist(artist_id: String, share: int) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not catalog.artists.has(artist_id):
		return Outcome.UNKNOWN_ARTIST
	if not knows(artist_id, CandidateState.Mark.AUDITIONED):
		return Outcome.NOT_AUDITIONED
	if is_refused(artist_id):
		return Outcome.REFUSED
	var talks: ContractTalks = state.candidates[artist_id].talks
	if not talks.is_open():
		return Outcome.TALKS_CLOSED
	if share != talks.offer():
		return Outcome.INVALID_SHARE
	var contract: Contract = Contract.new()
	contract.terms = talks.terms
	contract.company_share = share
	contract.signed_day = state.prep_day
	contract.promises = promises_to(artist_id)
	# 唯一結算忠誠度的地方。簽約只會成功一次，因此不會重複增加。
	state.artist = ArtistState.begin(artist_id, state.candidates[artist_id].potential, contract, LoyaltyRules.at_signing(catalog.people, share_ceiling(artist_id), share))
	for moment: Traits.Reveal in [Traits.Reveal.AUDITION, Traits.Reveal.SIGNING]:
		TraitRules.reveal(catalog.traits, state.candidates[artist_id], moment)
	state.rival_id = other_artist(artist_id)
	state.phase = GameState.Phase.PLANNING
	progressed.emit()
	return Outcome.OK


## 玩家親口答應過的事，依答應的先後。
func promises_to(artist_id: String) -> Array[String]:
	var result: Array[String] = []
	for event: RelationshipState.Event in state.candidates[artist_id].relationship.events:
		if catalog.people.persons[artist_id].promises.has(event.approach) and not event.approach in result:
			result.append(event.approach)
	return result


## 坐下來談合約。第一次、或關係加深到願意接受更高的分成時，對方會重新開價，次數也重新計算。
## 其他時候都接著上次的進度，次數不會回復。
func open_talks(artist_id: String) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not catalog.artists.has(artist_id):
		return Outcome.UNKNOWN_ARTIST
	if not knows(artist_id, CandidateState.Mark.AUDITIONED):
		return Outcome.NOT_AUDITIONED
	if is_refused(artist_id):
		return Outcome.REFUSED
	var talks: ContractTalks = state.candidates[artist_id].talks
	if talks.is_closed() and talks.moves[-1].day == state.prep_day:
		return Outcome.TOO_SOON
	var before: int = talks.moves.size()
	# 舊條款的這一輪談完之後才改用目前的條款。改用之後不會再變回來，因此最多只會多一次重新開價。
	var is_outdated: bool = talks.is_closed() and talks.terms != catalog.people.current_terms
	if is_outdated or share_ceiling(artist_id) > talks.basis:
		var terms: People.Terms = catalog.people.current()
		if talks.terms != terms.id:
			if talks.is_started():
				talks.basis = _same_level(terms_of(artist_id), terms, talks.basis)
			talks.terms = terms.id
		# 重新開價不會比已經同意過的條件差。
		var offer: int = mini(maxi(talks.offer(), ContractRules.opening(catalog.people, terms, artist_id, state.candidates[artist_id].relationship)), RelationshipRules.share_ceiling(terms, contract_score(artist_id)))
		_add_move(artist_id, ContractTalks.Kind.OPENED, offer)
	elif talks.is_closed():
		_add_move(artist_id, ContractTalks.Kind.REOPENED, talks.offer())
	_review_offer(artist_id, true)
	if talks.moves.size() != before:
		explored.emit()
	return Outcome.OK


## 聽完對方開出的條件。之後回到談判桌時不再重複。
func hear_terms(artist_id: String) -> void:
	var talks: ContractTalks = state.candidates[artist_id].talks
	if state.phase == GameState.Phase.SCOUTING and talks.is_open() and talks.moves[-1].kind == ContractTalks.Kind.OPENED:
		_add_move(artist_id, ContractTalks.Kind.HEARD, talks.offer())
		explored.emit()


## 提出另一個公司分成。高於目前條件時用掉一次機會，低於時為主動讓利，一定會被接受。
## turn 為玩家看到的談判進度（talks.moves.size()），因此連點不會重複提案。回應由 talks.last_reply 取得。
func propose(artist_id: String, share: int, turn: int) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not catalog.artists.has(artist_id):
		return Outcome.UNKNOWN_ARTIST
	if is_refused(artist_id):
		return Outcome.REFUSED
	var talks: ContractTalks = state.candidates[artist_id].talks
	if not talks.is_open():
		return Outcome.TALKS_CLOSED
	if turn != talks.moves.size():
		return Outcome.STALE_TALKS
	if not ContractRules.is_share(terms_of(artist_id), share) or share == talks.offer():
		return Outcome.INVALID_SHARE
	if share > talks.offer() and counters_left(artist_id) == 0:
		return Outcome.NO_COUNTERS
	var move: ContractTalks.Move = ContractRules.respond(terms_of(artist_id).styles[artist_id], catalog.people.patience, talks, share_ceiling(artist_id), share, has_explained_plan(artist_id), state.prep_day)
	if move.kind == ContractTalks.Kind.BROKE:
		# 傷了感情之後，願意保留的條件也可能變低，重新接觸時再決定。
		RelationshipRules.act(catalog.people, artist_id, state.candidates[artist_id].relationship, People.OVERREACH, "talks@%d" % talks.moves.size())
	talks.moves.append(move)
	explored.emit()
	return Outcome.OK


## 玩家決定不談了。條件與剩餘次數都保留，隔天可以重新提起。
func end_talks(artist_id: String) -> Outcome:
	if state.phase != GameState.Phase.SCOUTING:
		return Outcome.WRONG_PHASE
	if not state.candidates.has(artist_id) or not state.candidates[artist_id].talks.is_open():
		return Outcome.TALKS_CLOSED
	_add_move(artist_id, ContractTalks.Kind.ENDED, state.candidates[artist_id].talks.offer())
	explored.emit()
	return Outcome.OK


## 已經聽過對方的條件，而且現在願意談。畫面以此決定要不要顯示談到的分成。
func is_negotiating(artist_id: String) -> bool:
	var talks: ContractTalks = state.candidates[artist_id].talks
	return state.phase == GameState.Phase.SCOUTING and talks.is_open() and talks.moves[-1].kind != ContractTalks.Kind.OPENED and not is_refused(artist_id)


## 這位新人目前談判使用的條款。還沒談過時為新的條款。
func terms_of(artist_id: String) -> People.Terms:
	return catalog.people.terms_of(state.candidates[artist_id].talks)


func counters_left(artist_id: String) -> int:
	return ContractRules.counters_left(catalog.people, state.candidates[artist_id].talks)


## 說明過公司打算怎麼培養對方。
func has_explained_plan(artist_id: String) -> bool:
	return state.candidates[artist_id].relationship.events.any(func(event: RelationshipState.Event) -> bool: return catalog.people.has_tag(event.approach, People.PLAN))


## 舊條款談過的最高點，相當於新條款的哪一級。改用新條款時不歸零，關係先降後升才不會多一次重新開價。
func _same_level(old: People.Terms, new: People.Terms, share: int) -> int:
	for band: People.Band in old.bands:
		if band.company_share == share:
			return RelationshipRules.share_ceiling(new, band.score)
	return 0


func _add_move(artist_id: String, kind: ContractTalks.Kind, offer: int) -> void:
	state.candidates[artist_id].talks.moves.append(ContractTalks.Move.new(state.prep_day, kind, offer))


## 對方同意的條件不會超過現在願意接受的上限。談判中說錯話而降低時，收回一部分。
## 在談判桌上說對話而提高時只記下來，次數不會因此回復。平常相處而提高時不記，下次坐下來就會重新開價。
func _review_offer(artist_id: String, is_at_table: bool) -> void:
	var talks: ContractTalks = state.candidates[artist_id].talks
	var ceiling: int = share_ceiling(artist_id)
	if ceiling != People.REFUSED and talks.offer() > ceiling:
		_add_move(artist_id, ContractTalks.Kind.LOWERED, ContractRules.lowered(terms_of(artist_id), ceiling))
	if is_at_table:
		talks.basis = maxi(talks.basis, ceiling)


## 首月只有兩位新人，簽下一位後另一位加入競爭公司。
func other_artist(artist_id: String) -> String:
	for id: String in catalog.artists:
		if id != artist_id:
			return id
	return ""


## 可以坐下來談合約。能不能談成由關係與談判決定。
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
		return state.candidates[artist_id].potential.start[ability]
	return UNKNOWN


## 玩家目前知道的全部能力。沒揭露的不在裡面。
func known_abilities(artist_id: String) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for ability: String in Abilities.IDS:
		if known_ability(artist_id, ability) != UNKNOWN:
			result[ability] = known_ability(artist_id, ability)
	return result


## 玩家已經知道的天賦，依得知的先後。畫面只能由這裡取得，沒揭露的只知道還有幾項。內容是副本，修改它不影響正式天賦。
func known_traits(artist_id: String) -> Array[Traits.Trait]:
	var result: Array[Traits.Trait] = []
	for id: String in state.candidates[artist_id].known_traits:
		result.append(catalog.traits.all[id].copy())
	return result


func unknown_trait_count(artist_id: String) -> int:
	return state.candidates[artist_id].traits.ids().size() - state.candidates[artist_id].known_traits.size()


## 最近一次結算讓能力增加了多少，只列出有成長的。還沒結算或不是旗下藝人時為空。
func latest_gains(artist_id: String) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	if is_signed(artist_id) and not state.ledger.is_empty():
		var gains: Dictionary[String, int] = report(state.ledger.keys().max()).ability_gains
		for ability: String in gains:
			if gains[ability] > 0:
				result[ability] = gains[ability]
	return result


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
	return RelationshipRules.share_ceiling(terms_of(artist_id), contract_score(artist_id))


## 全部成立才算符合。沒有條件時一律符合。
func meets(conditions: Array[Story.Condition]) -> bool:
	return conditions.all(func(condition: Story.Condition) -> bool: return _holds(condition) == condition.expected)


## 記錄已讀。效果只在第一次讀到時執行，因此重看劇情不會重複獲得任何東西。
## 回傳是否有值得保存的進展。explored 由 StoryPlayer 在玩家的整個動作處理完後發出，自動存檔才不會只存到一半。
func read_step(step: Story.Step) -> bool:
	if state.story.read.has(step.id):
		return false
	state.story.read[step.id] = state.prep_day
	_apply(step.effects, step.id, step.is_at_table)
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
	_apply(option.effects, step.id, step.is_at_table)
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
		Story.ConditionType.OFFER:
			return state.candidates[condition.target].talks.offer() >= condition.at_least
		Story.ConditionType.ASKED:
			var reply: ContractTalks.Move = state.candidates[condition.target].talks.last_reply()
			return reply != null and reply.asked >= condition.at_least
		Story.ConditionType.LAST_MOVE:
			var talks: ContractTalks = state.candidates[condition.target].talks
			return talks.is_started() and talks.moves[-1].kind == condition.move
		Story.ConditionType.TALKS:
			return _is_in_talks(condition)
		Story.ConditionType.LOYALTY:
			return is_signed(condition.target) and state.artist.loyalty >= condition.at_least
		Story.ConditionType.AWAY:
			return days_since_visit(condition.target) >= condition.at_least
	return false


func _is_in_talks(condition: Story.Condition) -> bool:
	var talks: ContractTalks = state.candidates[condition.target].talks
	match condition.talks:
		Story.TalksState.STARTED:
			return talks.is_started()
		Story.TalksState.OPEN:
			return talks.is_open()
		Story.TalksState.CLOSED_TODAY:
			return talks.is_closed() and talks.moves[-1].day == state.prep_day
		Story.TalksState.AGAIN:
			return talks.rounds() > 1
		Story.TalksState.LAST_COUNTER:
			return talks.is_open() and counters_left(condition.target) == 1
		Story.TalksState.FINAL:
			return talks.is_open() and counters_left(condition.target) == 0
		Story.TalksState.STRAINED:
			return talks.is_open() and ContractRules.strain(terms_of(condition.target).styles[condition.target], talks) > 0
		Story.TalksState.BROKEN_BEFORE:
			return talks.moves.any(func(move: ContractTalks.Move) -> bool: return move.kind == ContractTalks.Kind.BROKE)
		Story.TalksState.PLAN_EXPLAINED:
			return has_explained_plan(condition.target)
		Story.TalksState.CANNOT_COVER_RENT:
			return talks.is_started() and ContractRules.cannot_cover_rent(catalog, talks.offer())
		Story.TalksState.SAME_AGAIN:
			return talks.is_started() and talks.this_round().filter(func(move: ContractTalks.Move) -> bool:
				return move.kind == talks.moves[-1].kind and move.day == talks.moves[-1].day).size() > 1
		Story.TalksState.TODAY:
			return talks.is_started() and talks.moves[-1].day == state.prep_day
	return false


func _relationship(condition: Story.Condition) -> RelationshipState:
	return state.candidates[condition.target].relationship


## 劇情只能透過這些效果改變遊戲，不能動用金錢、能力或週次。source 為所在的節點。
func _apply(effects: Array[Story.Effect], source: String, is_at_table: bool = false) -> void:
	for effect: Story.Effect in effects:
		match effect.type:
			Story.EffectType.MARK:
				state.candidates[effect.artist].add(effect.mark)
				if effect.mark == CandidateState.Mark.AUDITIONED:
					TraitRules.reveal(catalog.traits, state.candidates[effect.artist], Traits.Reveal.AUDITION)
			Story.EffectType.REVEAL:
				state.candidates[effect.artist].revealed[effect.ability] = true
			Story.EffectType.ACT:
				RelationshipRules.act(catalog.people, effect.artist, state.candidates[effect.artist].relationship, effect.approach, source)
				if state.candidates[effect.artist].talks.is_open() and state.phase == GameState.Phase.SCOUTING:
					_review_offer(effect.artist, is_at_table)
			Story.EffectType.LEARN:
				state.candidates[effect.artist].facts[effect.fact] = true
			Story.EffectType.START_OVER:
				if can_start_over(effect.artist):
					RelationshipRules.start_over(catalog.people, state.candidates[effect.artist].relationship, _start_over_source())
					if state.candidates[effect.artist].talks.is_open():
						_review_offer(effect.artist, false)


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
		if action.course and not action.course.is_open:
			return Outcome.NOT_OPEN
		counts[action.id] = counts.get(action.id, 0) + 1
		if action.weekly_limit > 0 and counts[action.id] > action.weekly_limit:
			return Outcome.WEEKLY_LIMIT
	return Outcome.OK


## 試算一週，不改變正式狀態。計畫不合法時回傳 null，原因由 check_plan 取得。
func preview(plan: WeekPlan) -> WeekReport:
	if check_plan(plan) != Outcome.OK:
		return null
	return WeekReport.from_ledger(WeekRules.settle(catalog, state, plan).ledger, plan.week)


## 照 plan 執行到 slot 之前，這一格可以選哪些課程，以及各自的結果。同一週較早的課程讓能力達到門檻時，也會反映在這裡。
## 不改變正式狀態。計畫不合法或沒有這一格時為空。
func courses_at(plan: WeekPlan, slot: int) -> Array[CourseOffer]:
	var offers: Array[CourseOffer] = []
	if check_plan(plan) != Outcome.OK or not WeekPlan.has_slot(slot):
		return offers
	var before: GameState = state.copy()
	before.plan = plan.copy()
	var earlier: Array[LedgerEntry] = WeekRules.run_slots(catalog, before, slot)
	for course: Courses.Course in catalog.courses.all:
		if not course.is_open:
			continue
		var entry: LedgerEntry = WeekRules.run_slot(catalog, before.copy(), slot, course.id, earlier)
		var offer: CourseOffer = CourseOffer.new()
		offer.course = course.copy()
		offer.reason = entry.reason
		offer.value = before.artist.abilities[course.ability]
		offer.gain = entry.ability_after - entry.ability_before
		offer.is_partial = offer.can_join() and offer.gain == 0
		offer.is_slowed = catalog.courses.stage_percent(offer.value) < 100 or entry.crossed.any(func(stage: Vector2i) -> bool: return stage.y < 100)
		offer.taken = WeekRules.lessons_taken(earlier, course.ability)
		offer.weekly_limit = catalog.courses.weekly_limit
		offer.is_tired = before.artist.fatigue >= catalog.tired_fatigue
		offers.append(offer)
	return offers


## 照 plan 執行時，每項能力這週安排了幾堂（x）與實際會上幾堂（y），六項都會列出。每週上限見 Courses.weekly_limit。
## 計畫不合法時為空。
func weekly_lessons(plan: WeekPlan) -> Dictionary[String, Vector2i]:
	var result: Dictionary[String, Vector2i] = {}
	var expected: WeekReport = preview(plan)
	if expected == null:
		return result
	for ability: String in Abilities.IDS:
		result[ability] = Vector2i.ZERO
	for entry: LedgerEntry in expected.entries:
		var ability: String = catalog.ability_of(entry.planned_id) if entry.planned_id else ""
		if ability:
			result[ability] += Vector2i(1, int(entry.stat != ""))
	return result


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
