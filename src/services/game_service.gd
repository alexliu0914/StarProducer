class_name GameService
extends RefCounted
## 畫面使用的入口。持有目前遊戲，負責開局、存讀檔與自動存檔。

## 每次自動存檔後發出，包含探索槽。失敗時畫面應提醒玩家。
signal autosaved(result: SaveResult)

var catalog: Catalog
## 開局或讀檔時交給遊戲的正式劇情。沒有時遊戲不能播放劇情，只供不需要劇情的工具與測試使用。
var story: Story
## 開局或讀檔成功前，以及結束遊戲後為 null。
var session: GameSession

var _store: SaveStore
## 探索槽目前的內容是否就是這一局。只用來告訴玩家進度是否已保存。
var _is_in_exploration_slot: bool = false
## 最近一次成功寫入或讀出時的探索內容，用來判斷有沒有新進展。
var _saved_progress: int = 0


func _init(game_catalog: Catalog, store: SaveStore = SaveStore.new(), game_story: Story = null) -> void:
	catalog = game_catalog
	story = game_story
	_store = store


func start_new_game(seed_value: int) -> void:
	_use(GameSession.new_game(catalog, seed_value))


## 結束目前遊戲，未存檔的進度不保留。
func close_game() -> void:
	if session:
		session.progressed.disconnect(autosave)
		session.explored.disconnect(_on_explored)
		# 還開著的舊畫面不能再改變任何內容。
		session.close_story()
	session = null
	_is_in_exploration_slot = false


func save_game(slot: SaveStore.Slot) -> SaveResult:
	if session == null:
		return SaveResult.new(SaveResult.Status.NO_GAME)
	return _store.save(slot, session)


## 讀檔成功才替換目前遊戲，否則目前遊戲完全不變。沒有先讓玩家確認內容，供啟動流程與工具使用；
## 存讀檔畫面使用 load_confirmed。
func load_game(slot: SaveStore.Slot) -> LoadResult:
	var result: LoadResult = inspect(slot)
	if result.session:
		_use(result.session)
		_is_in_exploration_slot = slot == SaveStore.Slot.EXPLORE
	return result


## 查看存檔槽，供存讀檔畫面列出內容。不影響目前遊戲。
func inspect(slot: SaveStore.Slot) -> LoadResult:
	return _store.load_slot(slot, catalog)


## 主檔受保護時，槽內較舊而可以讀取的備份。沒有時 session 為 null。不影響目前遊戲。
func inspect_backup(slot: SaveStore.Slot) -> LoadResult:
	return _store.load_backup(slot, catalog)


## 玩家在確認視窗同意讀取之後呼叫。shown 是視窗描述的那一份進度，只用來比對，不會被套用。
##
## 重新讀取一次，確認讀得到、而且與 shown 完全相同，然後直接套用這一次讀到的內容。
## 比對與套用用的是同一份，中間不再讀取，因此不會套用玩家沒看過的內容，也不必解碼兩次。
## 沒有套用時目前遊戲完全不變。
func load_confirmed(slot: SaveStore.Slot, shown: GameSession) -> ConfirmedLoad:
	return _adopt(inspect(slot), shown, slot == SaveStore.Slot.EXPLORE)


## 同上，讀取的是受保護的槽裡較舊的備份。槽仍然受保護，之後不能寫入，直到玩家封存或刪除。
func load_confirmed_backup(slot: SaveStore.Slot, shown: GameSession) -> ConfirmedLoad:
	return _adopt(inspect_backup(slot), shown, false)


class ConfirmedLoad extends RefCounted:
	enum Outcome {
		LOADED, ## 已經套用
		CHANGED, ## 讀得到，但不是玩家確認的那一份。沒有套用
		UNREADABLE, ## 現在讀不到。沒有套用，原因在 found
	}

	var outcome: Outcome
	## 這一次讀取的結果，供畫面說明原因。
	var found: LoadResult


func _adopt(found: LoadResult, shown: GameSession, is_from_exploration_slot: bool) -> ConfirmedLoad:
	var result: ConfirmedLoad = ConfirmedLoad.new()
	result.found = found
	if found.session == null:
		result.outcome = ConfirmedLoad.Outcome.UNREADABLE
	elif shown == null or not is_same_save(shown, found.session):
		result.outcome = ConfirmedLoad.Outcome.CHANGED
	else:
		result.outcome = ConfirmedLoad.Outcome.LOADED
		_use(found.session)
		_is_in_exploration_slot = is_from_exploration_slot
	return result


## 把槽內的檔案原樣封存後清出這個槽。封存沒有完成時槽內完全不變；封存完成而清除失敗時，結果會指出，再執行一次即可。
func archive_save(slot: SaveStore.Slot) -> SaveStore.ArchiveResult:
	var result: SaveStore.ArchiveResult = _store.archive(slot)
	if result.outcome == SaveStore.ArchiveResult.Outcome.CLEARED and slot == SaveStore.Slot.EXPLORE:
		_is_in_exploration_slot = false
	return result


func delete_save(slot: SaveStore.Slot) -> Error:
	if slot == SaveStore.Slot.EXPLORE:
		_is_in_exploration_slot = false
	return _store.delete(slot)


func is_exploring() -> bool:
	return session != null and session.state.phase == GameState.Phase.SCOUTING


## 探索進度是否已全部寫入探索槽。
func is_exploration_saved() -> bool:
	return is_exploring() and _is_in_exploration_slot and _saved_progress == _progress_of(session)


## 以這一局繼續探索，是否會蓋掉探索槽裡另一份還沒簽約的進度。
func would_replace_exploration(next: GameSession) -> bool:
	if next.state.phase != GameState.Phase.SCOUTING:
		return false
	var stored: GameSession = inspect(SaveStore.Slot.EXPLORE).session
	return stored != null and not _includes(next, stored)


## 以這一局繼續玩，自動槽裡的進度會怎麼樣。
class AutosaveRisk extends RefCounted:
	enum Kind {
		NONE, ## 自動槽是空的、讀不出任何進度，或裡面的進度這一局都已經包含
		REPLACES, ## 自動槽裡有這一局沒有的進度，之後的自動存檔會取代它
		BLOCKED, ## 自動槽受保護，自動存檔寫不進去，裡面的檔案不會被動到
	}

	var kind: Kind = Kind.NONE
	## 會被取代的進度。只有 REPLACES 時有值。
	var stored: GameSession
	## 種子相同：同一局較晚的進度，或由同一個開局走上不同的路。種子不同就是另一局。
	var is_same_seed: bool = false


## 讀取或開始 next 之前呼叫。不修改任何檔案，也不影響目前遊戲。
func autosave_risk(next: GameSession) -> AutosaveRisk:
	var risk: AutosaveRisk = AutosaveRisk.new()
	var found: LoadResult = inspect(SaveStore.Slot.AUTO)
	if found.status in SaveStore.PROTECTED:
		risk.kind = AutosaveRisk.Kind.BLOCKED
	elif found.session and not _continues(next, found.session):
		risk.kind = AutosaveRisk.Kind.REPLACES
		risk.stored = found.session
		risk.is_same_seed = _seed_of(next) == _seed_of(found.session)
	return risk


## 兩份讀出來的進度是否完全相同。確認視窗顯示之後存檔可能改變，讀取前用來確認還是玩家看到的那一份。
static func is_same_save(first: GameSession, second: GameSession) -> bool:
	return SaveCodec.encode(first, 0, "") == SaveCodec.encode(second, 0, "")


## 規則推進時自動呼叫。簽約前寫入探索槽，之後寫入自動槽。
func autosave() -> SaveResult:
	var exploring: bool = is_exploring()
	var result: SaveResult = save_game(SaveStore.Slot.EXPLORE if exploring else SaveStore.Slot.AUTO)
	if result.status == SaveResult.Status.SAVED:
		if exploring:
			_is_in_exploration_slot = true
			_saved_progress = _progress_of(session)
		else:
			_clear_finished_exploration()
	autosaved.emit(result)
	return result


## 離開遊戲或進入背景前呼叫。只在探索有尚未保存的內容時寫入。
func flush_exploration() -> void:
	if has_unsaved_exploration():
		autosave()


func has_unsaved_exploration() -> bool:
	return is_exploring() and _saved_progress != _progress_of(session)


## 結束今日探索。先確保今天的進度已保存，換日後再存一次。
func end_day() -> GameSession.Outcome:
	flush_exploration()
	return session.end_day()


## 簽約後仍會播放劇情，那時不寫入探索槽，也不額外寫入自動槽。
func _on_explored() -> void:
	if is_exploring():
		autosave()


func _use(next: GameSession) -> void:
	close_game()
	session = next
	session.use_story(story)
	_saved_progress = _progress_of(session)
	session.progressed.connect(autosave)
	session.explored.connect(_on_explored)


## 確定寫入正式存檔後呼叫。探索槽的內容都已包含在這一局時才清除，別局或進度較多的探索一律保留。
## 刪除失敗時，下次自動存檔會再試一次。
func _clear_finished_exploration() -> void:
	var stored: GameSession = inspect(SaveStore.Slot.EXPLORE).session
	if stored and _includes(session, stored):
		_is_in_exploration_slot = false
		_store.clear(SaveStore.Slot.EXPLORE, catalog)


## later 是 earlier 那一局接著玩下去的結果，或就是同一份進度。成立時，以 later 取代 earlier 不會失去任何已經發生的事。
##
## 存檔沒有獨立的遊戲識別碼，同一局只能由種子加上經過來判斷：種子不同一定是另一局；
## 種子相同時，earlier 的探索經過、簽約與每一週的帳本，later 都必須一模一樣地擁有。
## 藝人、週次、金額與能力都可能在不同的局重複，因此不拿來當作依據。排到一半的行程不算已經發生的事。
static func _continues(later: GameSession, earlier: GameSession) -> bool:
	if not _includes(later, earlier):
		return false
	var before: GameState = earlier.state
	var after: GameState = later.state
	if before.artist == null:
		return true
	if after.artist == null or after.artist.id != before.artist.id:
		return false
	var signed: Contract = before.artist.contract
	var kept: Contract = after.artist.contract
	if [kept.terms, kept.company_share, kept.signed_day] != [signed.terms, signed.company_share, signed.signed_day]:
		return false
	# 週次與階段不必另外比較：較晚的週次或已經結算的那一週，帳本一定多出一頁。
	for week: int in before.ledger:
		if not after.ledger.has(week) or not _same_week(after.ledger[week], before.ledger[week]):
			return false
	return true


## 兩週的帳本逐筆相同。現金逐筆連續，因此任何一格不同，之後的每一筆都會不同。
static func _same_week(first: Array, second: Array) -> bool:
	if first.size() != second.size():
		return false
	for index: int in first.size():
		var mine: LedgerEntry = first[index]
		var other: LedgerEntry = second[index]
		if [mine.slot, mine.planned_id, mine.action_id, mine.reason, mine.cash_after, mine.ability_after, mine.rest, mine.fatigue_after] \
				!= [other.slot, other.planned_id, other.action_id, other.reason, other.cash_after, other.ability_after, other.rest, other.fatigue_after]:
			return false
	return true


static func _seed_of(game: GameSession) -> String:
	return game.rng.to_save()["seed"]


## 同一局遊戲，而且 earlier 讀過的內容、做過的選擇、日期與相處的每一件事 later 都有。
static func _includes(later: GameSession, earlier: GameSession) -> bool:
	# 前提不同就是不同的一局，即使種子與探索的經過相同。
	return later.rng.to_save()["seed"] == earlier.rng.to_save()["seed"] \
		and later.state.frame.equals(earlier.state.frame) \
		and later.state.prep_day >= earlier.state.prep_day \
		and later.state.story.read.has_all(earlier.state.story.read.keys()) \
		and earlier.state.story.choices.keys().all(func(node: String) -> bool:
			return later.state.story.choices.get(node) == earlier.state.story.choices[node]) \
		and earlier.state.candidates.keys().all(func(id: String) -> bool:
			return earlier.state.candidates[id].visits.all(func(day: int) -> bool: return day in later.state.candidates[id].visits) \
				and earlier.state.candidates[id].relationship.events.all(func(event: RelationshipState.Event) -> bool:
					return later.state.candidates[id].relationship.has_event(event.source)) \
				and later.state.candidates[id].talks.continues(earlier.state.candidates[id].talks))


## 探索內容的摘要。選擇可以在已讀過的節點改變，因此不能只看讀過幾句。
static func _progress_of(game: GameSession) -> int:
	return hash([game.state.prep_day, game.state.story.read.keys(), game.state.story.choices, game.state.story.skipped.keys(),
		game.state.candidates.values().map(func(candidate: CandidateState) -> Array: return [candidate.visits, candidate.relationship.events.size(), candidate.talks.moves.size()])])
