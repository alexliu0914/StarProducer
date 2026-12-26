extends SceneTree
## 資料驗證入口。用法：godot --headless --script res://tools/validate_data.gd -- [路徑]


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = ContentLoader.OPENING_PATH if arguments.is_empty() else arguments[0]
	# 沒有指定檔案時，連同劇情一起檢查。
	var result: ContentLoader = ContentLoader.load_all() if arguments.is_empty() else ContentLoader.load_catalog(path)
	for error: String in result.errors:
		print("資料錯誤 %s" % error)
	print("%s %s" % ["通過" if result.errors.is_empty() else "未通過", path + ("、" + ContentLoader.STORY_PATH if arguments.is_empty() else "")])
	quit(0 if result.errors.is_empty() else 1)
