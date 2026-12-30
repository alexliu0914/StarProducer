extends SceneTree
## 產生週報版面原型的圖片，並以正式的版面規則檢查。用法見同目錄的 capture.sh。
## 參數：輸出目錄 [畫面名稱，以逗號分隔] [--large] [--notch]

const Weeks = preload("weeks.gd")
const Check = preload("res://tools/prototypes/p1_4/check.gd")
const SCREENS: Dictionary[String, Array] = {
	"a-good": ["option_a.gd", "good", ""],
	"a-hard": ["option_a.gd", "hard", ""],
	"b-good": ["option_b.gd", "good", ""],
	"b-hard": ["option_b.gd", "hard", ""],
	"b2-detail": ["option_b_detail.gd", "good", ""],
	"c-good": ["option_c.gd", "good", "成長"],
	"c-hard": ["option_c.gd", "hard", "收支"],
	"c2-days": ["option_c.gd", "hard", "每天"],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var directory: String = arguments[0]
	var wanted: PackedStringArray = arguments[1].split(",") if arguments.size() > 1 and not arguments[1].begins_with("--") else PackedStringArray(SCREENS.keys())
	if "--notch" in arguments:
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)
	DirAccess.make_dir_recursive_absolute(directory)
	var problems: int = 0
	for id: String in wanted:
		var context: UiContext = UiContext.new()
		Weeks.begin(context, SCREENS[id][1])
		var screen: GameScreen = (load("res://tools/prototypes/p1_4d/" + SCREENS[id][0]) as GDScript).new()
		screen.context = context
		screen.params = {"title": "本週週報", "page": SCREENS[id][2]}
		# 建立服務時會套用設定裡的大小，因此在之後、加入畫面之前指定。
		root.content_scale_factor = UiTokens.LARGE_TEXT_SCALE if "--large" in arguments else 1.0
		root.add_child(screen)
		for frame: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(directory.path_join(id + ".png"))
		var check: Check = Check.new()
		check.review(id, screen)
		for line: String in check.found:
			print("版面 ", line)
		problems += check.found.size()
		screen.free()
	print("完成 %d 張，版面問題 %d 項" % [wanted.size(), problems])
	quit(1 if problems else 0)
