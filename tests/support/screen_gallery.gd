class_name ScreenGallery
extends RefCounted
## 依固定順序開啟每個主要畫面，供版面測試與截圖共用。使用獨立的存檔目錄。

const DIRECTORY: String = "user://gallery_saves"
const SETTINGS_PATH: String = "user://gallery_settings.json"
## 截圖檔名與標題。
const NAMES: Dictionary[String, String] = {
	"01-title": "標題畫面",
	"01b-new-game-warning": "新遊戲提醒",
	"02-prologue": "開場劇情",
	"03-office": "經紀公司主畫面",
	"03b-settings": "設定",
	"04-city-map": "城市探索地圖",
	"05-riverside": "河岸廣場",
	"06-theatre": "小劇場",
	"07-dialogue-mu": "人物對話：江沐禾",
	"07b-dialogue-yuan": "人物對話：許知遠",
	"07c-dialogue-choices": "人物對話（選項）",
	"08-profile-mu": "人物資料：江沐禾",
	"08b-profile-yuan": "人物資料：許知遠",
	"09-contract-mu": "簽約確認：江沐禾",
	"09b-contract-yuan": "簽約確認：許知遠",
	"09c-contract-confirm": "簽約確認視窗",
	"10-saves": "存檔與讀檔",
	"10b-load-problems": "讀檔（各種狀態）",
	"10c-recover-backup": "從備份恢復",
	"10d-recover-interrupted": "中斷存檔恢復",
}

var shell: AppShell
var store: SaveStore = SaveStore.new(DIRECTORY)


static func create(parent: Node, library: ArtLibrary = ArtLibrary.new()) -> ScreenGallery:
	var gallery: ScreenGallery = ScreenGallery.new()
	gallery.clean()
	gallery._write_sample_saves()
	gallery.shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	gallery.shell.context = UiContext.new(gallery.store, SettingsStore.new(SETTINGS_PATH), library)
	parent.add_child(gallery.shell)
	gallery.shell.curtain.instant = true
	return gallery


## 開啟指定畫面並停在可檢查的狀態。
func show(screen_name: String) -> void:
	var riverside: Dictionary = {"location": "riverside"}
	var theatre: Dictionary = {"location": "theatre"}
	shell.context.service.start_new_game(42)
	match screen_name:
		"01-title":
			shell.open(Routes.TITLE, {}, true)
		"01b-new-game-warning":
			shell.open(Routes.TITLE, {}, true)
			shell.screen.get_node("%StartButton").pressed.emit()
		"02-prologue":
			shell.open(Routes.PROLOGUE, {}, true)
			shell.screen.get_node("%AdvanceButton").pressed.emit()
			shell.screen._fade.kill()
			shell.screen.get_node("%StoryLabel").modulate.a = 1.0
		"03-office":
			shell.open(Routes.OFFICE, {}, true)
		"03b-settings":
			shell.open(Routes.OFFICE, {}, true)
			shell.screen.modal.show_settings()
		"04-city-map":
			shell.open(Routes.CITY_MAP)
			shell.screen.select(shell.context.story.locations["riverside"])
		"05-riverside":
			shell.open(Routes.LOCATION, riverside)
			shell.screen.get_node("%ObserveButton").pressed.emit()
		"06-theatre":
			shell.context.prototype.talked["theatre"] = true
			shell.open(Routes.LOCATION, theatre)
		"07-dialogue-mu":
			_open_dialogue(riverside, 3)
		"07b-dialogue-yuan":
			_open_dialogue(theatre, 1)
		"07c-dialogue-choices":
			_open_dialogue(theatre, 2)
		"08-profile-mu":
			shell.open(Routes.PROFILE, riverside)
		"08b-profile-yuan":
			shell.open(Routes.PROFILE, theatre)
		"09-contract-mu":
			shell.open(Routes.CONTRACT, riverside)
		"09b-contract-yuan":
			shell.open(Routes.CONTRACT, theatre)
		"09c-contract-confirm":
			shell.open(Routes.CONTRACT, theatre)
			shell.screen.get_node("%SignButton").pressed.emit()
		"10-saves":
			shell.open(Routes.SAVES, {"saving": true})
		"10b-load-problems":
			shell.open(Routes.SAVES)
			_show_problem_tickets()
		"10c-recover-backup":
			arrange_backup_recovery(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)
		"10d-recover-interrupted":
			arrange_interrupted_save(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)


func close() -> void:
	shell.queue_free()
	clean()


func clean() -> void:
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		store.delete(slot)
	DirAccess.remove_absolute(DIRECTORY)
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


## 每次點擊後立刻顯示完整句子。
func _open_dialogue(params: Dictionary, clicks: int) -> void:
	shell.open(Routes.DIALOGUE, params)
	for click: int in clicks:
		shell.screen.advance()


## 正式檔損壞，備份停在第 2 週。
func arrange_backup_recovery(slot: SaveStore.Slot) -> void:
	var older: PackedByteArray = _sample(SaveStore.Slot.AUTO)
	store.delete(slot)
	_write(store.path(slot), "damaged".to_utf8_buffer())
	_write(store.path(slot, SaveStore.BACKUP), older)


## 存檔在最後一次改名前中斷：第 2 週已成為備份，第 3 週已完整寫入暫存檔。
func arrange_interrupted_save(slot: SaveStore.Slot) -> void:
	var older: PackedByteArray = _sample(SaveStore.Slot.AUTO)
	var newer: PackedByteArray = _sample(SaveStore.Slot.MANUAL_1)
	store.delete(slot)
	_write(store.path(slot, SaveStore.BACKUP), older)
	_write(store.path(slot, SaveStore.TEMPORARY), newer)


func _ask_to_load(slot: SaveStore.Slot) -> void:
	shell.open(Routes.SAVES)
	shell.screen.get_node("%%Tickets/Ticket%d" % slot).pressed.emit()


func _sample(slot: SaveStore.Slot) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(store.path(slot))


func _write(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## 同時顯示兩種恢復來源、暫時無法讀取、版本不同，以及大金額的進度。
func _show_problem_tickets() -> void:
	var catalog: Catalog = shell.context.content.catalog
	var recovered: LoadResult = store.load_slot(SaveStore.Slot.AUTO, catalog)
	recovered.status = LoadResult.Status.RECOVERED
	recovered.source = LoadResult.Source.INTERRUPTED
	var rich: LoadResult = store.load_slot(SaveStore.Slot.MANUAL_1, catalog)
	rich.status = LoadResult.Status.RECOVERED
	rich.source = LoadResult.Source.BACKUP
	rich.session.state.week = 520
	rich.session.state.cash = 123456789
	rich.session.state.phase = GameState.Phase.REPORT
	var results: Array[LoadResult] = [recovered, rich,
		LoadResult.failed(LoadResult.Status.UNREADABLE, ""), LoadResult.failed(LoadResult.Status.INCOMPATIBLE_CATALOG, "")]
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		var ticket: SaveTicket = shell.screen.get_node("%%Tickets/Ticket%d" % slot)
		ticket.show_slot(shell.context.art, catalog, SavesScreen.SLOT_NAMES[slot], results[slot])


## 依序為進行中、另一位藝人、損壞與空白。
func _write_sample_saves() -> void:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	for sample: Array in [[SaveStore.Slot.AUTO, "mu", 2], [SaveStore.Slot.MANUAL_1, "yuan", 3]]:
		var session: GameSession = GameSession.new_game(catalog, 42)
		session.sign_artist(sample[1])
		while session.state.week < sample[2]:
			for slot: int in [0, 3, 6, 9, 12, 15]:
				session.set_slot(slot, "shift")
			session.commit_week(session.state.plan)
			session.close_report()
		store.save(sample[0], session)
	var damaged: FileAccess = FileAccess.open(store.path(SaveStore.Slot.MANUAL_2), FileAccess.WRITE)
	damaged.store_string("damaged")
