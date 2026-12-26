class_name GameService
extends RefCounted
## 畫面使用的入口。持有目前遊戲，負責開局、存讀檔與自動存檔。

## 每次自動存檔後發出，失敗時畫面應提醒玩家。
signal autosaved(result: SaveResult)

var catalog: Catalog
## 開局或讀檔成功前，以及結束遊戲後為 null。
var session: GameSession

var _store: SaveStore


func _init(game_catalog: Catalog, store: SaveStore = SaveStore.new()) -> void:
	catalog = game_catalog
	_store = store


func start_new_game(seed_value: int) -> void:
	_use(GameSession.new_game(catalog, seed_value))


## 結束目前遊戲，未存檔的進度不保留。
func close_game() -> void:
	if session:
		session.progressed.disconnect(autosave)
	session = null


func save_game(slot: SaveStore.Slot) -> SaveResult:
	if session == null:
		return SaveResult.new(SaveResult.Status.NO_GAME)
	return _store.save(slot, session)


## 讀檔成功才替換目前遊戲，否則目前遊戲完全不變。
func load_game(slot: SaveStore.Slot) -> LoadResult:
	var result: LoadResult = inspect(slot)
	if result.session:
		_use(result.session)
	return result


## 查看存檔槽，供存讀檔畫面列出內容。不影響目前遊戲。
func inspect(slot: SaveStore.Slot) -> LoadResult:
	return _store.load_slot(slot, catalog)


func delete_save(slot: SaveStore.Slot) -> Error:
	return _store.delete(slot)


## 規則推進時自動呼叫。日後進入背景或暫停事件時，畫面也可直接呼叫。
func autosave() -> SaveResult:
	var result: SaveResult = save_game(SaveStore.Slot.AUTO)
	autosaved.emit(result)
	return result


func _use(next: GameSession) -> void:
	close_game()
	session = next
	session.progressed.connect(autosave)
