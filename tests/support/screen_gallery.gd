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
	"03-office": "工作室：尚未簽約",
	"03b-settings": "設定",
	"04-city-map": "城市探索地圖",
	"05-riverside": "河岸廣場：剛遇見",
	"05b-riverside-observed": "河岸廣場：觀察並交談後",
	"05c-riverside-ready": "河岸廣場：試演後",
	"06-theatre": "小劇場：剛遇見",
	"06b-theatre-talked": "小劇場：交談後",
	"07-dialogue-mu": "人物對話：江沐禾",
	"07b-dialogue-yuan": "人物對話：許知遠",
	"07c-dialogue-choices": "對話選項",
	"07d-meet-mu": "初次相遇：江沐禾",
	"07e-meet-yuan": "初次相遇：許知遠",
	"08-profile-mu-unknown": "人物資料：剛遇見",
	"08b-profile-mu-talked": "人物資料：交談後",
	"08c-profile-mu-auditioned": "人物資料：試演後",
	"08d-profile-yuan-auditioned": "人物資料：許知遠試演後",
	"08e-candidates-partial": "新人筆記：比較中",
	"08f-candidates-ready": "新人筆記：兩位都試演過",
	"09-audition-mu": "試演：江沐禾",
	"09b-audition-mu-reveal": "試演揭露：歌藝",
	"09c-audition-yuan-reveal": "試演揭露：演技",
	"09d-review-yuan": "試演後評價",
	"10-invite-mu": "簽約邀請",
	"11-contract-mu": "正式簽約：江沐禾",
	"11b-contract-yuan": "正式簽約：許知遠",
	"11c-contract-confirm": "簽約確認視窗",
	"12-signed-mu": "簽約成功：江沐禾",
	"12b-signed-yuan": "簽約成功：許知遠",
	"12c-autosave-failed": "自動存檔失敗",
	"13-office-mu": "簽約後的工作室：江沐禾",
	"13b-office-yuan": "簽約後的工作室：許知遠",
	"13c-profile-signed": "已簽約的人物資料",
	"13d-empty-riverside": "簽約後的河岸廣場",
	"13e-rival-place": "對手所在的小劇場",
	"13f-rival-dialogue": "與對手對話",
	"13g-rival-first-meeting": "初次見面就是對手",
	"14-saves": "存檔與讀檔",
	"14b-load-problems": "讀檔（各種狀態）",
	"14c-recover-backup": "從備份恢復",
	"14d-recover-interrupted": "中斷存檔恢復",
}

var shell: AppShell
var store: SaveStore


static func create(parent: Node, library: ArtLibrary = ArtLibrary.new(), files: SaveFiles = null) -> ScreenGallery:
	var gallery: ScreenGallery = ScreenGallery.new()
	gallery.store = SaveStore.new(DIRECTORY, files if files else SaveFiles.new())
	gallery.clean()
	gallery._write_sample_saves()
	gallery.shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	gallery.shell.context = UiContext.new(gallery.store, SettingsStore.new(SETTINGS_PATH), library)
	parent.add_child(gallery.shell)
	gallery.shell.curtain.instant = true
	return gallery


## 開啟指定畫面並停在可檢查的狀態。每次都是新的遊戲，探索進度由正式劇情推進。
func show(screen_name: String) -> void:
	var service: GameService = shell.context.service
	service.start_new_game(42)
	# 探索會自動存檔，先清掉上一個畫面留下的內容。
	store.delete(SaveStore.Slot.EXPLORE)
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
			shell.screen.select(shell.context.world.locations["riverside"])
		"05-riverside":
			play("mu", [Story.MEET])
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"05b-riverside-observed":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"05c-riverside-ready":
			play("mu")
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"06-theatre":
			play("yuan", [Story.MEET])
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"06b-theatre-talked":
			play("yuan", [Story.MEET, Story.TALK])
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"07-dialogue-mu":
			play("mu", [Story.MEET])
			_read_until("mu", Story.TALK, "mu_talk_notice")
		"07b-dialogue-yuan":
			play("yuan", [Story.MEET])
			_read_until("yuan", Story.TALK, "yuan_dream_mother")
		"07c-dialogue-choices":
			play("yuan", [Story.MEET])
			_read_until("yuan", Story.TALK, "yuan_dream_ask")
		"07d-meet-mu":
			_read_until("mu", Story.MEET, "mu_meet_crowd")
		"07e-meet-yuan":
			_read_until("yuan", Story.MEET, "yuan_meet_audience")
		"08-profile-mu-unknown":
			play("mu", [Story.MEET])
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08b-profile-mu-talked":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08c-profile-mu-auditioned":
			play("mu")
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08d-profile-yuan-auditioned":
			play("yuan")
			shell.open(Routes.PROFILE, {"artist": "yuan"})
		"08e-candidates-partial":
			play("mu", [Story.MEET, Story.OBSERVE])
			shell.open(Routes.CANDIDATES)
		"08f-candidates-ready":
			play("mu")
			play("yuan")
			shell.open(Routes.CANDIDATES)
		"09-audition-mu":
			play("mu", [Story.MEET, Story.TALK])
			_read_until("mu", Story.AUDITION, "mu_audition_original", ["original"])
		"09b-audition-mu-reveal":
			play("mu", [Story.MEET, Story.TALK])
			_read_until("mu", Story.AUDITION, "mu_audition_result", ["original"])
		"09c-audition-yuan-reveal":
			play("yuan", [Story.MEET, Story.TALK])
			_read_until("yuan", Story.AUDITION, "yuan_audition_result", ["improv"])
		"09d-review-yuan":
			play("yuan", [Story.MEET, Story.TALK])
			_read_until("yuan", Story.AUDITION, "yuan_review_improv", ["improv"])
		"10-invite-mu":
			play("mu")
			_read_until("mu", Story.INVITE, "mu_invite_ask")
		"11-contract-mu":
			play("mu")
			shell.open(Routes.CONTRACT, {"artist": "mu"})
		"11b-contract-yuan":
			play("yuan")
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
		"11c-contract-confirm":
			play("yuan")
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
			shell.screen.get_node("%SignButton").pressed.emit()
		"12-signed-mu":
			sign_with("mu")
			_read_until("mu", Story.SIGNED, "mu_signed_hello")
		"12b-signed-yuan":
			sign_with("yuan")
			_read_until("yuan", Story.SIGNED, "yuan_signed_rival")
		"12c-autosave-failed":
			sign_with("mu")
			_read_until("mu", Story.SIGNED, "mu_signed_name")
			shell._save_problem = SaveResult.new(SaveResult.Status.IO_ERROR)
			shell._report_save_problem()
		"13-office-mu":
			sign_with("mu")
			shell.open(Routes.OFFICE, {}, true)
		"13b-office-yuan":
			sign_with("yuan")
			shell.open(Routes.OFFICE, {}, true)
		"13c-profile-signed":
			sign_with("mu")
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"13d-empty-riverside":
			sign_with("mu")
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"13e-rival-place":
			sign_with("mu")
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"13f-rival-dialogue":
			play("yuan", [Story.MEET])
			sign_with("mu")
			_read_until("yuan", Story.TALK, "yuan_rival_company")
		"13g-rival-first-meeting":
			sign_with("yuan")
			_read_until("mu", Story.TALK, "mu_rival_first_name")
		"14-saves":
			play("mu")
			shell.open(Routes.SAVES, {"saving": true})
		"14b-load-problems":
			shell.open(Routes.SAVES)
			_show_problem_tickets()
		"14c-recover-backup":
			arrange_backup_recovery(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)
		"14d-recover-interrupted":
			arrange_interrupted_save(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)


## 以正式劇情推進目前遊戲，預設走到試演結束。
func play(artist_id: String, actions: Array = [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]) -> void:
	for action: String in actions:
		Scout.play(shell.context.content.story, shell.context.service.session, artist_id, action)


## 簽約但不寫入自動存檔，避免改動準備好的存檔槽。
func sign_with(artist_id: String) -> void:
	play(artist_id)
	sign_quietly(artist_id)


func sign_quietly(artist_id: String) -> void:
	var service: GameService = shell.context.service
	service.session.progressed.disconnect(service.autosave)
	service.session.sign_artist(artist_id)
	service.session.progressed.connect(service.autosave)


## 開啟對話並前進到指定節點，每句都完整顯示。
func _read_until(artist_id: String, action: String, step_id: String, picks: Array = []) -> void:
	shell.open(Routes.DIALOGUE, {"artist": artist_id, "action": action})
	var screen: DialogueScreen = shell.screen
	while screen._player.step.id != step_id:
		if screen._player.is_waiting_for_choice():
			screen._choose(picks.pop_front() if not picks.is_empty() else screen._player.step.options[0].id)
		else:
			screen.advance()
	if screen._typing.is_running():
		screen.advance()


func close() -> void:
	shell.queue_free()
	clean()


func clean() -> void:
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		store.delete(slot)
	DirAccess.remove_absolute(DIRECTORY)
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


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
	var exploring: LoadResult = LoadResult.new()
	exploring.status = LoadResult.Status.LOADED
	exploring.session = shell.context.service.session
	exploring.saved_at = recovered.saved_at
	var results: Array[LoadResult] = [recovered, rich,
		LoadResult.failed(LoadResult.Status.UNREADABLE, ""), LoadResult.failed(LoadResult.Status.INCOMPATIBLE_CATALOG, ""), exploring]
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		var ticket: SaveTicket = shell.screen.get_node("%%Tickets/Ticket%d" % slot)
		ticket.show_slot(shell.context.art, catalog, SavesScreen.SLOT_NAMES[slot], results[slot])


## 依序為進行中、另一位藝人、損壞與空白。
func _write_sample_saves() -> void:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	for sample: Array in [[SaveStore.Slot.AUTO, "mu", 2], [SaveStore.Slot.MANUAL_1, "yuan", 3]]:
		var session: GameSession = GameSession.new_game(catalog, 42)
		Scout.sign(session, sample[1])
		while session.state.week < sample[2]:
			for slot: int in [0, 3, 6, 9, 12, 15]:
				session.set_slot(slot, "shift")
			session.commit_week(session.state.plan)
			session.close_report()
		store.save(sample[0], session)
	var damaged: FileAccess = FileAccess.open(store.path(SaveStore.Slot.MANUAL_2), FileAccess.WRITE)
	damaged.store_string("damaged")
