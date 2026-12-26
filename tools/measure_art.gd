extends SceneTree
## 逐一開啟主要畫面，量測換頁時間與貼圖記憶體。需要顯示環境，數值供比較，不代表手機。
## 用法：godot --resolution 1600x720 --script res://tools/measure_art.gd


func _initialize() -> void:
	_measure.call_deferred()


func _measure() -> void:
	var gallery: ScreenGallery = ScreenGallery.create(root)
	print("|畫面|換頁毫秒|貼圖記憶體 MB|")
	for screen_name: String in ScreenGallery.NAMES.keys() + ["01-title"]:
		var started: int = Time.get_ticks_usec()
		gallery.show(screen_name)
		var elapsed: float = (Time.get_ticks_usec() - started) / 1000.0
		for frame: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		print("|%s|%.0f|%.1f|" % [screen_name, elapsed, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
	gallery.close()
	await process_frame
	quit(0)
