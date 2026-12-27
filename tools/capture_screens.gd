extends SceneTree
## 實際渲染每個主要畫面並存成圖片。需要顯示環境，不能搭配 --headless。
## 用法：godot --resolution 1600x720 --script res://tools/capture_screens.gd -- 輸出目錄 [畫面名稱片段，以逗號分隔] [選項]
## 選項：--large 大字模式，--notch 模擬兩側瀏海，--main 只拍主要畫面，--jpg 存成 JPEG，
## --radar 只拍雷達圖的元件測試畫面，--traits 只拍全部天賦的圖示。

const MAIN: Array[String] = [
	"03-office", "05-riverside", "05c-riverside-ready", "06b-theatre-talked", "07c-dialogue-choices", "08c-profile-mu-auditioned",
	"08f-candidates-ready", "09b-audition-mu-reveal", "09c-audition-yuan-reveal", "11-contract-mu", "12-signed-mu", "13-office-mu",
	"13b-office-yuan", "13f-rival-dialogue",
]


func _initialize() -> void:
	_capture_all.call_deferred()


func _capture_all() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var directory: String = arguments[0]
	var wanted: String = arguments[1] if arguments.size() > 1 and not arguments[1].begins_with("--") else ""
	if "--notch" in arguments:
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)
	DirAccess.make_dir_recursive_absolute(directory)
	var text_scale: float = UiTokens.LARGE_TEXT_SCALE if "--large" in arguments else 1.0
	if "--radar" in arguments or "--traits" in arguments:
		root.add_child(RadarDemo.new() if "--radar" in arguments else TraitDemo.new())
		root.content_scale_factor = text_scale
		await _save(directory.path_join("radar-demo" if "--radar" in arguments else "trait-demo"), "--jpg" in arguments)
		quit(0)
		return
	var gallery: ScreenGallery = ScreenGallery.create(root)
	# 開啟遊戲時會套用設定裡的大小，因此在之後指定。
	root.content_scale_factor = text_scale
	for screen_name: String in ScreenGallery.NAMES:
		if (wanted and not Array(wanted.split(",")).any(func(part: String) -> bool: return screen_name.begins_with(part) or (part.length() > 3 and screen_name.contains(part)))) or ("--main" in arguments and not screen_name in MAIN):
			continue
		gallery.show(screen_name)
		await _save(directory.path_join(screen_name), "--jpg" in arguments)
	gallery.close()
	await process_frame
	quit(0)


func _save(path: String, is_jpeg: bool) -> void:
	for frame: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var file: String = path + (".jpg" if is_jpeg else ".png")
	print("%s %s" % [file, error_string(image.save_jpg(file, 0.9) if is_jpeg else image.save_png(file))])
