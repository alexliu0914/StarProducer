extends SceneTree
## 以指定的步驟操作展示原型並存成圖片。只供 demo_acceptance.py 使用，不會放進展示專案。需要顯示環境。
## 參數：步驟檔（JSON）與輸出目錄。每個步驟先呼叫 calls 列出的操作，再等一個影格畫完後截圖。

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string(arguments[0]))
	var demo: Control = (load("res://demo.tscn") as PackedScene).instantiate()
	root.add_child(demo)
	# 時間由步驟控制，結果才能重現。
	demo.set_process(false)
	await process_frame
	await process_frame
	for step: Dictionary in steps:
		for call: Array in step["calls"]:
			demo.callv(call[0], call.slice(1))
		if step.get("skip", false):
			continue
		await RenderingServer.frame_post_draw
		var picture: Image = root.get_texture().get_image()
		if step.has("crop"):
			var area: Array = step["crop"]
			picture = picture.get_region(Rect2i(area[0], area[1], area[2], area[3]))
		picture.save_png(arguments[1].path_join(step["name"] + ".png"))
	print("完成 %d 個步驟" % steps.size())
	demo.free()
	quit(0)
