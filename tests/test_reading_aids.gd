extends TestCase
## 已讀紀錄與對話回顧。兩者都不屬於遊戲存檔。

const PATH: String = "user://test_read_log.json"


func tear_down() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _step(id: String, text: String) -> Story.Step:
	var step: Story.Step = Story.Step.new()
	step.id = id
	step.text = text
	return step


func test_read_lines_are_remembered_across_launches() -> void:
	var log: ReadLog = ReadLog.new(PATH)
	check(not log.has(_step("a", "你好")), "一開始都沒讀過")
	log.add(_step("a", "你好"))
	log.save()
	var reopened: ReadLog = ReadLog.new(PATH)
	check(reopened.has(_step("a", "你好")), "重新開啟後仍記得")
	check(not reopened.has(_step("a", "你好嗎")), "改寫後視為沒讀過")
	check(not reopened.has(_step("b", "你好")), "以節點區分")


func test_a_damaged_log_is_treated_as_empty() -> void:
	for content: String in ["", "damaged", "{}", "[1, null]"]:
		var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(content)
		file.close()
		check(not ReadLog.new(PATH).has(_step("a", "你好")), "內容為「%s」" % content)


func test_history_keeps_only_the_latest_lines() -> void:
	var history: DialogueHistory = DialogueHistory.new()
	for index: int in DialogueHistory.LIMIT + 5:
		history.add("江沐禾", str(index))
	check_eq(history.lines.size(), DialogueHistory.LIMIT, "數量上限")
	check_eq([history.lines[0].text, history.lines[-1].text], ["5", str(DialogueHistory.LIMIT + 4)], "保留最新的")
