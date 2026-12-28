extends SceneTree
## 反覆開啟全部畫面，量測貼圖記憶體與快取是否成長。需要顯示環境。桌面軟體繪圖的數值供比較，不代表手機。
## 用法：godot --script res://tools/art/measure_memory.gd -- [輪數] [輸出 json]


func _initialize() -> void:
	_measure.call_deferred()


func _measure() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var rounds: int = int(arguments[0]) if arguments else 3
	var gallery: ScreenGallery = ScreenGallery.create(root)
	var images: PackedStringArray = _art_files()
	# 換場結束後，舊畫面最多再保留幾個影格。
	RenderingServer.render_loop_enabled = false
	var passes: Array[Dictionary] = []
	var screens: Dictionary = {}
	for round_index: int in rounds:
		var peak: int = 0
		var most: PackedStringArray = []
		for screen_name: String in ScreenGallery.NAMES:
			gallery.show(screen_name)
			for frame: int in 4:
				await process_frame
			RenderingServer.force_sync()
			var used: int = _texture_memory()
			var held: PackedStringArray = _held(images)
			screens[screen_name] = {"texture_bytes": used, "art": held}
			peak = maxi(peak, used)
			if held.size() > most.size():
				most = held
		passes.append({"peak_texture_bytes": peak, "end_texture_bytes": _texture_memory(), "most_art_held": most,
			"static_bytes": OS.get_static_memory_usage(), "resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))})
		print("第 %d 輪 貼圖最高 %.1f MiB，結束 %.1f MiB，靜態記憶體 %.1f MiB，資源 %d 個，同時持有美術最多 %d 張" % [round_index + 1, peak / 1048576.0,
			passes[-1]["end_texture_bytes"] / 1048576.0, passes[-1]["static_bytes"] / 1048576.0, passes[-1]["resources"], most.size()])
	var transition: Dictionary = await _measure_transition(gallery, images)
	print("換場途中 貼圖最高 %.1f MiB，同時持有美術 %d 張" % [transition["peak_texture_bytes"] / 1048576.0, transition["most_art_held"].size()])
	if arguments.size() > 1:
		FileAccess.open(arguments[1], FileAccess.WRITE).store_string(JSON.stringify({"rounds": passes, "screens": screens, "transition": transition}, " ", true))
	gallery.close()
	await process_frame
	quit(0)


## 上面的輪次關閉了轉場。實際遊戲交叉淡化時新舊畫面並存，因此逐格量測圖片最多的一條路線：新人筆記到人物資料。
func _measure_transition(gallery: ScreenGallery, images: PackedStringArray) -> Dictionary:
	gallery.show("08f-candidates-ready")
	for frame: int in 4:
		await process_frame
	RenderingServer.render_loop_enabled = true
	gallery.shell.context.motion.instant = false
	gallery.shell.open(Routes.PROFILE, {"artist": "mu"})
	var peak: int = 0
	var most: PackedStringArray = []
	while gallery.shell.transition.is_blocking() or gallery.shell._changing:
		await process_frame
		peak = maxi(peak, _texture_memory())
		var held: PackedStringArray = _held(images)
		if held.size() > most.size():
			most = held
	gallery.shell.context.motion.instant = true
	return {"peak_texture_bytes": peak, "most_art_held": most}


func _held(images: PackedStringArray) -> PackedStringArray:
	var held: PackedStringArray = []
	for path: String in images:
		if ResourceLoader.has_cached(path):
			held.append(path.trim_prefix("res://assets/art/"))
	return held


func _texture_memory() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)


func _art_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for asset: ArtAsset in ArtLibrary.new().assets.values():
		if asset.category != "icon" and ResourceLoader.exists(asset.file):
			files.append(asset.file)
	return files
