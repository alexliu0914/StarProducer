class_name GameService
extends RefCounted
## 畫面使用的入口。持有目前遊戲，負責開局、存讀檔與自動存檔。

## 每次自動存檔後發出，包含探索槽。失敗時畫面應提醒玩家。
signal autosaved(result: SaveResult)

var catalog: Catalog
## 開局或讀檔成功前，以及結束遊戲後為 null。
var session: GameSession

var _store: SaveStore
## 探索槽目前的內容是否就是這一局。只用來告訴玩家進度是否已保存。
var _is_in_exploration_slot: bool = false
## 最近一次成功寫入或讀出時的探索內容，用來判斷有沒有新進展。
var _saved_progress: int = 0


func _init(game_catalog: Catalog, store: SaveStore = SaveStore.new()) -> void:
	catalog = game_catalog
	_store = store


func start_new_game(seed_value: int) -> void:
	_use(GameSession.new_game(catalog, seed_value))


## 結束目前遊戲，未存檔的進度不保留。
func close_game() -> void:
	if session:
		session.progressed.disconnect(autosave)
		session.explored.disconnect(_on_explored)
	session = null
	_is_in_exploration_slot = false


func save_game(slot: SaveStore.Slot) -> SaveResult:
	if session == null:
		return SaveResult.new(SaveResult.Status.NO_GAME)
	return _store.save(slot, session)


## 讀檔成功才替換目前遊戲，否則目前遊戲完全不變。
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


## 玩家明確選擇讀取較舊的備份。槽仍然受保護，之後不能寫入這個槽，直到玩家封存或刪除。
func load_backup(slot: SaveStore.Slot) -> LoadResult:
	var result: LoadResult = inspect_backup(slot)
	if result.session:
		_use(result.session)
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


## 同一局遊戲，而且 earlier 讀過的內容、做過的選擇、日期與相處的每一件事 later 都有。
static func _includes(later: GameSession, earlier: GameSession) -> bool:
	return later.rng.to_save()["seed"] == earlier.rng.to_save()["seed"] \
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
