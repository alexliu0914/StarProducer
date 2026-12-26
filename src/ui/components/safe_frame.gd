class_name SafeFrame
extends MarginContainer
## 避開瀏海、圓角與手勢區的內容框。背景應放在這個框外面，才能延伸到螢幕邊緣。

## 測試與截圖用的模擬安全區，依序為左、上、右、下，單位為畫布。
static var simulated_insets: Vector4 = Vector4.ZERO


func _ready() -> void:
	get_viewport().size_changed.connect(refresh)
	refresh()


## 安全區以實體像素回報，需換算成畫布單位。
func refresh() -> void:
	var insets: Vector4 = simulated_insets
	if OS.has_feature("mobile"):
		var window_size: Vector2 = get_window().size
		var safe: Rect2 = DisplayServer.get_display_safe_area()
		var to_canvas: float = get_viewport_rect().size.x / window_size.x
		insets = Vector4(safe.position.x, safe.position.y, window_size.x - safe.end.x, window_size.y - safe.end.y) * to_canvas
	add_theme_constant_override("margin_left", UiTokens.EDGE_X + ceili(maxf(insets.x, 0.0)))
	add_theme_constant_override("margin_top", UiTokens.EDGE_Y + ceili(maxf(insets.y, 0.0)))
	add_theme_constant_override("margin_right", UiTokens.EDGE_X + ceili(maxf(insets.z, 0.0)))
	add_theme_constant_override("margin_bottom", UiTokens.EDGE_Y + ceili(maxf(insets.w, 0.0)))
