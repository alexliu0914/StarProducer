extends SceneTree
## 反覆切換展示原型並記錄記憶體。只供 demo_memory.py 使用，不會放進展示專案。需要顯示環境。
## 參數：輸出檔與輪數。每一輪走過四位、三種構圖、全部背景、兩種表情、並排與隱藏介面，每一步都實際畫出來。

var _demo: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	_demo = (load("res://demo.tscn") as PackedScene).instantiate()
	root.add_child(_demo)
	await _draw(5)
	# 每一筆直接寫進檔案。留在記憶體的話，量到的會是這個腳本自己的紀錄。
	var file: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
	file.store_line(_sample("開始，沒有背景"))
	for index: int in _demo._backgrounds.size():
		_demo.choose_background(index)
		await _draw(2)
		if not _demo._backgrounds[index].has("colour"):
			file.store_line(_sample("載入 " + _demo._backgrounds[index]["label"]))
	for round_index: int in int(arguments[1]):
		await _one_round()
		file.store_line(_sample("第 %d 輪" % (round_index + 1)))
	file.close()
	print("完成")
	_demo.free()
	quit(0)


func _one_round() -> void:
	for person: int in _demo.people.size():
		_demo.choose_person(person)
		for framing: int in 3:
			_demo.choose_framing(framing)
			for background: int in _demo._backgrounds.size():
				_demo.choose_background(background)
				await _draw(1)
				_demo.switch_expression()
				await _draw(1)
		_demo.set_compare(true)
		await _draw(1)
		_demo.set_compare(false)
		_demo.show_interface(false)
		await _draw(1)
		_demo.show_interface(true)
	# 自動交替走同一條路，這裡確認它也不會累積。
	_demo.set_automatic(true)
	for step: int in 20:
		_demo.advance(1.0)
		await _draw(1)
	_demo.set_automatic(false)


func _draw(frames: int) -> void:
	for index: int in frames:
		await RenderingServer.frame_post_draw


func _sample(label: String) -> String:
	# /proc/self/statm 的第二欄是常駐記憶體的頁數，每頁 4 KiB。
	var process: FileAccess = FileAccess.open("/proc/self/statm", FileAccess.READ)
	return JSON.stringify({
		"label": label,
		"texture": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"video": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"static": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"textures": _demo._textures.size(),
		"resident": process.get_line().split(" ")[1].to_int() * 4096,
	})
