extends TestCase
## 畫面導覽：返回鍵、換場、焦點與資源釋放。探索與簽約的流程在 test_scouting_flow.gd。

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


func test_android_back_closes_windows_first_then_steps_back() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	_press(shell, "ExploreButton")
	shell.screen.select(shell.context.world.locations["theatre"])
	_gallery.play("yuan", [Story.MEET])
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
	shell.curtain.instant = true
	shell.screen.go_back()
	shell.curtain.instant = false
	# 正要離開工作室時按返回，不可開啟「回到標題」的確認視窗。
	_press(shell, "ExploreButton")
	var leaving: GameScreen = shell.screen
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame
	check(is_instance_valid(leaving) and not leaving.modal.is_open(), "離開中的畫面不處理返回鍵")
	await tree.create_timer(Curtain.DURATION * 2 + 0.3).timeout
	check_eq(shell.current_route(), Routes.CITY_MAP, "照常前往地圖")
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
		"08c-profile-mu-auditioned": ["bg_riverside", library.figure("mu", "default", "smile")],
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


