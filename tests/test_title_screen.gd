extends TestCase

const SETTINGS_PATH: String = "user://test_title_settings.json"
## 不可讀取玩家真正的存檔。
const SAVES_DIRECTORY: String = "user://test_title_saves"
const MIN_TOUCH_HEIGHT: float = 96.0

var _viewport: SubViewport


func _open_title(size: Vector2i = Vector2i(1280, 720)) -> TitleScreen:
	_viewport = SubViewport.new()
	_viewport.size = size
	tree.root.add_child(_viewport)
	var screen: TitleScreen = load("res://scenes/title.tscn").instantiate()
	screen.context = UiContext.new(SaveStore.new(SAVES_DIRECTORY), SettingsStore.new(SETTINGS_PATH))
	_viewport.add_child(screen)
	await tree.process_frame
	await tree.process_frame
	return screen


func _close_title() -> void:
	_viewport.queue_free()
	tree.root.content_scale_factor = 1.0
	DirAccess.remove_absolute(SETTINGS_PATH)
	await tree.process_frame


func _press(screen: TitleScreen, button_name: String) -> void:
	(screen.get_node("%" + button_name) as Button).pressed.emit()


func test_menu_state_and_version() -> void:
	var screen: TitleScreen = await _open_title()
	check_eq(screen.get_node("%StartButton").disabled, false, "開始遊戲應可按")
	check_eq(screen.get_node("%LoadButton").disabled, true, "讀檔應停用")
	var version: String = ProjectSettings.get_setting("application/config/version")
	check(screen.get_node("%VersionLabel").text.contains(version), "應顯示版本")
	check_eq(screen.get_node("%VersionLabel").text, BuildInfo.read().title(), "與建置資訊相同")
	check(not screen.get_node("%VersionLabel").text.contains("P1.3E"), "沒有過期的階段")
	await _close_title()


func test_start_shows_in_development_and_back_closes_it() -> void:
	var screen: TitleScreen = await _open_title()
	_press(screen, "StartButton")
	check(screen.get_node("%NoticePanel").is_visible_in_tree(), "應開啟提示")
	check_eq(screen.get_node("%NoticeTitle").text, "開發中", "提示標題")
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not screen.modal.is_open(), "返回鍵應先關閉面板")
	check(screen.get_node("%StartButton").has_focus(), "焦點應回到開始遊戲")
	await _close_title()


func test_focus_stays_inside_open_panel() -> void:
	var screen: TitleScreen = await _open_title()
	_press(screen, "SettingsButton")
	screen.get_node("%QuitButton").grab_focus()
	check(not screen.get_node("%QuitButton").has_focus(), "面板開啟時不應聚焦後方按鈕")
	await _close_title()


func test_large_text_is_applied_and_saved() -> void:
	var screen: TitleScreen = await _open_title()
	_press(screen, "SettingsButton")
	check(screen.get_node("%SettingsPanel").is_visible_in_tree(), "應開啟設定")
	_press(screen, "LargeTextButton")
	check(tree.root.content_scale_factor > 1.0, "應放大介面")
	var saved: SettingsStore = SettingsStore.new(SETTINGS_PATH)
	saved.load_settings()
	check_eq(saved.large_text, true, "設定應寫入檔案")
	_press(screen, "SettingsCloseButton")
	check(not screen.modal.is_open(), "關閉鍵應關閉面板")
	await _close_title()


## 涵蓋 16:9、20:9，以及兩者在大字模式下的等效畫布。
func test_controls_fit_supported_screens() -> void:
	for height: int in [720, 626]:
		for ratio: float in [16.0 / 9.0, 20.0 / 9.0]:
			var size: Vector2i = Vector2i(roundi(height * ratio), height)
			var screen: TitleScreen = await _open_title(size)
			_check_buttons_fit(screen, size)
			var version: Control = screen.get_node("%VersionLabel")
			check(Rect2(Vector2.ZERO, size).encloses(version.get_global_rect()) and not version.get_global_rect().intersects((screen.get_node("SafeArea/Rows/TopRow/Brand/TitleLabel") as Control).get_global_rect()), "%s：版本看得完整，不蓋住標題" % size)
			_press(screen, "SettingsButton")
			await tree.process_frame
			_check_buttons_fit(screen, size)
			await _close_title()


func _check_buttons_fit(screen: TitleScreen, size: Vector2i) -> void:
	var bounds: Rect2 = Rect2(Vector2.ZERO, size)
	for node: Node in screen.find_children("*", "Button"):
		var button: Button = node
		if not button.is_visible_in_tree():
			continue
		check(bounds.encloses(button.get_global_rect()), "%s 超出 %s" % [button.name, size])
		check(button.size.y >= MIN_TOUCH_HEIGHT, "%s 觸控高度不足" % button.name)
