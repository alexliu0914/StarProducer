extends SceneTree
## 逐格量測每次換頁的貼圖記憶體峰值與影格時間，並反覆執行以確認沒有累積。
## 需要顯示環境。以軟體繪圖執行，只供前後比較，不代表手機。
## 用法：godot --resolution 1600x720 --script res://tools/measure_transitions.gd -- [--off] [--rounds=N]

var _label: String = ""
var _peaks: Dictionary[String, float] = {}
var _after: Dictionary[String, float] = {}
var _longest: Dictionary[String, float] = {}
var _last_usec: int = 0


func _initialize() -> void:
	_measure.call_deferred()


func _texture_mb() -> float:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0


func _sample() -> void:
	var now: int = Time.get_ticks_usec()
	if _label:
		_peaks[_label] = maxf(_peaks.get(_label, 0.0), _texture_mb())
		_longest[_label] = maxf(_longest.get(_label, 0.0), (now - _last_usec) / 1000.0)
	_last_usec = now


func _measure() -> void:
	var rounds: int = 3
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rounds="):
			rounds = int(argument.trim_prefix("--rounds="))
	var walk: Walkthrough = Walkthrough.new()
	walk.pace = 0.75
	root.add_child(walk)
	walk.start(not "--off" in OS.get_cmdline_user_args())
	process_frame.connect(_sample)
	# 新舊圖片同時存在的瞬間最高，因此新畫面載入圖片後就取樣，不只在每格開始時。
	walk.shell.get_node("%ScreenHost").child_entered_tree.connect(func(screen: Node) -> void: screen.ready.connect(_sample, CONNECT_ONE_SHOT))
	walk.stepped.connect(func(label: String) -> void:
		if _label:
			_after[_label] = _texture_mb()
		_label = label)
	await walk.run()
	var totals: Array[String] = []
	for round: int in rounds:
		totals.append("|%d|%.1f|%.1f|%d|%d|" % [round + 1, _texture_mb(), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), get_processed_tweens().size()])
		await walk.loop()
	print("|步驟|貼圖峰值 MB|結束後 MB|最長一格毫秒|\n|---|---|---|---|")
	for label: String in _peaks:
		print("|%s|%.1f|%.1f|%.0f|" % [label, _peaks[label], _after.get(label, _texture_mb()), _longest[label]])
	print("\n|回到工作室|貼圖 MB|靜態記憶體 MB|節點|動畫|\n|---|---|---|---|---|\n%s" % "\n".join(totals))
	print("\n整段峰值 %.1f MB" % _peaks.values().max())
	walk.finish()
	quit(0)
