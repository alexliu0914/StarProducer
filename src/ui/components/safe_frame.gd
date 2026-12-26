class_name SafeFrame
extends MarginContainer
## 避開瀏海、圓角與手勢區的內容框。背景應放在這個框外面，才能延伸到螢幕邊緣。

## 測試與截圖用的模擬安全區，依序為左、上、右、下，單位為畫布。
static var simulated_insets: Vector4 = Vector4.ZERO

## 手機翻轉 180 度時，瀏海換到另一側但畫面尺寸不變，因此定時檢查。
const CHECK_SECONDS: float = 0.5

var _applied: Vector4 = Vector4.ZERO


func _ready() -> void:
	get_viewport().size_changed.connect(refresh)
	var timer: Timer = Timer.new()
	timer.wait_time = CHECK_SECONDS
	timer.autostart = true
	timer.timeout.connect(_check_rotation)
	add_child(timer, false, Node.INTERNAL_MODE_BACK)
	refresh()


func _check_rotation() -> void:
	if _insets() != _applied:
		refresh()


func refresh() -> void:
	_applied = _insets()
	add_theme_constant_override("margin_left", UiTokens.EDGE_X + ceili(maxf(_applied.x, 0.0)))
	add_theme_constant_override("margin_top", UiTokens.EDGE_Y + ceili(maxf(_applied.y, 0.0)))
	add_theme_constant_override("margin_right", UiTokens.EDGE_X + ceili(maxf(_applied.z, 0.0)))
	add_theme_constant_override("margin_bottom", UiTokens.EDGE_Y + ceili(maxf(_applied.w, 0.0)))


## 系統以實體像素回報安全區，需換算成畫布單位。
func _insets() -> Vector4:
	if not OS.has_feature("mobile"):
		return simulated_insets
	var window_size: Vector2 = get_window().size
	var safe: Rect2 = DisplayServer.get_display_safe_area()
	var to_canvas: float = get_viewport_rect().size.x / window_size.x
	return Vector4(safe.position.x, safe.position.y, window_size.x - safe.end.x, window_size.y - safe.end.y) * to_canvas
