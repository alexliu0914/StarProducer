extends "base.gd"
## 方案 C 的行程預覽：一張這週的通告單。先看錢與能力，再看有沒有上不成的課。


func _setup() -> void:
	stage(0.5, Vector2(0.115, 0.335), 0.185, 0.2)
	var person: BoxContainer = box(false, 2, [space(false), text(catalog.artists[Demo.ARTIST].name, "HeadingLabel"), text("疲勞 %d → %d" % [fatigue_now(), week.entries[-2].fatigue_after], "EmphasisLabel", accent)])
	person.custom_minimum_size.x = 170 if is_tight() else 230
	var money: BoxContainer = box(true, 8)
	for entry: Array in [["現在", week.cash_start, false], ["打工收入", week.income, true], ["課程費用", -week.action_cost, true], ["租金", -week.rent, true], ["結算後資金", week.cash_end, false]]:
		money.add_child(fill(box(false, 0, [text(entry[0], "PanelCaption", Color(UiTokens.INK, 0.72)), text(signed(entry[1]) if entry[2] else UiTokens.money(entry[1]), "PanelEmphasis", UiTokens.INK)])))
	var growth: BoxContainer = box(true, 8)
	for ability: String in Abilities.IDS:
		var gain: int = week.ability_gains.get(ability, 0)
		if gain > 0:
			var before: int = session.known_ability(Demo.ARTIST, ability)
			growth.add_child(fill(box(false, 0, [text(Abilities.NAMES[ability], "PanelCaption", Color(UiTokens.INK, 0.72)), text("%d → %d" % [before, before + gain], "PanelEmphasis", UiTokens.INK)])))
	growth.add_child(fill(box(false, 0, [text("疲勞最高", "PanelCaption", Color(UiTokens.INK, 0.72)), text(str(fatigue_peak()), "PanelEmphasis", UiTokens.INK)])))
	var lines: BoxContainer = box(false, 4 if is_tight() else 12, [text("第 %d 週通告" % week.week, "PanelTitle", UiTokens.INK), money, HSeparator.new(), growth, HSeparator.new()])
	for entry: LedgerEntry in week.interrupted:
		lines.add_child(text("%s的%s會改成休息，不收費。" % [Demo.slot_name(entry.slot), Demo.action_name(catalog, entry.planned_id)], "PanelEmphasis", UiTokens.DANGER))
		lines.add_child(text(problem_text(entry.slot) + "，下週可以繼續。", "PanelLabel", UiTokens.INK))
	var paper: PanelContainer = PanelContainer.new()
	paper.add_child(lines)
	rows.add_child(fill(box(true, 20, [person, fill(paper, true, true)]), true, true))
	rows.add_child(box(true, 12, [space(), button("回去修改", "Button", 230), button("開始這一週", "PrimaryButton", 290)]))
