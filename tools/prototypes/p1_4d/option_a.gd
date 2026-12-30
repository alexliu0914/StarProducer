extends "base.gd"
## 方案 A 一頁摘要：雷達圖在正中央，人物在左，成長、錢、疲勞與停課在右。不必點開就看得到全部重點。


func _setup() -> void:
	begin(0.5, Vector2(0.115, 0.335), 0.185, 0.22)
	var small: String = "CaptionLabel"
	var result: BoxContainer = box(false, 6, [text(headline(), "HeadingLabel"), growth_rows("Label" if is_tight() else "EmphasisLabel")])
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	add_present(result, [
		text(found_line(), small, UiTokens.AMBER_LIGHT) if found else null,
		text(money_line(), "EmphasisLabel"),
		text(money_detail("・" if is_tight() else "　"), small, UiTokens.PAPER) if not is_tight() else null,
		text(fatigue_line(), small, UiTokens.PAPER),
		text("改成休息：%s" % stops_line(), small, UiTokens.CORAL) if summary.stops else null,
	])
	rows.add_child(fill(box(true, 12, [person(170 if is_tight() else 240), fill(radar(300 if is_tight() else 400), true, true), fill(result, true, true)]), true, true))
	var foot: BoxContainer = box(true, 12)
	var alert: Control = warning()
	if alert and not is_tight():
		rows.add_child(alert)
	add_present(foot, [alert if alert and is_tight() else null, space(), button("明細" if is_tight() else "看每天做了什麼", "Button", 120 if is_tight() else 260), next_button()])
	if alert and is_tight():
		(alert.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(alert.get_child(1) as Label).theme_type_variation = "Label"
		fill(alert.get_child(1))
		fill(alert, true, false, 100)
	rows.add_child(foot)
