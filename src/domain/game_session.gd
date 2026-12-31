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
	## 行程、階段或公司的狀況和玩家確認的預覽不同，要重新預覽。
	STALE_PREVIEW,
}

## 還沒揭露的能力。
const UNKNOWN: int = -1

var catalog: Catalog
var state: GameState
var rng: SeededRng

## 以下是正式劇情與目前播放到哪裡，不寫入存檔，也不可交給外部。外部取得的都是副本。
var _story: Story
var _is_story_closed: bool = false
var _scene: Story.Scene
var _step: Story.Step
## 目前的節點已經顯示。為 false 時剛走到，還沒決定要顯示或略過。
var _is_shown: bool = false
var _exit: String = ""
var _playback: int = 0


func _init(game_catalog: Catalog, game_state: GameState, game_rng: SeededRng) -> void:
	catalog = game_catalog
	state = game_state
	rng = game_rng


static func new_game(game_catalog: Catalog, seed_value: int) -> GameSession:
	var initial: GameState = GameState.new()
	initial.frame = GameFrame.of(game_catalog)
	initial.cash = initial.frame.starting_cash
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
				talks.basis = _same_level(_terms_of(artist_id), terms, talks.basis)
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
	if not ContractRules.is_share(_terms_of(artist_id), share) or share == talks.offer():
		return Outcome.INVALID_SHARE
	if share > talks.offer() and counters_left(artist_id) == 0:
		return Outcome.NO_COUNTERS
	var move: ContractTalks.Move = ContractRules.respond(_terms_of(artist_id).styles[artist_id], catalog.people.patience, talks, share_ceiling(artist_id), share, has_explained_plan(artist_id), state.prep_day)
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


## 這位新人目前談判使用的條款。還沒談過時為新的條款。內容是副本，修改它不影響正式條款。
func terms_of(artist_id: String) -> People.Terms:
	return _terms_of(artist_id).copy()


## 正式的條款。規則會頻繁使用，因此不複製，也不可交給外部。
func _terms_of(artist_id: String) -> People.Terms:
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
		_add_move(artist_id, ContractTalks.Kind.LOWERED, ContractRules.lowered(_terms_of(artist_id), ceiling))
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
	return RelationshipRules.share_ceiling(_terms_of(artist_id), contract_score(artist_id))


## 全部成立才算符合。沒有條件時一律符合。
func meets(conditions: Array[Story.Condition]) -> bool:
	return conditions.all(func(condition: Story.Condition) -> bool: return _holds(condition) == condition.expected)


## 交給這一局使用的正式劇情，在建立或讀取遊戲時由 GameService 指定。播放到一半的場景隨即失效。
## 沒有劇情的 GameSession 只用來檢查規則，一律拒絕已讀、略過與選擇。
func use_story(story: Story) -> void:
	_stop_scene()
	_story = story
	_is_story_closed = false


## 關閉這一局時呼叫。之後不能再播放劇情，因此還開著的舊畫面不能改變任何內容，只能查詢已經顯示的節點。
func close_story() -> void:
	_stop_scene()
	_is_story_closed = true


func _stop_scene() -> void:
	_playback += 1
	_scene = null
	_step = null


## 從場景的起點開始播放，先前播放到一半的場景隨即失效。回傳這次播放的編號，見 is_playing。
## 目前的節點只能由這裡開始，再依正式節點前進，因此沒有辦法直接指定。不寫入存檔。
func start_scene(scene_id: String) -> int:
	_stop_scene()
	_scene = _story.scenes.get(scene_id) if _story and not _is_story_closed else null
	_step = _scene.steps[0] if _scene else null
	_is_shown = false
	_exit = ""
	return _playback


## 這次播放還有效：沒有開始另一個場景，這一局也還沒關閉。
func is_playing(playback: int) -> bool:
	return playback == _playback


## 目前的節點，可能還沒讀到。場景結束後為空字串。
func current_step_id() -> String:
	return _step.id if _step else ""


## 任何一個節點。內容是副本。沒有時為 null。
func step_copy(step_id: String) -> Story.Step:
	var step: Story.Step = _official_step(step_id)
	return step.copy() if step else null


func current_scene_id() -> String:
	return _scene.id if _scene else ""


## 目前場景發生的地點，見 Story.Scene.place。
func current_place() -> String:
	return _scene.place if _scene else ""


## 場景結束後要去的畫面，見 Story.EXITS。
func scene_exit() -> String:
	return _exit


## 任何一個場景。內容是包含全部節點的副本，只需要 ID 或地點時不要使用。沒有時為 null。
func scene_copy(scene_id: String) -> Story.Scene:
	return _story.scenes[scene_id].copy() if _story and _story.scenes.has(scene_id) else null


## 玩家正停在這個節點，而且還沒決定。重看已經決定的關係選擇時不再詢問。
func is_waiting_for_choice(step_id: String) -> bool:
	return _is_at(step_id) and not _step.options.is_empty() and Story.decided_in(_step, state.story) == null


## 玩家停在這個節點時可以選的選項，不含條件不符的。內容是副本。
func options_at(step_id: String) -> Array[Story.Option]:
	var result: Array[Story.Option] = []
	if _is_at(step_id):
		for option: Story.Option in _step.options:
			if meets(option.when):
				result.append(option.copy())
	return result


## 記錄已讀，只接受依規則剛走到、而且不該略過的節點。效果只在第一次讀到時執行，因此重看劇情不會重複獲得任何東西。
## 回傳是否有值得保存的進展。explored 由 StoryPlayer 在玩家的整個動作處理完後發出，自動存檔才不會只存到一半。
func read_step(step_id: String) -> bool:
	if not _is_arriving(step_id) or _is_passed_over(_step):
		return false
	_is_shown = true
	var is_new: bool = not state.story.read.has(step_id)
	if is_new:
		state.story.read[step_id] = state.prep_day
		_apply(_step.effects, step_id, _step.is_at_table)
	if _step.options.is_empty():
		_decide_following()
	return is_new and not _step.effects.is_empty()


## 略過剛走到的節點，直接前往它的下一個。依規則不該略過時不做任何事，並回傳 false。
func skip_step(step_id: String) -> bool:
	if not _is_arriving(step_id) or not _is_passed_over(_step):
		return false
	_remember_skip(_step)
	_move_on(_step.next, _step.exit)
	return true


## 看完目前的節點，前往下一個。等待選擇時不能離開，必須使用 choose。回傳是否離開。
func leave_step(step_id: String) -> bool:
	if not _is_at(step_id) or is_waiting_for_choice(step_id):
		return false
	var decided: Story.Option = Story.decided_in(_step, state.story)
	if decided:
		_move_on(decided.next, decided.exit)
	else:
		_move_on(_step.next, _step.exit)
	return true


## 選擇目前節點的一個選項，然後前往它的下一個節點。只接受 ID：節點必須是玩家正在等待選擇的那一個，
## 選項由正式劇情重新查找，條件此刻也要成立。任何一項不符時什麼都不改變，並回傳 false。
## 影響關係的選擇只有第一次算數，否則重看劇情就能改寫說過的話。其他選擇重看時可以改變，以最近一次為準。
func choose(step_id: String, option_id: String) -> bool:
	if not is_waiting_for_choice(step_id):
		return false
	for option: Story.Option in _step.options:
		if option.id == option_id and meets(option.when):
			state.story.choices[step_id] = option_id
			_apply(option.effects, step_id, _step.is_at_table)
			_move_on(option.next, option.exit)
			return true
	return false


## 影響關係的節點先前已決定的選項。內容是副本。還沒決定，或該選項已從劇情移除時為 null。
func decided_option(step_id: String) -> Story.Option:
	var step: Story.Step = _official_step(step_id)
	var decided: Story.Option = Story.decided_in(step, state.story) if step else null
	return decided.copy() if decided else null


func _official_step(step_id: String) -> Story.Step:
	return _story.find_step(step_id) if _story else null


## 這個節點正顯示在玩家面前。
func _is_at(step_id: String) -> bool:
	return _step != null and _is_shown and _step.id == step_id


## 依規則剛走到這個節點，還沒決定要顯示或略過。
func _is_arriving(step_id: String) -> bool:
	return _step != null and not _is_shown and _step.id == step_id


## 前往正式節點指定的下一處：其他畫面、同一場景的節點，或接續的場景。都沒有時場景結束。
func _move_on(next: String, next_exit: String) -> void:
	_is_shown = false
	_step = null
	if next_exit:
		_exit = next_exit
		return
	_step = _find_in_scene(next)
	if _step == null and _scene.next_scene:
		_scene = _story.scenes[_scene.next_scene]
		_step = _scene.steps[0]


## 場景結束或前往其他畫面時為 null。
func _find_in_scene(step_id: String) -> Story.Step:
	for step: Story.Step in _scene.steps:
		if step.id == step_id:
			return step
	return null


## 會留下記憶的場景只發生一次，之後都照當時的樣子重演：讀過的照播，當時略過的仍然略過。
## 否則離開再重來時，條件或選擇的改變會讓玩家把每條路線的效果都拿一遍。
func _is_passed_over(step: Story.Step) -> bool:
	var was_read: bool = state.story.read.has(step.id)
	if step.once and was_read:
		return true
	if _scene.is_remembered and (was_read or state.story.skipped.has(step.id)):
		return not was_read
	return not meets(step.when)


## 顯示一句時，就決定後面接著要略過哪些。玩家在這裡離開再回來，不會因為情況改變而多看到另一種說法。
func _decide_following() -> void:
	var following: Story.Step = _find_in_scene(_step.next)
	while _scene.is_remembered and following and not state.story.read.has(following.id) and _is_passed_over(following):
		_remember_skip(following)
		following = _find_in_scene(following.next)


## 記住這個節點當時被略過，之後條件成立也不補播。
func _remember_skip(step: Story.Step) -> void:
	if _scene.is_remembered and not state.story.read.has(step.id):
		state.story.skipped[step.id] = true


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
			return talks.is_open() and ContractRules.strain(_terms_of(condition.target).styles[condition.target], talks) > 0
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
## 只看新排入的行程，其他格子有沒有問題不影響這一格能不能改，因此舊行程可以一格一格修正，見 _placement。
## 不是 OK 時行程完全不變。
func set_slot(slot: int, action_id: String) -> Outcome:
	var outcome: Outcome = check_slot(slot, action_id)
	if outcome != Outcome.OK:
		return outcome
	if action_id == Catalog.REST:
		state.plan.slots.erase(slot)
	else:
		state.plan.slots[slot] = action_id
	return outcome


## set_slot 會不會接受，不改變行程。試排時使用，因此與 set_slot 永遠一致。
func check_slot(slot: int, action_id: String) -> Outcome:
	return _placement(state.plan, slot, action_id) if state.phase == GameState.Phase.PLANNING else Outcome.WRONG_PHASE


## 把每一個不符合排程限制的格子改為休息，其他格子不動。回傳修正的格數，沒有問題或不在排程階段時為 0。
## 超過每週上限的行程只清掉依先後超過的格子。同一項能力超過每週堂數的課可以結算，不會被清掉。
func repair_plan() -> int:
	if state.phase != GameState.Phase.PLANNING:
		return 0
	var problems: Array[PlanProblem] = plan_problems(state.plan)
	for problem: PlanProblem in problems:
		state.plan.slots.erase(problem.slot)
	return problems.size()


## action_id 能不能排進 plan 的這一格。set_slot 與選項的查詢都使用這裡，兩者才會一致。
## 接受的情況：改成休息；這一格原本就是它；或它本身可以排（存在、不是事件專用、課程已開放），而且排入之後沒有超過它的每週上限。
## 沒有比較修改前後有幾個問題，所以不能用新的問題換掉舊的，被接受的修改也不會讓有問題的格子變多。
func _placement(plan: WeekPlan, slot: int, action_id: String) -> Outcome:
	if not WeekPlan.has_slot(slot):
		return Outcome.SLOT_OUT_OF_RANGE
	if action_id == Catalog.REST or plan.action_at(slot) == action_id:
		return Outcome.OK
	# 這一格現在排的不是它，所以其他格的數量加上這一格就是排入之後的格數。
	var count: int = 1
	for other: int in WeekPlan.SLOT_COUNT:
		count += int(plan.action_at(other) == action_id)
	return _check_action(catalog.actions.get(action_id), count)


## 試算某一格的選項時實際會執行的行程：有問題的格子不會執行，當成休息，等於 repair_plan 之後的結果。
## 整份行程不能使用（不在排程階段、別週的行程、格子超出範圍）時為 null。
func _executable(plan: WeekPlan) -> WeekPlan:
	if state.phase != GameState.Phase.PLANNING or plan.week != state.week or not _has_valid_slots(plan):
		return null
	var result: WeekPlan = plan.copy()
	for problem: PlanProblem in plan_problems(plan):
		result.slots.erase(problem.slot)
	return result


func check_plan(plan: WeekPlan) -> Outcome:
	if state.phase != GameState.Phase.PLANNING:
		return Outcome.WRONG_PHASE
	if plan.week != state.week:
		return Outcome.STALE_WEEK
	if not _has_valid_slots(plan):
		return Outcome.SLOT_OUT_OF_RANGE
	var problems: Array[PlanProblem] = plan_problems(plan)
	return Outcome.OK if problems.is_empty() else problems[0].reason


## 行程中每一個不符合排程限制的格子與原因，依格子先後。能不能結算由 check_plan 決定，兩者使用同一組規則。
## 週次不符或格子超出範圍時整份行程都不能使用，不屬於任何一格的問題，因此為空，原因由 check_plan 取得。
## 同一項能力超過每週堂數的課可以結算，不在這裡，見 weekly_lessons。
func plan_problems(plan: WeekPlan) -> Array[PlanProblem]:
	var result: Array[PlanProblem] = []
	if plan.week != state.week or not _has_valid_slots(plan):
		return result
	var counts: Dictionary[String, int] = {}
	for slot: int in WeekPlan.SLOT_COUNT:
		var action_id: String = plan.action_at(slot)
		counts[action_id] = counts.get(action_id, 0) + 1
		var reason: Outcome = _check_action(catalog.actions.get(action_id), counts[action_id])
		if reason != Outcome.OK:
			var problem: PlanProblem = PlanProblem.new()
			problem.slot = slot
			problem.action_id = action_id
			problem.reason = reason
			result.append(problem)
	return result


## count 為這週到這一格為止，同一個行程排了幾格。
func _check_action(action: Catalog.Action, count: int) -> Outcome:
	if action == null:
		return Outcome.UNKNOWN_ACTION
	if action.event_only:
		return Outcome.EVENT_ONLY
	if action.course and not action.course.is_open:
		return Outcome.NOT_OPEN
	if action.weekly_limit > 0 and count > action.weekly_limit:
		return Outcome.WEEKLY_LIMIT
	return Outcome.OK


func _has_valid_slots(plan: WeekPlan) -> bool:
	return plan.slots.keys().all(WeekPlan.has_slot)


## 試算一週，不改變正式狀態。計畫不合法時回傳 null，原因由 check_plan 取得。
func preview(plan: WeekPlan) -> WeekReport:
	var expected: WeekOutlook = outlook(plan)
	return expected.report if expected else null


## 試算一週之後公司的處境，包含負債與破產。不改變正式狀態。計畫不合法時回傳 null。
func outlook(plan: WeekPlan) -> WeekOutlook:
	return _outlook_of(WeekRules.settle(catalog, state, plan)) if check_plan(plan) == Outcome.OK else null


## 把還沒修正的格子當成休息時這一週的處境，供逐格修正途中的試排使用。行程沒有問題時與 outlook 相同。
## 這是估算，不代表可以結算：能不能結算只看 check_plan，正式的試算只有 outlook 與 preview。
## 不改變傳入的行程與正式狀態。整份行程不能使用時回傳 null。
func estimate(plan: WeekPlan) -> WeekOutlook:
	var usable: WeekPlan = _executable(plan)
	return outlook(usable) if usable else null


## 目前這一週結算後的處境，供週報與遊戲結束時使用。這週還沒結算時回傳 null。
func settled_outlook() -> WeekOutlook:
	return _outlook_of(state) if state.ledger.has(state.week) else null


## settled 為剛結算完的狀態。
func _outlook_of(settled: GameState) -> WeekOutlook:
	var result: WeekOutlook = WeekOutlook.new()
	result.report = WeekReport.from_ledger(settled.ledger, settled.week, catalog.tired_fatigue)
	result.debt_weeks = settled.debt_weeks
	result.is_bankrupt = _is_bankrupt(settled)
	result.is_final = _is_final(settled)
	result.is_next_debt_fatal = not result.is_final and _exceeds_grace(settled, settled.debt_weeks + 1)
	return result


## 目前操作的藝人。簽約前為空字串。日後可以切換藝人時，只需要更換這裡的來源。
func active_artist_id() -> String:
	return state.artist.id if state.artist else ""


## 目前操作的藝人現在的疲勞。簽約前為 0。
func active_fatigue() -> int:
	return state.artist.fatigue if state.artist else 0


## 目前這週的行程。內容是副本，修改它不影響正式行程，要修改使用 set_slot。不在排程階段時為這一週的空行程。
func current_plan() -> WeekPlan:
	return state.plan.copy() if state.phase == GameState.Phase.PLANNING else WeekPlan.new(state.week)


## 這週排了哪些活動，各幾格，加總一定是 21。課程合併為 Catalog.Action.COURSE 並排在最前，休息包含空格並排在最後。沒有的不列出。
func plan_counts(plan: WeekPlan) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for slot: int in WeekPlan.SLOT_COUNT:
		var id: String = plan.action_at(slot)
		var action: Catalog.Action = catalog.actions.get(id)
		var kind: String = Catalog.Action.COURSE if action and action.course else id
		found[kind] = found.get(kind, 0) + 1
	# 依資料的順序列出，已經不存在的行程接在後面。
	var others: Array = (catalog.actions.keys() + found.keys()).filter(func(id: String) -> bool: return id != Catalog.REST)
	var counts: Dictionary[String, int] = {}
	for kind: String in [Catalog.Action.COURSE] + others + [Catalog.REST]:
		if found.has(kind):
			counts[kind] = found[kind]
	return counts


## 照 plan 執行到 slot 之前，這一格可以選哪些非課程活動，以及各自的結果。只列出玩家可以自行安排的，課程見 courses_at。
## 不改變正式狀態。整份行程不能使用或沒有這一格時為空。
## 行程有不符合限制的格子時仍然回答，玩家才能逐格修正：那些格子當成休息來試算，能不能排入與 set_slot 相同。
func activities_at(plan: WeekPlan, slot: int) -> Array[ActivityOffer]:
	var offers: Array[ActivityOffer] = []
	var usable: WeekPlan = _executable(plan)
	if usable == null or not WeekPlan.has_slot(slot):
		return offers
	var before: GameState = state.copy()
	before.plan = usable
	var stuck: Array[PlanProblem] = plan_problems(plan).filter(func(problem: PlanProblem) -> bool: return problem.slot == slot)
	var earlier: Array[LedgerEntry] = WeekRules.run_slots(catalog, before, slot)
	for action: Catalog.Action in catalog.actions.values():
		if action.course or action.event_only or not action.is_offered:
			continue
		var offer: ActivityOffer = ActivityOffer.new()
		offer.id = action.id
		offer.name = action.name
		offer.cost = action.cost
		# 這一格現在排的就是它、而且有問題時，照實回答那個問題，不說成可以排。
		offer.outcome = stuck[0].reason if not stuck.is_empty() and stuck[0].action_id == action.id else _placement(plan, slot, action.id)
		offer.weekly_limit = action.weekly_limit
		offer.used = range(WeekPlan.SLOT_COUNT).filter(func(other: int) -> bool: return other != slot and plan.action_at(other) == action.id).size()
		if offer.can_plan():
			var entry: LedgerEntry = WeekRules.run_slot(catalog, before.copy(), slot, action.id, earlier)
			offer.reason = entry.reason
			offer.income = entry.income
			offer.fatigue_before = entry.fatigue_before
			offer.fatigue_after = entry.fatigue_after
		offers.append(offer)
	return offers


## 這一格為什麼改成休息。report 可以是預覽或週報，兩者的說明相同。照常執行或沒有這一格時為空字串。
func explain_interruption(report: WeekReport, slot: int) -> String:
	for entry: LedgerEntry in report.interrupted:
		if entry.slot == slot:
			var action: Catalog.Action = catalog.actions[entry.planned_id]
			return LedgerWords.interruption(entry.reason, action.cost, action.course, _ability_before(report, slot, catalog.ability_of(action.id)), catalog.courses.weekly_limit)
	return ""


## 執行這一格之前的能力。改成休息的課不記錄能力，因此由同一週稍早的課、之前的帳本與初始能力依序找出最近一次的數值。
func _ability_before(report: WeekReport, slot: int, ability: String) -> int:
	if ability.is_empty():
		return 0
	for index: int in range(slot - 1, -1, -1):
		if report.entries[index].stat == ability:
			return report.entries[index].ability_after
	for week: int in range(report.week - 1, 0, -1):
		for index: int in range(WeekPlan.SLOT_COUNT - 1, -1, -1):
			var entry: LedgerEntry = state.ledger[week][index]
			if entry.stat == ability:
				return entry.ability_after
	return state.candidates[state.artist.id].potential.start[ability]


## 這週上過課的能力各自成長了多少，包含等級與新解鎖的課程。report 可以是預覽或週報。依 Abilities.IDS 的順序。
func growth_of(report: WeekReport) -> Array[AbilityGrowth]:
	var result: Array[AbilityGrowth] = []
	for ability: String in Abilities.IDS:
		var lessons: Array[LedgerEntry] = report.entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == ability)
		if lessons.is_empty():
			continue
		var growth: AbilityGrowth = AbilityGrowth.new()
		growth.ability = ability
		growth.before = lessons[0].ability_before
		growth.after = lessons[-1].ability_after
		growth.grade_before = AbilityRules.grade_of(catalog.abilities, growth.before)
		growth.grade_after = AbilityRules.grade_of(catalog.abilities, growth.after)
		for course: Courses.Course in catalog.courses.all:
			if course.ability == ability and course.is_open and growth.before < course.requires and course.requires <= growth.after:
				growth.unlocked.append(course.copy())
		result.append(growth)
	return result


## 一週的重點：標題的情境、沒有成長的原因與停掉的格子。report 可以是預覽或週報，兩者相同。report 為 null 時回傳 null。
func summary_of(report: WeekReport) -> WeekSummary:
	return WeekSummary.of(catalog, report, growth_of(report)) if report else null


## 這一週在訓練中發現的天賦。內容是副本。存檔沒有記錄是哪一週發現的，因此由帳本重新推算。
## 推算到最後必須與現在知道的完全相同，否則無法確定是哪一週，一律為空。日後調整天賦資料的舊進度就是這種情況。
## 產生版本為 0 的天賦是升級舊存檔時才補上的，不知道從哪一堂課開始計算，也一律為空。
func discoveries(week: int) -> Array[Traits.Trait]:
	var result: Array[Traits.Trait] = []
	if state.artist == null or not state.ledger.has(week) or state.candidates[state.artist.id].traits.generation == 0:
		return result
	var actual: CandidateState = state.candidates[state.artist.id]
	var learner: CandidateState = actual.copy()
	learner.trait_progress.clear()
	learner.known_traits.clear()
	for page: int in range(1, state.ledger.size() + 1):
		var known: Array[String] = learner.known_traits.keys()
		var earlier: Array[LedgerEntry] = []
		for entry: LedgerEntry in state.ledger[page]:
			if entry.stat:
				TraitRules.learn(catalog.traits, learner, TraitRules.lesson(earlier, entry.stat, entry.ability_before, entry.fatigue_before >= catalog.tired_fatigue))
			earlier.append(entry)
		if page == week:
			for id: String in learner.known_traits:
				if not id in known:
					result.append(catalog.traits.all[id].copy())
	var is_same: bool = learner.trait_progress == actual.trait_progress and actual.known_traits.keys().all(func(id: String) -> bool:
		return learner.known_traits.has(id) or catalog.traits.all[id].reveal != Traits.Reveal.LESSONS) and actual.known_traits.has_all(learner.known_traits.keys())
	if not is_same:
		result.clear()
	return result


## 照 plan 執行到 slot 之前，這一格可以選哪些課程，以及各自的結果。同一週較早的課程讓能力達到門檻時，也會反映在這裡。
## 不改變正式狀態。整份行程不能使用或沒有這一格時為空。行程有不符合限制的格子時的做法與 activities_at 相同。
func courses_at(plan: WeekPlan, slot: int) -> Array[CourseOffer]:
	var offers: Array[CourseOffer] = []
	var usable: WeekPlan = _executable(plan)
	if usable == null or not WeekPlan.has_slot(slot):
		return offers
	var before: GameState = state.copy()
	before.plan = usable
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


## 目前行程的預覽，供玩家確認。不改變狀態。行程不能執行時回傳 null，原因由 check_plan 取得。
func preview_week() -> WeekPreview:
	var expected: WeekOutlook = outlook(state.plan)
	return WeekPreview.new(state, state.plan, expected) if expected else null


## 執行玩家確認過的預覽。行程、階段或結算的前提已經和當時不同時不執行，也不改變任何東西，要重新預覽並確認。
func commit_preview(confirmed: WeekPreview) -> Outcome:
	var outcome: Outcome = check_plan(state.plan)
	if outcome != Outcome.OK:
		return outcome
	if confirmed == null or not confirmed.matches(preview_week()):
		return Outcome.STALE_PREVIEW
	return commit_week(confirmed.plan)


## 畫面使用 commit_preview，執行的才會是玩家看過的內容。
func commit_week(plan: WeekPlan) -> Outcome:
	var outcome: Outcome = check_plan(plan)
	if outcome == Outcome.OK:
		state = WeekRules.settle(catalog, state, plan)
		progressed.emit()
	return outcome


## 這一局有沒有真正上過任何一堂課。排了而改成休息的不算。結束的文字用它避免說出沒發生過的事。
func has_trained() -> bool:
	return state.ledger.values().any(func(entries: Array) -> bool: return entries.any(func(entry: LedgerEntry) -> bool: return entry.stat != ""))


## 尚未結算的週次回傳 null。
func report(week: int) -> WeekReport:
	return WeekReport.from_ledger(state.ledger, week, catalog.tired_fatigue)


## 看完週報後進入下一週，或結束遊戲。
func close_report() -> Outcome:
	if state.phase != GameState.Phase.REPORT:
		return Outcome.WRONG_PHASE
	if _is_final(state):
		state.phase = GameState.Phase.FINISHED
	else:
		state.week += 1
		state.plan = WeekPlan.new(state.week)
		state.phase = GameState.Phase.PLANNING
	progressed.emit()
	return Outcome.OK


func is_bankrupt() -> bool:
	return _is_bankrupt(state)


## 破產與遊戲結束的唯一判斷，預告與實際結果都使用這裡。
func _is_bankrupt(settled: GameState) -> bool:
	return _exceeds_grace(settled, settled.debt_weeks)


## 連續負債 weeks 週是否超過這一局的寬限。
func _exceeds_grace(settled: GameState, weeks: int) -> bool:
	return weeks > settled.frame.debt_grace_weeks


func _is_final(settled: GameState) -> bool:
	return _is_bankrupt(settled) or settled.week >= settled.frame.final_week
