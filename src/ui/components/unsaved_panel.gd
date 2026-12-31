class_name UnsavedPanel
extends VBoxContainer
## 還沒保存時的說明與做法：再存一次、存到其他欄位，或離開。只列出這個原因做得到的事。

signal retried
signal saving_elsewhere
signal leaving


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 12)


## screen 讓按鈕可以用 %名稱 取得。
func setup(screen: Control) -> void:
	for entry: Array in [["ProblemTitle", "HeadingLabel"], ["ProblemLabel", "Label"]]:
		var label: Label = Label.new()
		label.theme_type_variation = entry[1]
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_add(self, label, entry[0], screen)
	(get_child(0) as Label).text = "這一週的結果還沒保存"
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for entry: Array in [["RetryButton", "再存一次", "PrimaryButton", retried], ["ElsewhereButton", "存到其他欄位", "Button", saving_elsewhere], ["LeaveButton", "回到標題", "Button", leaving]]:
		var button: Button = Button.new()
		button.text = entry[1]
		button.theme_type_variation = entry[2]
		button.custom_minimum_size = Vector2(150, UiTokens.TOUCH)
		button.pressed.connect((entry[3] as Signal).emit)
		_add(row, button, entry[0], screen)


func _add(parent: Node, node: Control, node_name: String, screen: Control) -> void:
	node.name = node_name
	parent.add_child(node)
	node.owner = screen
	node.unique_name_in_owner = true


func show_problem(result: SaveResult) -> void:
	(find_child("ProblemLabel", true, false) as Label).text = SaveWords.problem(result)
	_button("RetryButton").visible = SaveWords.can_retry(result)
	_button("ElsewhereButton").visible = SaveWords.can_save_elsewhere(result)
	_button("ElsewhereButton").theme_type_variation = "Button" if SaveWords.can_retry(result) else "PrimaryButton"


## 現在最該做的事。
func main_button() -> Button:
	for button_name: String in ["RetryButton", "ElsewhereButton"]:
		if _button(button_name).visible:
			return _button(button_name)
	return _button("LeaveButton")


func _button(button_name: String) -> Button:
	return find_child(button_name, true, false)
