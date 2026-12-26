class_name SavesScreen
extends GameScreen
## 存檔與讀檔。只透過 GameService 操作，不直接碰檔案。

enum Mode { SAVE, LOAD, DELETE }

const TICKET: PackedScene = preload("res://scenes/components/save_ticket.tscn")
const SLOT_NAMES: Dictionary[SaveStore.Slot, String] = {
	SaveStore.Slot.AUTO: "自動",
	SaveStore.Slot.MANUAL_1: "壹",
	SaveStore.Slot.MANUAL_2: "貳",
	SaveStore.Slot.MANUAL_3: "參",
}
## 招牌文字與說明。
const MODE_TEXTS: Dictionary[Mode, Array] = {
	Mode.SAVE: ["存檔", "選一個槽保存目前進度。自動存檔由遊戲寫入。"],
	Mode.LOAD: ["讀取存檔", "選擇要繼續的進度。"],
	Mode.DELETE: ["刪除存檔", "選擇要刪除的存檔，備份也會一起刪除。"],
}
const SAVE_PROBLEMS: Dictionary[SaveResult.Status, String] = {
	SaveResult.Status.NO_GAME: "目前沒有進行中的遊戲。",
	SaveResult.Status.PROTECTED: "這個槽裡有目前無法讀取的存檔。為了不毀掉它，請換一個槽，或先刪除。",
	SaveResult.Status.INVALID_STATE: "目前的遊戲狀態無法存檔，原有存檔沒有改變。",
	SaveResult.Status.IO_ERROR: "寫入失敗，可能是空間不足。原有存檔沒有改變。",
}

var mode: Mode

var _tickets: Dictionary[SaveStore.Slot, SaveTicket] = {}
var _results: Dictionary[SaveStore.Slot, LoadResult] = {}


func _setup() -> void:
	setup_top_bar(%TopBar)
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
	(%TopBar as TopBar).show_place(context.art, MODE_TEXTS[mode][0], "icon_save", UiTokens.CORAL if mode == Mode.DELETE else UiTokens.AMBER)
	%HintLabel.text = MODE_TEXTS[mode][1]
	refresh()


func refresh() -> void:
	for slot: SaveStore.Slot in _tickets:
		var result: LoadResult = context.service.inspect(slot)
		_results[slot] = result
		_tickets[slot].show_slot(context.art, context.content.catalog, SLOT_NAMES[slot], result)
		match mode:
			Mode.SAVE:
				_tickets[slot].disabled = slot == SaveStore.Slot.AUTO
			Mode.LOAD:
				_tickets[slot].disabled = result.session == null
			Mode.DELETE:
				_tickets[slot].disabled = result.status == LoadResult.Status.EMPTY


func _pick(slot: SaveStore.Slot) -> void:
	match mode:
		Mode.SAVE:
			if _results[slot].status == LoadResult.Status.EMPTY:
				_save(slot)
			else:
				modal.confirm("覆蓋存檔？", "「%s」原本的進度會變成備份，再存一次後就會消失。" % SLOT_NAMES[slot], "覆蓋", _save.bind(slot))
		Mode.LOAD:
			if context.state():
				modal.confirm("讀取這份存檔？", "目前還沒存檔的進度會消失。", "讀取", _load.bind(slot))
			else:
				_load(slot)
		Mode.DELETE:
			modal.confirm("刪除存檔？", "「%s」和它的備份都會刪除，無法復原。" % SLOT_NAMES[slot], "刪除", _delete.bind(slot), "取消", true)


func _save(slot: SaveStore.Slot) -> void:
	var result: SaveResult = context.service.save_game(slot)
	refresh()
	if result.status == SaveResult.Status.SAVED:
		modal.notice("存好了", "進度已保存到「%s」。" % SLOT_NAMES[slot])
	else:
		modal.notice("沒有存檔", SAVE_PROBLEMS[result.status])


func _load(slot: SaveStore.Slot) -> void:
	var result: LoadResult = context.service.load_game(slot)
	if result.session == null:
		refresh()
		modal.notice("無法讀取", SaveTicket.STATUS_TEXTS[result.status][0])
		return
	context.prototype = PrototypeState.new()
	if result.status == LoadResult.Status.RECOVERED:
		modal.confirm("已由備份恢復", "最新的存檔無法使用，這是第 %d 週的進度，可能比你記得的早。" % result.session.state.week,
			"繼續遊戲", restart_at.bind(Routes.OFFICE), "留在這裡")
	else:
		restart_at(Routes.OFFICE)


func _delete(slot: SaveStore.Slot) -> void:
	var error: Error = context.service.delete_save(slot)
	refresh()
	if error != OK:
		modal.notice("無法刪除", "檔案可能正被使用，請稍後再試。")
