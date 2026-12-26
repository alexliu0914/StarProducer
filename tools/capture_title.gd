extends SceneTree
## 擷取標題畫面供人工檢查。需要顯示環境，不能搭配 --headless。
## 用法：godot --resolution 1280x720 --script res://tools/capture_title.gd -- 輸出目錄 檔名前綴

const SETTINGS_PATH: String = "user://capture_settings.json"


func _initialize() -> void:
	_capture_all.call_deferred()


func _capture_all() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 2:
		printerr("需要兩個參數：輸出目錄 檔名前綴")
		quit(2)
		return
	var prefix: String = arguments[0].path_join(arguments[1])
	var screen: TitleScreen = load("res://scenes/title.tscn").instantiate()
	screen.settings = SettingsStore.new(SETTINGS_PATH)
	root.add_child(screen)
	await _save(prefix + "-title.png")
	screen.get_node("%StartButton").pressed.emit()
	await _save(prefix + "-start.png")
	screen.get_node("%NoticeCloseButton").pressed.emit()
	screen.get_node("%SettingsButton").pressed.emit()
	await _save(prefix + "-settings.png")
	screen.get_node("%LargeTextButton").pressed.emit()
	await _save(prefix + "-settings-large.png")
	DirAccess.remove_absolute(SETTINGS_PATH)
	quit(0)


func _save(path: String) -> void:
	for frame: int in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var error: Error = root.get_texture().get_image().save_png(path)
	print("%s %s" % [path, error_string(error)])
