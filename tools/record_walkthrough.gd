extends SceneTree
## 錄下以真實點擊走過主要畫面的過程，供檢查轉場。需要顯示環境，以固定影格輸出，不代表手機的流暢度。
## 用法：godot --resolution 1280x720 --write-movie 輸出.avi --fixed-fps 60 --script res://tools/record_walkthrough.gd -- [--off] [--talks=mu] [--concede] [--profile=mu] [--traits=mu] [--month=mu] [--pace=0.8]


func _initialize() -> void:
	_record.call_deferred()


func _record() -> void:
	var walk: Walkthrough = Walkthrough.new()
	walk.show_taps = true
	root.add_child(walk)
	walk.start(not "--off" in OS.get_cmdline_user_args())
	walk.stepped.connect(func(label: String) -> void: print("%.2f %s" % [Engine.get_process_frames() / 60.0, label]))
	var talks: PackedStringArray = Array(OS.get_cmdline_user_args()).filter(func(option: String) -> bool: return option.begins_with("--talks="))
	var profile: PackedStringArray = Array(OS.get_cmdline_user_args()).filter(func(option: String) -> bool: return option.begins_with("--profile="))
	var traits: PackedStringArray = Array(OS.get_cmdline_user_args()).filter(func(option: String) -> bool: return option.begins_with("--traits="))
	var month: PackedStringArray = Array(OS.get_cmdline_user_args()).filter(func(option: String) -> bool: return option.begins_with("--month="))
	for option: String in OS.get_cmdline_user_args():
		if option.begins_with("--pace="):
			walk.pace = option.trim_prefix("--pace=").to_float()
	if not month.is_empty():
		await walk.play_month(month[0].trim_prefix("--month="))
	elif not traits.is_empty():
		await walk.inspect_traits(traits[0].trim_prefix("--traits="))
	elif not profile.is_empty():
		await walk.inspect_profile(profile[0].trim_prefix("--profile="))
	elif talks.is_empty():
		await walk.run()
	else:
		await walk.negotiate(talks[0].trim_prefix("--talks="), "--concede" in OS.get_cmdline_user_args())
	walk.finish()
	quit(0)
