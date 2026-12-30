class_name GameService
extends RefCounted
## 畫面使用的入口。持有目前遊戲，負責開局、存讀檔與自動存檔。

## 每次自動存檔後發出，包含探索槽。失敗時畫面應提醒玩家。
signal autosaved(result: SaveResult)

const NOWHERE: int = -1

var catalog: Catalog
## 開局或讀檔時交給遊戲的正式劇情。沒有時遊戲不能播放劇情，只供不需要劇情的工具與測試使用。
var story: Story
## 開局或讀檔成功前，以及結束遊戲後為 null。
var session: GameSession
## 這一局最近一次自動存檔的結果。還沒存過時為 null。
var last_autosave: SaveResult

var _store: SaveStore
## 最近一次讀出或自動寫入這一局的欄位。讀取備份、開新遊戲或那個欄位被刪除之後為 NOWHERE。
var _kept_in: int = NOWHERE
## 這一局由哪個受保護欄位的備份讀取。不是時為 NOWHERE。
var _backup_in: int = NOWHERE
## 每個欄位裡有這一局的哪一份進度。包含手動存檔，只用來告訴玩家這一局有沒有保存。
## 與自動槽要不要補寫無關，那由 _saved_progress 決定：手動另存之後，自動槽仍然落後。
var _copies: Dictionary[SaveStore.Slot, int] = {}
## 最近一次自動寫入或讀出時的進度，用來判斷自動槽要不要補寫。
var _saved_progress: int = 0
## 這一局已經沒有任何一份可以讀取，即使沒有新進展，下一個保存點也要寫入。
var _has_lost_copy: bool = false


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
	last_autosave = null
	_copies.clear()
	_kept_in = NOWHERE
	_backup_in = NOWHERE


func save_game(slot: SaveStore.Slot) -> SaveResult:
	if session == null:
		return SaveResult.new(SaveResult.Status.NO_GAME)
	var is_changed: bool = has_unsaved_progress()
	var result: SaveResult = _store.save(slot, session)
	if result.status == SaveResult.Status.SAVED:
		_copies[slot] = _progress_of(session)
	# 讀取時的那一份已經換成較新的內容。之後改回原樣，也沒有任何欄位有那一份，因此下一個保存點一定要寫入。
	if result.status == SaveResult.Status.SAVED and slot == _kept_in and is_changed:
		_kept_in = NOWHERE
		_has_lost_copy = true
	return result


## 讀檔成功才替換目前遊戲，否則目前遊戲完全不變。沒有先讓玩家確認內容，供啟動流程與工具使用；
## 存讀檔畫面使用 load_confirmed。
func load_game(slot: SaveStore.Slot) -> LoadResult:
	var result: LoadResult = inspect(slot)
	if result.session:
		_use(result.session)
		_kept_in = slot
		_copies[slot] = _saved_progress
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
	return _adopt(inspect(slot), shown, slot)


## 同上，讀取的是受保護的槽裡較舊的備份。槽仍然受保護，之後不能寫入，直到玩家封存或刪除。
func load_confirmed_backup(slot: SaveStore.Slot, shown: GameSession) -> ConfirmedLoad:
	var result: ConfirmedLoad = _adopt(inspect_backup(slot), shown, NOWHERE)
	if result.outcome == ConfirmedLoad.Outcome.LOADED:
		_backup_in = slot
	return result


class ConfirmedLoad extends RefCounted:
	enum Outcome {
		LOADED, ## 已經套用
		CHANGED, ## 讀得到，但不是玩家確認的那一份。沒有套用
		UNREADABLE, ## 現在讀不到。沒有套用，原因在 found
	}

	var outcome: Outcome
	## 這一次讀取的結果，供畫面說明原因。
	var found: LoadResult


func _adopt(found: LoadResult, shown: GameSession, source: int) -> ConfirmedLoad:
	var result: ConfirmedLoad = ConfirmedLoad.new()
	result.found = found
	if found.session == null:
		result.outcome = ConfirmedLoad.Outcome.UNREADABLE
	elif shown == null or not is_same_save(shown, found.session):
		result.outcome = ConfirmedLoad.Outcome.CHANGED
	else:
		result.outcome = ConfirmedLoad.Outcome.LOADED
		_use(found.session)
		_kept_in = source
		if source != NOWHERE:
			_copies[source] = _saved_progress
	return result


## 把槽內的檔案原樣封存後清出這個槽。封存沒有完成時槽內完全不變；封存完成而清除失敗時，結果會指出，再執行一次即可。
func archive_save(slot: SaveStore.Slot) -> SaveStore.ArchiveResult:
	var result: SaveStore.ArchiveResult = _store.archive(slot)
	# 只清除了一部分時，讀取的那一份可能已經移除，一律當成不在。最多多寫入一次。
	if result.outcome != SaveStore.ArchiveResult.Outcome.NOT_KEPT:
		# 封存的欄位裡有這一局唯一可以讀取的一份。玩家自己刪除時不同，那時不寫回來。
		_has_lost_copy = _has_lost_copy or slot in [_kept_in, _backup_in]
		_forget(slot)
	return result


func delete_save(slot: SaveStore.Slot) -> Error:
	_forget(slot)
	return _store.delete(slot)


## 這個欄位的內容已經不在了，不可再說這一局保存在那裡。
func _forget(slot: SaveStore.Slot) -> void:
	_copies.erase(slot)
	if _kept_in == slot:
		_kept_in = NOWHERE
	if _backup_in == slot:
		_backup_in = NOWHERE


func is_exploring() -> bool:
	return session != null and session.state.phase == GameState.Phase.SCOUTING


## 目前的進度是否已全部寫入自動欄位：簽約前為探索槽，之後為自動槽。
func is_progress_saved() -> bool:
	return session != null and _copies.get(_automatic_slot()) == _progress_of(session)


## 目前的進度在某個欄位裡有一份相同的，離開也不會失去任何東西。例如剛由手動欄位讀取，或已經手動另存。
## 自動槽可能仍然落後，見 has_unsaved_progress。唯一的一份被刪除、封存或換成別的內容之後，這裡就是 false。
func is_progress_kept() -> bool:
	return session != null and _progress_of(session) in _copies.values()


## 這一局目前自動寫入哪個欄位。
func _automatic_slot() -> SaveStore.Slot:
	return SaveStore.Slot.EXPLORE if is_exploring() else SaveStore.Slot.AUTO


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
	## 已經發生的事 next 都有，只有排好但還沒結算的行程會被取代。只有 REPLACES 時有意義。
	var is_only_draft: bool = false


## 讀取或開始 next 之前呼叫。不修改任何檔案，也不影響目前遊戲。
func autosave_risk(next: GameSession) -> AutosaveRisk:
	var risk: AutosaveRisk = AutosaveRisk.new()
	var found: LoadResult = inspect(SaveStore.Slot.AUTO)
	if found.status in SaveStore.PROTECTED:
		risk.kind = AutosaveRisk.Kind.BLOCKED
	elif found.session:
		var is_continued: bool = _continues(next, found.session)
		risk.is_only_draft = is_continued and _drops_draft(next, found.session)
		if not is_continued or risk.is_only_draft:
			risk.kind = AutosaveRisk.Kind.REPLACES
			risk.stored = found.session
			risk.is_same_seed = _seed_of(next) == _seed_of(found.session)
	return risk


## 兩份讀出來的進度是否完全相同。確認視窗顯示之後存檔可能改變，讀取前用來確認還是玩家看到的那一份。
static func is_same_save(first: GameSession, second: GameSession) -> bool:
	return SaveCodec.encode(first, 0, "") == SaveCodec.encode(second, 0, "")


## 規則推進時自動呼叫。簽約前寫入探索槽，之後寫入自動槽。
func autosave() -> SaveResult:
	var slot: SaveStore.Slot = _automatic_slot()
	var result: SaveResult = save_game(slot)
	if result.status == SaveResult.Status.SAVED:
		_kept_in = slot
		_backup_in = NOWHERE
		_saved_progress = _progress_of(session)
		_has_lost_copy = false
		if slot == SaveStore.Slot.AUTO:
			_clear_finished_exploration()
	last_autosave = result
	autosaved.emit(result)
	return result


## 在安全保存點呼叫：進入背景、關閉遊戲，以及簽約後的每一次換頁。只在有尚未保存的變動時寫入，
## 因此讀檔後還沒有任何變動時，不會取代自動槽裡的另一局。先前寫入失敗的內容也由這裡補存。
func flush_progress() -> void:
	if has_unsaved_progress():
		autosave()


## 現在離開會不會失去這一局。還沒有任何進展，或受保護欄位的備份仍然可以讀取時，沒有東西可以失去。
func would_lose_progress() -> bool:
	if session == null or is_progress_kept() or is_in_backup():
		return false
	return has_unsaved_progress() or session.state.artist != null or not session.state.story.read.is_empty()


## 這一局由受保護欄位的備份讀取，還沒有任何變動。備份仍在，但不算保存在某個欄位。
func is_in_backup() -> bool:
	return session != null and _backup_in != NOWHERE and not has_unsaved_progress()


## 自動槽有沒有需要補寫的進度。手動另存成功之後仍然為 true，直到自動槽也寫好。
func has_unsaved_progress() -> bool:
	return session != null and (_has_lost_copy or _saved_progress != _progress_of(session))


## 結束今日探索。先確保今天的進度已保存，換日後再存一次。
func end_day() -> GameSession.Outcome:
	flush_progress()
	return session.end_day()


## 簽約後仍會播放劇情，那時不在每次進展時寫入，由 flush_progress 在換頁與離開遊戲時一併保存。
func _on_explored() -> void:
	if is_exploring():
		autosave()


func _use(next: GameSession) -> void:
	close_game()
	session = next
	session.use_story(story)
	_saved_progress = _progress_of(session)
	_has_lost_copy = false
	session.progressed.connect(autosave)
	session.explored.connect(_on_explored)


## 確定寫入正式存檔後呼叫。探索槽的內容都已包含在這一局時才清除，別局或進度較多的探索一律保留。
## 刪除失敗時，下次自動存檔會再試一次。
func _clear_finished_exploration() -> void:
	var stored: GameSession = inspect(SaveStore.Slot.EXPLORE).session
	if stored and _includes(session, stored):
		_store.clear(SaveStore.Slot.EXPLORE, catalog)
		_copies.erase(SaveStore.Slot.EXPLORE)


## later 是 earlier 那一局接著玩下去的結果，或就是同一份進度。成立時，以 later 取代 earlier 不會失去任何已經發生的事。
##
## 存檔沒有獨立的遊戲識別碼，同一局只能由種子加上經過來判斷：種子不同一定是另一局；
## 種子相同時，earlier 的探索經過、簽約與每一週的帳本，later 都必須一模一樣地擁有。
## 藝人、週次、金額與能力都可能在不同的局重複，因此不拿來當作依據。排到一半的行程不算已經發生的事，見 _drops_draft。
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
	# 週次與階段不必另外比較：已經結算的每一週，帳本都多出一頁。關閉週報不會多出一頁，但那時只可能失去草稿，見 _drops_draft。
	for week: int in before.ledger:
		if not after.ledger.has(week) or not _same_week(after.ledger[week], before.ledger[week]):
			return false
	return true


## 同一局，但 stored 有排好而還沒結算的行程，next 沒有相同的一份。取代之後，那份草稿就沒有了。
## next 可能停在同一週的排程，也可能停在前一週的週報，兩者的帳本相同。next 已經結算那一週，或 stored 還沒排任何活動時，沒有東西可以失去。
static func _drops_draft(next: GameSession, stored: GameSession) -> bool:
	var draft: Dictionary[int, String] = stored.current_plan().slots
	var kept: WeekPlan = next.current_plan()
	return not draft.is_empty() and not next.state.ledger.has(stored.state.week) and (kept.week != stored.state.week or kept.slots != draft)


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


## 進度的摘要。選擇可以在已讀過的節點改變，因此不能只看讀過幾句。
## 金額、能力與帳本只會隨週次與階段改變，不必另外列入。少了週次，下一週的空行程會被當成已經保存的這一週。
static func _progress_of(game: GameSession) -> int:
	# 字典的摘要受加入順序影響，因此依格子排列。
	var plan: Array[String] = []
	for slot: int in WeekPlan.SLOT_COUNT:
		plan.append(game.state.plan.action_at(slot))
	return hash([game.state.week, game.state.phase, plan, game.state.prep_day, game.state.story.read.keys(), game.state.story.choices, game.state.story.skipped.keys(),
		game.state.candidates.values().map(func(candidate: CandidateState) -> Array: return [candidate.visits, candidate.relationship.events.size(), candidate.talks.moves.size()])])
