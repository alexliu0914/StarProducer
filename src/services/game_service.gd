class_name GameService
extends RefCounted
## 畫面使用的入口。持有目前遊戲，負責開局、存讀檔與自動存檔。

## 每次自動存檔後發出，包含探索槽。失敗時畫面應提醒玩家。
signal autosaved(result: SaveResult)

var catalog: Catalog
## 開局或讀檔成功前，以及結束遊戲後為 null。
var session: GameSession

var _store: SaveStore
## 探索槽目前的內容是否屬於這一局。不屬於時，簽約後不可清除它。
var _owns_exploration: bool = false
## 已寫入或讀出時的探索步數，用來判斷有沒有新進展。
var _saved_steps: int = 0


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
	_owns_exploration = false


func save_game(slot: SaveStore.Slot) -> SaveResult:
	if session == null:
		return SaveResult.new(SaveResult.Status.NO_GAME)
	return _store.save(slot, session)


## 讀檔成功才替換目前遊戲，否則目前遊戲完全不變。
func load_game(slot: SaveStore.Slot) -> LoadResult:
	var result: LoadResult = inspect(slot)
	if result.session:
		_use(result.session)
		_owns_exploration = slot == SaveStore.Slot.EXPLORE
	return result


## 查看存檔槽，供存讀檔畫面列出內容。不影響目前遊戲。
func inspect(slot: SaveStore.Slot) -> LoadResult:
	return _store.load_slot(slot, catalog)


func delete_save(slot: SaveStore.Slot) -> Error:
	return _store.delete(slot)


func is_exploring() -> bool:
	return session != null and session.state.phase == GameState.Phase.SCOUTING


## 探索進度是否已全部寫入探索槽。
func is_exploration_saved() -> bool:
	return is_exploring() and _owns_exploration and _saved_steps == _exploration_steps()


## 規則推進時自動呼叫。簽約前寫入探索槽，之後寫入自動槽。
func autosave() -> SaveResult:
	var exploring: bool = is_exploring()
	var result: SaveResult = save_game(SaveStore.Slot.EXPLORE if exploring else SaveStore.Slot.AUTO)
	if result.status == SaveResult.Status.SAVED:
		if exploring:
			_owns_exploration = true
			_saved_steps = _exploration_steps()
		elif _owns_exploration:
			# 正式進度已包含全部探索內容，且確定寫入後才清除。
			_store.delete(SaveStore.Slot.EXPLORE)
			_owns_exploration = false
	autosaved.emit(result)
	return result


## 離開遊戲或進入背景前呼叫。只在探索有尚未保存的內容時寫入。
func flush_exploration() -> void:
	if is_exploring() and _saved_steps != _exploration_steps():
		autosave()


## 簽約後仍會播放劇情，那時不寫入探索槽，也不額外寫入自動槽。
func _on_explored() -> void:
	if is_exploring():
		autosave()


## 讀過的節點數加上拜訪次數，兩者都只會增加。
func _exploration_steps() -> int:
	return session.state.candidates.values().reduce(func(total: int, candidate: CandidateState) -> int: return total + candidate.visits,
		session.state.story.read.size())


func _use(next: GameSession) -> void:
	close_game()
	session = next
	_saved_steps = _exploration_steps()
	session.progressed.connect(autosave)
	session.explored.connect(_on_explored)
