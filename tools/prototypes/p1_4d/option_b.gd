extends "base.gd"
## 方案 B 亮點優先：人物最大，先只說這週最值得記住的一件事。雷達圖與其他資訊在點開之後的第二層。


func _setup() -> void:
	begin(0.35, Vector2(0.2, 0.36), 0.3, 0.32)
	var tight: bool = is_tight()
	var lead: AbilityGrowth = summary.highlights[0] if summary.highlights else null
	var hero: BoxContainer = box(false, 6, [text("第 %d 週　%s" % [outlook.report.week, catalog.artists[Demo.ARTIST].name], "EmphasisLabel"), text(headline(), "HeadingLabel" if tight else "DisplayLabel")])
	if lead:
		hero.add_child(box(true, 18, [text("%d → %d" % [lead.before, lead.after], "HeadingLabel"), text("+%d" % lead.gain(), "HeadingLabel", UiTokens.SUCCESS)]))
	var others: Array = growth.filter(func(each: AbilityGrowth) -> bool: return each != lead and (lead == null or each.ability != lead.ability) and each.gain() > 0).map(func(each: AbilityGrowth) -> String: return "%s +%d" % [Abilities.NAMES[each.ability], each.gain()])
	add_present(hero, [
		text("　".join(others), "EmphasisLabel", UiTokens.SUCCESS) if others else null,
		text(found_line(), "CaptionLabel", UiTokens.AMBER_LIGHT) if found else null,
	])
	hero.alignment = BoxContainer.ALIGNMENT_CENTER
	var facts: BoxContainer = box(true, 12, [
		_fact("能力", "雷達圖"),
		_fact("資金", UiTokens.money(outlook.report.cash_end)),
		_fact("疲勞", "%d → %d" % [outlook.report.fatigue_start, outlook.report.fatigue_end]),
		_fact("改成休息", "%d 格" % outlook.report.interrupted.size()),
	])
	var right: BoxContainer = box(false, 14, [fill(hero, true, true)])
	add_present(right, [warning(), facts])
	if warning() and tight:
		(right.find_child("Standing", true, false) as Label).theme_type_variation = "CaptionLabel"
	var left: Control = space()
	rows.add_child(fill(box(true, 12, [fill(left, true, true, 0.62), fill(right, true, true, 1.0)]), true, true))
	rows.add_child(box(true, 12, [space(), next_button()]))


## 點開看明細的一格。
func _fact(title: String, value: String) -> Button:
	var result: Button = button("%s\n%s" % [title, value], "Button", 120, "", 92)
	return fill(result)
