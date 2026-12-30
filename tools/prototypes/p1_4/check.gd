extends LayoutCase
## 以正式畫面的版面規則檢查原型：觸控大小、超出安全區、重疊、截斷與臉部遮擋。

var found: PackedStringArray:
	get:
		return failures


func review(id: String, screen: GameScreen) -> void:
	_where = id
	var insets: Vector4 = SafeFrame.simulated_insets
	var bounds: Rect2 = Rect2(insets.x, insets.y, screen.size.x - insets.x - insets.z, screen.size.y - insets.y - insets.w).grow(TOLERANCE)
	var buttons: Array[Control] = []
	var labels: Array[Control] = []
	_collect(screen, buttons, labels)
	for button: Control in buttons:
		var rect: Rect2 = button.get_global_rect()
		check(bounds.encloses(rect), "%s：按鈕 %s 超出安全區 %s" % [id, button.name, rect])
		check(rect.size.x >= UiTokens.TOUCH and rect.size.y >= UiTokens.TOUCH, "%s：按鈕 %s 太小 %s" % [id, button.name, rect.size])
	for label: Control in labels:
		check(bounds.encloses(label.get_global_rect()), "%s：文字「%s」超出安全區 %s" % [id, (label as Label).text, label.get_global_rect()])
		_check_text(label)
	_check_overlaps(buttons, buttons)
	_check_overlaps(buttons, labels)
	_check_overlaps(labels, labels)
	_check_faces(screen, (buttons + labels).filter(func(control: Control) -> bool: return screen.character.visible))
