extends BaselineCase
## 每個畫面的文字、按鈕狀態與顯示的內容，以及開啟畫面之後的主亂數，都必須與重構前相同。

const SCREENS: int = 106


func test_every_screen_shows_the_same_content() -> void:
	var screens: GoldenScreens = GoldenScreens.new(tree)
	var actual: Dictionary = {}
	for name: String in GoldenScreens.names():
		actual[name] = await screens.capture(name)
	compare("screens", actual, SCREENS)
	for name: String in actual:
		check(actual[name]["lines"].size() > 12, "%s 有內容" % name)
		var random: Variant = actual[name]["random"]
		if random:
			var seed_value: int = (random["seed"] as String).to_int()
			check_eq(random, GoldenCapture.random(SeededRng.new(seed_value)), "%s 沒有動用主亂數" % name)
	# 換一個順序再開幾個會寫入存檔與已讀紀錄的畫面，內容仍然相同，因此與之前開過什麼無關。
	for name: String in ["14b-load-problems", "x-saves-signed-yuan", "09-audition-mu", "14-saves", "07b-dialogue-yuan", "x-office-finished"]:
		same(Golden.normalized(actual[name]), await screens.capture(name), "再次開啟 %s" % name)
	_check_the_comparison_notices(screens, actual["x-office-finished"]["lines"])
	screens.close()


## 直接改動真正的畫面，確認擷取的內容會跟著改變。
func _check_the_comparison_notices(screens: GoldenScreens, before: Array) -> void:
	var screen: GameScreen = screens.gallery.shell.screen
	check_eq(Golden.differences(before, screens.lines_of(screens.gallery.shell)).size(), 0, "沒有改動時相同")
	var label: Label = screen.get_node("%HeadlineLabel")
	var button: Button = screen.get_node("%SaveButton")
	var hint: Label = screen.get_node("%HintLabel")
	for change: Array in [
		["文字", func() -> void: label.text += "。", func() -> void: label.text = label.text.trim_suffix("。")],
		["不可按", func() -> void: button.disabled = true, func() -> void: button.disabled = false],
		["按鈕文字", func() -> void: button.text = "存", func() -> void: button.text = "存檔"],
		["隱藏", func() -> void: hint.hide(), func() -> void: hint.show()],
		["透明", func() -> void: hint.modulate.a = 0.0, func() -> void: hint.modulate.a = 1.0],
		["隱藏整塊", func() -> void: (button.get_parent() as Control).hide(), func() -> void: (button.get_parent() as Control).show()],
	]:
		change[1].call()
		check(not Golden.differences(before, screens.lines_of(screens.gallery.shell)).is_empty(), "發現%s" % change[0])
		change[2].call()
	check_eq(Golden.differences(before, screens.lines_of(screens.gallery.shell)).size(), 0, "還原後相同")
	# 移動節點的先後不影響固定名稱的內容。
	var parent: Node = button.get_parent()
	parent.move_child(button, 0)
	check_eq(Golden.differences(before, screens.lines_of(screens.gallery.shell)).size(), 0, "不受節點順序影響")
