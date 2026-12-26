class_name ScrollText
extends ScrollContainer
## 可用觸控、滑鼠、方向鍵或手把捲動的文字區。捲到底之後，再按一次才把焦點交給下一個元件。

const STEP: int = 84


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	draw_focus_border = true
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _gui_input(event: InputEvent) -> void:
	for action: Array in [[&"ui_down", STEP], [&"ui_up", -STEP]]:
		if event.is_action_pressed(action[0], true):
			var before: int = scroll_vertical
			scroll_vertical += action[1]
			if scroll_vertical != before:
				accept_event()
