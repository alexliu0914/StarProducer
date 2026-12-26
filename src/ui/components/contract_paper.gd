class_name ContractPaper
extends MarginContainer
## 合約紙張，外形與存檔票根相同。

const TEAR: float = 40.0


func _init() -> void:
	for side: String in ["left", "top", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, {"left": 68, "right": 28}.get(side, 18))
	resized.connect(queue_redraw)


func _draw() -> void:
	Ticket.draw_on(self, Rect2(Vector2.ZERO, size), TEAR, UiTokens.PAPER, Color(UiTokens.INK, 0.35))
