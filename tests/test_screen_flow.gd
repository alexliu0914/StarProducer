extends TestCase
## 由標題操作到簽約確認、返回鍵、換場，以及原型不影響正式狀態與存檔。

var _gallery: ScreenGallery
var _viewport: SubViewport


func _open() -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	await tree.process_frame
	return _gallery.shell


func tear_down() -> void:
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null


func _press(shell: AppShell, button_name: String) -> void:
	var button: Button = shell.screen.get_node("%" + button_name)
	check(button.is_visible_in_tree() and not button.disabled, "%s 應可按" % button_name)
	button.pressed.emit()


func _saved_files() -> Dictionary:
	var files: Dictionary = {}
	for file: String in DirAccess.get_files_at(ScreenGallery.DIRECTORY):
		files[file] = FileAccess.get_md5(ScreenGallery.DIRECTORY.path_join(file))
	return files


func test_plays_from_title_to_contract_for_both_artists() -> void:
	for sample: Array in [["riverside", "江沐禾"], ["theatre", "許知遠"]]:
		var shell: AppShell = await _open()
		var files: Dictionary = _saved_files()
		_press(shell, "StartButton")
		_press(shell, "NoticeConfirmButton")
		check_eq(shell.current_route(), Routes.PROLOGUE, "開場")
		for page: int in shell.context.story.prologue_pages.size():
			_press(shell, "AdvanceButton")
		check_eq(shell.current_route(), Routes.OFFICE, "主畫面")
		var session: GameSession = shell.context.service.session
		check_eq([session.state.week, session.state.cash], [1, 60000], "初始資金來自正式資料")

		_press(shell, "ExploreButton")
		check(shell.screen.get_node("%TravelButton").disabled, "還沒選地點不可前往")
		shell.screen.get_node("%%Pins/Pin_%s" % sample[0]).pressed.emit()
		_press(shell, "TravelButton")
		check_eq(shell.current_route(), Routes.LOCATION, "地點")
		check(shell.screen.get_node("%ProfileButton").disabled, "交談前看不到人物資料")
		_press(shell, "ObserveButton")
		check_eq(shell.screen.get_node("%NarrationLabel").text, shell.context.story.locations[sample[0]].observation, "觀察內容")
		_press(shell, "TalkButton")
		check_eq(shell.screen.get_node("%NameLabel").text, sample[1], "對話人物")
		_finish_dialogue(shell)
		check_eq(shell.current_route(), Routes.PROFILE, "人物資料")
		check_eq(shell.screen.get_node("%NameLabel").text, sample[1], "人物資料姓名")
		_press(shell, "SignButton")
		check_eq(shell.current_route(), Routes.CONTRACT, "簽約確認")
		check_eq([shell.screen.get_node("%CompanyShare").text, shell.screen.get_node("%ArtistShare").text], ["40%", "60%"], "分帳來自正式資料")
		_press(shell, "SignButton")
		_press(shell, "NoticeConfirmButton")
		check(shell.screen.get_node("%NoticeBody").text.contains("沒有寫入存檔"), "說明原型到此為止")

		check(shell.context.service.session == session, "沒有更換遊戲")
		check_eq(session.state.phase, GameState.Phase.SCOUTING, "沒有真的簽約")
		check(session.state.artist == null, "沒有藝人")
		check_eq(_saved_files(), files, "沒有新增或改動任何存檔")
		_press(shell, "NoticeConfirmButton")
		check_eq(shell.current_route(), Routes.OFFICE, "回到工作室")
		tear_down()
		await tree.process_frame


## 每次選第一個選項，直到離開對話。
func _finish_dialogue(shell: AppShell) -> void:
	for step: int in 40:
		if shell.current_route() != Routes.DIALOGUE:
			return
		var choices: Control = shell.screen.get_node("%Choices")
		if choices.visible:
			(choices.get_child(0) as Button).pressed.emit()
		else:
			_press(shell, "AdvanceButton")
	check(false, "對話沒有結束")


func test_skipping_dialogue_keeps_the_final_choice() -> void:
	var shell: AppShell = await _open()
	_gallery.show("05-riverside")
	_press(shell, "TalkButton")
	_press(shell, "SkipButton")
	check(shell.screen.get_node("%Choices").visible, "仍可選擇下一步")
	shell.screen.get_node("%Choices").get_child(1).pressed.emit()
	check_eq(shell.current_route(), Routes.LOCATION, "回到地點")
	check(not shell.screen.get_node("%ProfileButton").disabled, "聊過後可看人物資料")


func test_android_back_closes_windows_first_then_steps_back() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	_press(shell, "ExploreButton")
	shell.screen.select(shell.context.story.locations["theatre"])
	_press(shell, "TravelButton")
	shell.screen.modal.show_settings()
	var expected: Array[StringName] = [Routes.LOCATION, Routes.CITY_MAP, Routes.OFFICE, Routes.OFFICE]
	for step: int in expected.size():
		shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await tree.process_frame
		check_eq(shell.current_route(), expected[step], "第 %d 次返回" % (step + 1))
	check(shell.screen.modal.is_open(), "離開工作室前先確認")
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not shell.screen.modal.is_open(), "再按一次關閉確認視窗")
	check_eq(shell.current_route(), Routes.OFFICE, "仍在工作室")


func test_back_is_ignored_while_changing_screens() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	_press(shell, "ExploreButton")
	shell.curtain.instant = false
	shell.screen.go_back()
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check_eq(shell.curtain.mouse_filter, Control.MOUSE_FILTER_STOP, "換場時擋住觸控")
	await tree.create_timer(Curtain.DURATION * 2 + 0.3).timeout
	check_eq(shell.current_route(), Routes.OFFICE, "只返回一次")
	check(not shell.screen.modal.is_open(), "沒有把返回鍵帶到下一個畫面")
	check_eq(shell.curtain.mouse_filter, Control.MOUSE_FILTER_IGNORE, "換場後恢復操作")


## 用真正的按鍵事件連按。滑鼠由幕擋住，鍵盤與手把必須另外處理。
func test_repeated_confirm_key_changes_screen_only_once() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	shell.curtain.instant = false
	for attempt: int in 4:
		_push_confirm()
		await tree.process_frame
	await tree.create_timer(Curtain.DURATION * 2 + 0.3).timeout
	check_eq(shell.current_route(), Routes.CITY_MAP, "只進到地圖")
	shell.curtain.instant = true
	shell.screen.go_back()
	check_eq(shell.current_route(), Routes.OFFICE, "返回一次就回到工作室")


## 新畫面在幕拉開前就有預設焦點，此時的確認鍵不可生效。
func test_confirm_key_is_ignored_until_the_new_screen_is_revealed() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	var files: Dictionary = _saved_files()
	shell.curtain.instant = false
	shell.open(Routes.PROLOGUE, {}, true)
	await _mash_confirm_while_changing(shell)
	check_eq(shell.current_route(), Routes.PROLOGUE, "停在開場")
	check(shell.screen.get_node("%PageLabel").text.begins_with("1／"), "沒有跳過劇情，實際 %s" % shell.screen.get_node("%PageLabel").text)
	shell.open(Routes.SAVES, {"saving": true}, true)
	await _mash_confirm_while_changing(shell)
	check(not shell.screen.modal.is_open(), "沒有開啟覆蓋存檔的視窗")
	check_eq(_saved_files(), files, "沒有覆蓋存檔")
	_push_confirm()
	check(shell.screen.modal.is_open(), "幕拉開後確認鍵恢復作用")


## 換場期間每一格都按一次確認鍵，到幕拉開為止。
func _mash_confirm_while_changing(shell: AppShell) -> void:
	var presses: int = 0
	while shell.curtain.mouse_filter == Control.MOUSE_FILTER_STOP:
		_push_confirm()
		presses += 1
		await tree.process_frame
	check(presses > 5, "換場期間按了 %d 次" % presses)


func _push_confirm() -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = pressed
		_viewport.push_input(event)


func test_every_screen_can_be_operated_without_touch() -> void:
	await _open()
	for screen_name: String in ScreenGallery.NAMES:
		_gallery.show(screen_name)
		await tree.process_frame
		check(_viewport.gui_get_focus_owner() != null, "%s 沒有可操作的焦點" % screen_name)


func test_returning_to_the_title_ends_the_game() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	shell.screen.go_back()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.TITLE, "回到標題")
	check(shell.context.state() == null, "如提示所說，未存檔的進度已結束")
	_press(shell, "LoadButton")
	check(not shell.screen.get_node("%SaveTab").visible, "沒有進行中的遊戲可存")


func test_every_screen_opens_without_any_art() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1600, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new("res://none", "res://none"))
	for screen_name: String in ScreenGallery.NAMES:
		_gallery.show(screen_name)
		await tree.process_frame
		check(_gallery.shell.screen.is_visible_in_tree(), screen_name)


## 大型背景只在使用中的畫面保留，離開後立即釋放，不會越走越吃記憶體。
func test_only_the_current_screen_keeps_its_large_art() -> void:
	var shell: AppShell = await _open()
	var library: ArtLibrary = shell.context.art
	var expected: Dictionary[String, Array] = {
		"01-title": ["bg_title"],
		"03-office": ["bg_office"],
		"04-city-map": ["bg_city_map"],
		"05-riverside": ["bg_riverside", library.figure("mu", "default", "neutral")],
		"06-theatre": ["bg_theatre", library.figure("yuan", "default", "neutral")],
		"08-profile-mu": ["bg_riverside", library.figure("mu", "default", "smile")],
	}
	for screen_name: String in expected:
		_gallery.show(screen_name)
		await tree.process_frame
		await tree.process_frame
		var loaded: Array = []
		for asset: ArtAsset in library.assets.values():
			if asset.category != "icon" and ResourceLoader.has_cached(asset.file):
				loaded.append(asset.id)
		check_eq(loaded, expected[screen_name], "%s 載入的大型圖片" % screen_name)


func test_signed_game_cannot_sign_again() -> void:
	var shell: AppShell = await _open()
	check(shell.context.service.load_game(SaveStore.Slot.AUTO).session != null, "讀取已簽約的遊戲")
	shell.open(Routes.PROFILE, {"location": "riverside"}, true)
	check(shell.screen.get_node("%SignButton").disabled, "已簽約的藝人")
	check_eq(shell.screen.get_node("%SignButton").text, "已經簽約", "已簽約的藝人")
	shell.open(Routes.PROFILE, {"location": "theatre"}, true)
	check_eq(shell.screen.get_node("%SignButton").text, "名額已滿", "另一位新人")


func test_restarting_clears_prototype_progress() -> void:
	var shell: AppShell = await _open()
	shell.context.prototype.talked["riverside"] = true
	_press(shell, "StartButton")
	_press(shell, "NoticeConfirmButton")
	check(shell.context.prototype.talked.is_empty(), "新遊戲重新開始探索")
