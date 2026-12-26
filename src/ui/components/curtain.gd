class_name Curtain
extends Control
## 換場效果。斜切的幕由左掃入、再往右離開，蓋住時才更換畫面。

const DURATION: float = 0.26

## 0 為完全打開，1 為完全蓋住，2 為向右離開。
var progress: float = 0.0:
	set(value):
		progress = value
		queue_redraw()
## 測試與截圖時直接完成。
var instant: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## swap 在畫面完全被蓋住時執行。
func play(swap: Callable) -> void:
	if instant:
		swap.call()
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	var cover: Tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cover.tween_property(self, "progress", 1.0, DURATION).from(0.0)
	await cover.finished
	swap.call()
	await get_tree().process_frame
	var reveal: Tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	reveal.tween_property(self, "progress", 2.0, DURATION)
	await reveal.finished
	progress = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if progress <= 0.0 or progress >= 2.0:
		return
	var lean: float = size.y * 0.35
	var span: float = size.x + lean + 40.0
	var right: float = minf(progress, 1.0) * span
	var left: float = maxf(progress - 1.0, 0.0) * span - lean - 40.0
	_band(left, right, lean, UiTokens.INK)
	_band(right - 22.0, right, lean, UiTokens.AMBER)
	if progress > 1.0:
		_band(left, left + 22.0, lean, UiTokens.AMBER)


func _band(left: float, right: float, lean: float, color: Color) -> void:
	draw_colored_polygon([
		Vector2(left + lean, 0), Vector2(right, 0), Vector2(right - lean, size.y), Vector2(left, size.y),
	], color)
