extends "base.gd"
## 方案 B 的第二層：點「能力」之後。人物不動，右側換成雷達圖與逐項數字。


func _setup() -> void:
	begin(0.5, Vector2(0.115, 0.335), 0.185, 0.22)
	var side: BoxContainer = box(false, 6, [text("能力變化", "HeadingLabel"), growth_rows("Label" if is_tight() else "EmphasisLabel")])
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(fill(box(true, 12, [person(170 if is_tight() else 240), fill(radar(320 if is_tight() else 440), true, true, 1.3), fill(side, true, true)]), true, true))
	rows.add_child(box(true, 12, [space(), button("回到重點", "Button", 220), next_button()]))
