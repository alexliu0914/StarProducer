extends SceneTree
## 無畫面測試入口。任何失敗、沒有斷言或找不到測試都回傳非零。
## 可用 -- --suite-dir=res://路徑 指定其他測試目錄，--files=test_a,test_b 只執行部分檔案，
## --shard=1/6 只執行六組中的第一組。每個檔案一定屬於其中一組。

const DEFAULT_DIR: String = "res://tests"


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	var directory: String = DEFAULT_DIR
	var only: PackedStringArray = []
	var shard: int = 1
	var shards: int = 1
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--suite-dir="):
			directory = argument.trim_prefix("--suite-dir=")
		elif argument.begins_with("--files="):
			only = argument.trim_prefix("--files=").split(",")
		elif argument.begins_with("--shard="):
			var parts: PackedStringArray = argument.trim_prefix("--shard=").split("/")
			shard = int(parts[0])
			shards = int(parts[1])

	var total: int = 0
	var failed: int = 0
	var index: int = 0
	for file: String in DirAccess.get_files_at(directory):
		if not file.begins_with("test_") or not file.ends_with(".gd"):
			continue
		index += 1
		if (index - 1) % shards != shard - 1:
			continue
		if not only.is_empty() and not file.get_basename() in only:
			continue
		var script: GDScript = load(directory.path_join(file))
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			total += 1
			var case: TestCase = script.new()
			case.tree = self
			var started: int = Time.get_ticks_msec()
			await case.call(method_name)
			var seconds: float = (Time.get_ticks_msec() - started) / 1000.0
			case.tear_down()
			if case.checks == 0:
				case.failures.append("沒有執行任何斷言")
			if case.failures.is_empty():
				# 標出較慢的測試，總時間接近上限時才知道從哪裡縮短。
				print("PASS %s.%s%s" % [file.get_basename(), method_name, " %.1f 秒" % seconds if seconds > 2.0 else ""])
			else:
				failed += 1
				print("FAIL %s.%s" % [file.get_basename(), method_name])
				for failure: String in case.failures:
					print("     %s" % failure)

	# 讓排定的釋放完成，否則結束時會誤報資源外洩。
	await process_frame
	await process_frame
	print("測試 %d 項，失敗 %d 項" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)
