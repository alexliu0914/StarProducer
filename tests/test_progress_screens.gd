extends TestCase
## 以畫面操作確認簽約之後的保存：換頁、返回、背景與關閉，以及保存失敗時的提醒。

const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const ONE: SaveStore.Slot = SaveStore.Slot.MANUAL_1

var _gallery: ScreenGallery
var _viewport: SubViewport


class SwitchableFiles extends SaveFiles:
	var is_broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


func _open(files: SaveFiles = null) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new(), files)
	await tree.process_frame
	return _gallery.shell


## 剛簽下江沐禾，停在工作室，自動槽就是這一局。
func _signed(files: SaveFiles = null) -> AppShell:
	var shell: AppShell = await _open(files)
	_gallery.show("13-office-mu")
	shell.context.service.autosave()
	return shell


func tear_down() -> void:
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null


func _press(shell: AppShell, button_name: String) -> void:
	(shell.screen.get_node("%" + button_name) as Button).pressed.emit()


func _back(shell: AppShell) -> void:
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame


func _stored() -> GameSession:
	return _gallery.store.load_slot(AUTO, ContentLoader.load_catalog().catalog).session


func _body(shell: AppShell) -> String:
	return shell.screen.get_node("%NoticeBody").text


func test_leaving_any_screen_keeps_the_draft() -> void:
	var shell: AppShell = await _signed()
	var session: GameSession = shell.context.service.session
	session.set_slot(0, "shift")
	check(_stored().current_plan().slots.is_empty(), "排入的當下不寫入")
	_press(shell, "ArtistButton")
	check_eq(_stored().current_plan().slots, session.current_plan().slots, "前往其他畫面")
	session.set_slot(1, "vocal")
	await _back(shell)
	check_eq(_stored().current_plan().slots, session.current_plan().slots, "返回")
	for event: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_CLOSE_REQUEST]:
		session.set_slot(event % 5 + 2, "drama")
		shell.propagate_notification(event)
		check_eq(_stored().current_plan().slots, session.current_plan().slots, "通知的當下就寫入，不等下一個畫格")


## 自動槽是另一局時，只是讀取手動存檔再四處看看，不可取代它。
func test_looking_around_after_loading_never_replaces_another_game() -> void:
	var shell: AppShell = await _open()
	_gallery.show("14-saves")
	var formal: String = FileAccess.get_md5(_gallery.store.path(AUTO))
	shell.context.service.load_game(ONE)
	shell.open(Routes.OFFICE, {}, true)
	_press(shell, "ArtistButton")
	await _back(shell)
	shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check_eq(FileAccess.get_md5(_gallery.store.path(AUTO)), formal, "自動槽不變")
	await _back(shell)
	check_eq(_body(shell), "目前的進度已經存在其他欄位，不會遺失。", "回標題前如實說明")
	_press(shell, "NoticeCloseButton")
	shell.context.service.delete_save(ONE)
	await _back(shell)
	check_eq(_body(shell), "還沒存檔的進度會消失。", "讀取的那一份被刪除後，不可再說不會遺失")


func test_the_signing_story_is_saved_when_it_ends_or_is_left() -> void:
	for is_finished: bool in [true, false]:
		var shell: AppShell = await _signed()
		var story: Story = shell.context.content.story
		shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.SIGNED})
		for guard: int in 100:
			if shell.current_route() != Routes.DIALOGUE or not is_finished and guard > 2:
				break
			_press(shell, "AdvanceButton")
		if not is_finished:
			await _back(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "回到工作室")
		var loaded: GameSession = _stored()
		check_eq(loaded.state.story.read, shell.context.service.session.state.story.read, "讀過的部分已保存")
		check_eq(story.can_replay_signing(loaded), not is_finished, "沒看完才提供重看")
		tear_down()
		await tree.process_frame


func test_the_studio_says_truthfully_what_is_saved() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _signed(files)
	shell.context.service.session.set_slot(0, "shift")
	await _back(shell)
	check(_body(shell).contains("進度已自動保存") and _body(shell).contains("「自動」"), "先補存草稿再說明")
	check_eq(_stored().current_plan().slots.size(), 1, "草稿已寫入")
	_press(shell, "NoticeCloseButton")
	files.is_broken = true
	shell.context.service.session.set_slot(1, "shift")
	await _back(shell)
	check(_body(shell).contains("還沒存檔的進度會消失"), "存不進去時不可說已保存")


## 排程時每次換頁都可能保存，同一個問題只提醒一次。結算是另一個階段，仍要提醒。
func test_a_failing_draft_is_reported_once_per_stage() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _signed(files)
	var session: GameSession = shell.context.service.session
	files.is_broken = true
	session.set_slot(0, "shift")
	_press(shell, "ArtistButton")
	await tree.process_frame
	check(shell.screen.modal.is_open() and shell.screen.get_node("%NoticeTitle").text == "自動存檔失敗", "第一次失敗會提醒")
	_press(shell, "NoticeCloseButton")
	session.set_slot(1, "shift")
	await _back(shell)
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "同一週的草稿再次失敗時不再打斷")
	session.commit_week(session.current_plan())
	await tree.process_frame
	check(shell.screen.modal.is_open(), "結算沒有存到，一定要說")
	files.is_broken = false
	_press(shell, "NoticeConfirmButton")
	check_eq(_stored().state.phase, GameState.Phase.REPORT, "重試之後補存的是結算後的進度")


func test_another_draft_of_the_same_week_is_described_before_loading() -> void:
	var shell: AppShell = await _signed()
	var session: GameSession = shell.context.service.session
	session.set_slot(0, "drama")
	shell.context.service.save_game(ONE)
	session.set_slot(0, "shift")
	_press(shell, "SaveButton")
	_press(shell, "LoadTab")
	(shell.screen.get_node("%%Tickets/Ticket%d" % ONE) as Button).pressed.emit()
	check(_body(shell).contains("排好的行程（第 1 週，江沐禾）"), "說明會失去的是行程：%s" % _body(shell))
	check(not _body(shell).contains("比這份新"), "不可說成較新的進度")
	_press(shell, "NoticeCloseButton")
	check_eq(session.current_plan().slots, {0: "shift"} as Dictionary[int, String], "取消後不變")


## 簽約前也一樣：已經另存到手動欄位、或由手動欄位讀取時，不可說會消失。
func test_an_exploration_kept_in_a_manual_slot() -> void:
	var files: SaveFiles = SaveFiles.new()
	var shell: AppShell = await _open(files)
	_gallery.show("05-riverside")
	shell.context.service._copies.clear()
	shell.context.service.save_game(SaveStore.Slot.MANUAL_1)
	shell.context.service.delete_save(SaveStore.Slot.EXPLORE)
	shell.open(Routes.OFFICE, {}, true)
	shell.context.service.delete_save(SaveStore.Slot.EXPLORE)
	shell.context.service.load_game(SaveStore.Slot.MANUAL_1)
	await _back(shell)
	check(_body(shell).contains("不會遺失"), "%s" % _body(shell))


## 再試也不會改變的問題不請玩家重試，換欄位也一樣時不建議換欄位。
func test_the_reminder_only_offers_what_can_work() -> void:
	var shell: AppShell = await _signed()
	for sample: Array in [[SaveResult.Cause.WRITE, true, true], [SaveResult.Cause.PROTECTED, false, true], [SaveResult.Cause.INVALID_STATE, false, false]]:
		shell._warned_session = null
		shell._on_autosaved(SaveResult.new(SaveResult.Status.IO_ERROR, "", sample[0]))
		await tree.process_frame
		check_eq([(shell.screen.get_node("%NoticeConfirmButton") as Control).is_visible_in_tree(), _body(shell).contains("手動存檔")], [sample[1], sample[2]], "%s" % SaveResult.Cause.find_key(sample[0]))
		shell.screen.modal.close()
