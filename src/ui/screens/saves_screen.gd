class_name SavesScreen
extends GameScreen
## 存檔與讀檔。只透過 GameService 操作，不直接碰檔案。

enum Mode { SAVE, LOAD, DELETE }

const TICKET: PackedScene = preload("res://scenes/components/save_ticket.tscn")
## 依畫面排列順序。
const SLOT_NAMES: Dictionary[SaveStore.Slot, String] = {
	SaveStore.Slot.AUTO: "自動",
	SaveStore.Slot.EXPLORE: "探索",
	SaveStore.Slot.MANUAL_1: "壹",
	SaveStore.Slot.MANUAL_2: "貳",
	SaveStore.Slot.MANUAL_3: "參",
}
const MODE_NAMES: Dictionary[Mode, String] = {
	Mode.SAVE: "存檔",
	Mode.LOAD: "讀取存檔",
	Mode.DELETE: "刪除存檔",
}
## 由遊戲自動更新，玩家不能手動寫入。
const AUTOMATIC: Array[SaveStore.Slot] = [SaveStore.Slot.AUTO, SaveStore.Slot.EXPLORE]
## 恢復前的說明與確認按鈕，依實際來源而不同。
const RECOVERY_TEXTS: Dictionary[LoadResult.Source, Array] = {
	LoadResult.Source.BACKUP: ["正式存檔無法使用，\n找到%s的有效備份，是否讀取？", "讀取備份"],
	LoadResult.Source.INTERRUPTED: ["上次存檔時遊戲意外中斷，\n找到%s的有效進度，是否恢復？", "恢復進度"],
}
const SAVE_PROBLEMS: Dictionary[SaveResult.Status, String] = {
	SaveResult.Status.NO_GAME: "目前沒有進行中的遊戲。",
	SaveResult.Status.PROTECTED: "這個欄位裡有目前讀不出來的存檔。為了不毀掉它，請換一個欄位，或先封存。",
	SaveResult.Status.INVALID_STATE: "目前的遊戲狀態無法存檔，原有存檔沒有改變。",
	SaveResult.Status.IO_ERROR: "寫入失敗，可能是空間不足。原有存檔沒有改變。",
}

var mode: Mode

var _tickets: Dictionary[SaveStore.Slot, SaveTicket] = {}
var _results: Dictionary[SaveStore.Slot, LoadResult] = {}
## 「讀取較舊的備份？」視窗描述的那一份備份。
var _shown_backup: GameSession


func _setup() -> void:
	setup_top_bar(%TopBar)
	# 空間留給五個存檔槽，每張票根已有自己的週次與資金。
	(%TopBar as TopBar).show_state(null)
	# 還沒開始遊戲時沒有東西可存。
	%SaveTab.visible = context.state() != null
	%SaveTab.pressed.connect(switch_to.bind(Mode.SAVE))
	%LoadTab.pressed.connect(switch_to.bind(Mode.LOAD))
	%DeleteTab.pressed.connect(switch_to.bind(Mode.DELETE))
	for slot: SaveStore.Slot in SLOT_NAMES:
		var ticket: SaveTicket = TICKET.instantiate()
		ticket.name = "Ticket%d" % slot
		ticket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ticket.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ticket.pressed.connect(_pick.bind(slot))
		%Tickets.add_child(ticket)
		_tickets[slot] = ticket
	switch_to(Mode.SAVE if params.get("saving", false) else Mode.LOAD)


func switch_to(next: Mode) -> void:
	mode = next
	%SaveTab.set_pressed_no_signal(mode == Mode.SAVE)
	%LoadTab.set_pressed_no_signal(mode == Mode.LOAD)
	%DeleteTab.set_pressed_no_signal(mode == Mode.DELETE)
	(%TopBar as TopBar).show_place(context.art, MODE_NAMES[mode], "icon_save", UiTokens.CORAL if mode == Mode.DELETE else UiTokens.AMBER)
	refresh()


func refresh() -> void:
	for slot: SaveStore.Slot in _tickets:
		var result: LoadResult = context.service.inspect(slot)
		_results[slot] = result
		_tickets[slot].show_slot(context.art, context.content.catalog, SLOT_NAMES[slot], result)
		match mode:
			Mode.SAVE:
				# 自動槽不能手動寫入，但受保護時要能點選，才有地方封存。
				_tickets[slot].disabled = slot in AUTOMATIC and not _is_protected(slot)
			Mode.LOAD:
				_tickets[slot].disabled = result.session == null and not _is_protected(slot)
			Mode.DELETE:
				_tickets[slot].disabled = result.status == LoadResult.Status.EMPTY
	for ticket: SaveTicket in _tickets.values():
		if not ticket.disabled:
			ticket.grab_focus(true)
			break


## 槽內有可能有效、只是這個版本讀不出來的存檔。暫時無法讀取的不算，稍後再試即可。
func _is_protected(slot: SaveStore.Slot) -> bool:
	return _results[slot].status in SaveStore.PROTECTED and _results[slot].status != LoadResult.Status.UNREADABLE


func _pick(slot: SaveStore.Slot) -> void:
	if mode != Mode.DELETE and _is_protected(slot):
		_ask_about_protected(slot)
		return
	match mode:
		Mode.SAVE:
			match _results[slot].status:
				LoadResult.Status.EMPTY:
					_save(slot)
				LoadResult.Status.DAMAGED:
					modal.confirm("存到「%s」？" % SLOT_NAMES[slot], "這份存檔已經損壞，會換成目前的進度。", "存檔", _save.bind(slot))
				_:
					modal.confirm("覆蓋存檔？", "「%s」會換成目前的進度，\n舊進度只保留一份備份。" % SLOT_NAMES[slot], "覆蓋", _save.bind(slot))
		Mode.LOAD:
			_ask_to_load(slot)
		Mode.DELETE:
			modal.confirm("刪除存檔？", "「%s」和它的備份都會刪除，遊戲中無法復原。" % SLOT_NAMES[slot], "刪除", _delete.bind(slot), "取消", true)


## 受保護的存檔不能載入，也不會被覆寫。有較舊的備份時先問要不要讀取，否則問要不要封存後清出欄位。
func _ask_about_protected(slot: SaveStore.Slot) -> void:
	var reason: String = "「%s」%s" % [SLOT_NAMES[slot], SaveTicket.STATUS_TEXTS[_results[slot].status][1]]
	var backup: LoadResult = context.service.inspect_backup(slot)
	if mode == Mode.LOAD and backup.session:
		_shown_backup = backup.session
		var body: String = "%s\n找到%s的備份。讀取後這個欄位仍然受保護，新的進度要存到其他欄位。" % [reason, TopBar.date_text(backup.session.state)]
		var loss: String = _loss_of_loading(slot, backup.session)
		modal.confirm("讀取較舊的備份？", body + ("\n\n" + loss if loss else ""), "讀取備份", _load_backup.bind(slot))
	else:
		modal.confirm("封存後清出欄位？", "%s\n原檔會原樣另存一份，確認無誤後才清出這個欄位。" % reason, "封存", _archive.bind(slot))


func _load_backup(slot: SaveStore.Slot) -> void:
	_finish_loading(context.service.load_confirmed_backup(slot, _shown_backup), "備份已經無法使用。")


func _archive(slot: SaveStore.Slot) -> void:
	var result: SaveStore.ArchiveResult = context.service.archive_save(slot)
	refresh()
	match result.outcome:
		SaveStore.ArchiveResult.Outcome.CLEARED:
			modal.notice("已封存", "原檔另存為：\n%s" % "\n".join(result.files))
		SaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED:
			modal.notice("已封存，欄位還沒清出", "原檔已經完整另存為：\n%s\n但這個欄位還有檔案移除不了，可能正被使用。請稍後再封存一次。" % "\n".join(result.files))
		SaveStore.ArchiveResult.Outcome.NOT_KEPT:
			modal.notice("沒有封存", "無法另存原檔，可能是空間不足或檔案暫時讀不到。這個欄位沒有任何改變。")


func _save(slot: SaveStore.Slot) -> void:
	var result: SaveResult = context.service.save_game(slot)
	refresh()
	if result.status == SaveResult.Status.SAVED:
		modal.notice("存好了", "進度已保存到「%s」。" % SLOT_NAMES[slot])
	else:
		modal.notice("沒有存檔", SAVE_PROBLEMS[result.status])


## 讀檔前先說明會失去什麼，取消時目前遊戲完全不變。
func _ask_to_load(slot: SaveStore.Slot) -> void:
	var found: LoadResult = _results[slot]
	var loss: String = _loss_of_loading(slot, found.session)
	if found.status == LoadResult.Status.RECOVERED:
		var body: String = RECOVERY_TEXTS[found.source][0] % TopBar.date_text(found.session.state)
		if loss:
			body += "\n\n" + loss
		modal.confirm(SaveTicket.RECOVERY_NAMES[found.source], body, RECOVERY_TEXTS[found.source][1], _load.bind(slot))
	elif loss:
		modal.confirm("讀取這份存檔？", loss, "讀取", _load.bind(slot))
	else:
		_load(slot)


## 讀取這一局會失去什麼。沒有時為空字串。
func _loss_of_loading(slot: SaveStore.Slot, next: GameSession) -> String:
	var losses: PackedStringArray = []
	if context.state():
		losses.append("目前還沒存檔的進度會消失。")
	if slot != SaveStore.Slot.EXPLORE and context.service.would_replace_exploration(next):
		losses.append("「探索」欄位裡還有另一份進度，繼續探索後會被取代。")
	var risk: GameService.AutosaveRisk = context.service.autosave_risk(next)
	match risk.kind:
		GameService.AutosaveRisk.Kind.REPLACES:
			var stored: GameState = risk.stored.state
			var progress: String = "%s，%s" % [TopBar.date_text(stored), context.content.catalog.artists[stored.artist.id].name]
			if risk.is_only_draft:
				losses.append("「自動」欄位裡有排好的行程（%s），這份存檔沒有，繼續玩之後會被取代。" % progress)
			elif risk.is_same_seed:
				losses.append("「自動」欄位裡的進度（%s）比這份新，或走了不同的路，繼續玩之後會被取代。" % progress)
			else:
				losses.append("「自動」欄位裡是另一局遊戲（%s），繼續玩之後會被取代。" % progress)
		GameService.AutosaveRisk.Kind.BLOCKED:
			# 讀的就是自動欄位的備份時，視窗已經說明這個欄位仍然受保護。
			if slot != SaveStore.Slot.AUTO:
				losses.append("「自動」欄位目前受保護，讀取後自動存檔寫不進去，請記得手動存檔。")
	return "\n".join(losses)


func _load(slot: SaveStore.Slot) -> void:
	var loaded: GameService.ConfirmedLoad = context.service.load_confirmed(slot, _results[slot].session)
	_finish_loading(loaded, SaveTicket.STATUS_TEXTS.get(loaded.found.status, [""])[0])


## 重新讀取、比對與套用都由 GameService 一次完成，畫面只依結果顯示。沒有套用時目前遊戲不變。
func _finish_loading(loaded: GameService.ConfirmedLoad, unreadable: String) -> void:
	match loaded.outcome:
		GameService.ConfirmedLoad.Outcome.LOADED:
			context.history.clear()
			restart_at(_route_after_loading(context.service.session))
		GameService.ConfirmedLoad.Outcome.CHANGED:
			# 確認視窗開著的時候，存檔可能已經換成另一份進度，例如進入背景時的自動存檔。玩家同意的是原本看到的那一份。
			refresh()
			modal.notice("存檔已經改變", "這個欄位的內容和剛才看到的不一樣了。畫面已經更新，請重新選擇。")
		GameService.ConfirmedLoad.Outcome.UNREADABLE:
			refresh()
			modal.notice("無法讀取", unreadable)


func _delete(slot: SaveStore.Slot) -> void:
	var error: Error = context.service.delete_save(slot)
	refresh()
	if error != OK:
		modal.notice("無法刪除", "檔案可能正被使用，請稍後再試。")


## 有排到一半的行程時直接接著排，否則從工作室開始。
static func _route_after_loading(session: GameSession) -> StringName:
	var has_draft: bool = session.state.phase == GameState.Phase.PLANNING and not session.current_plan().slots.is_empty()
	return Routes.SCHEDULE if has_draft else Routes.OFFICE
