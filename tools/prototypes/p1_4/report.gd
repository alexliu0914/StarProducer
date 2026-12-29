extends "base.gd"
## 方案 C 的週報：先看人與成長，再看錢，最後是沒有做到的事與下一步。


func _setup() -> void:
	params["can_go_back"] = false
	stage(0.5, Vector2(0.115, 0.335), 0.185, 0.22)
	var now: Dictionary[String, int] = session.known_abilities(Demo.ARTIST)
	var gains: Dictionary[String, int] = session.latest_gains(Demo.ARTIST)
	var before: Dictionary[String, int] = now.duplicate()
	var best: String = ""
	for ability: String in gains:
		before[ability] -= gains[ability]
		if best.is_empty() or gains[ability] > gains[best]:
			best = ability
	var radar: RadarChart = RadarChart.new()
	radar.setup(catalog.abilities, [RadarChart.Series.create("現在", now, accent), RadarChart.Series.create("上週", before, UiTokens.PAPER, true)])
	radar.custom_minimum_size.x = 330 if is_tight() else 400
	var person: BoxContainer = box(false, 2, [space(false), text(catalog.artists[Demo.ARTIST].name, "HeadingLabel"), text("疲勞 %d" % fatigue_now(), "EmphasisLabel", accent), wrapped(context.content.story.impression_of(session, Demo.ARTIST), "CaptionLabel", UiTokens.PAPER)])
	person.custom_minimum_size.x = 180 if is_tight() else 250
	var result: BoxContainer = box(false, 4, [text("%s進步最多" % Abilities.NAMES[best], "HeadingLabel")])
	for ability: String in gains:
		result.add_child(box(true, 14, [text("%s %d → %d" % [Abilities.NAMES[ability], before[ability], now[ability]], "EmphasisLabel"), text("+%d" % gains[ability], "EmphasisLabel", UiTokens.SUCCESS)]))
	result.add_child(text("資金 %s → %s" % [UiTokens.money(week.cash_start), UiTokens.money(week.cash_end)], "EmphasisLabel"))
	result.add_child(text(("打工 %s　課程 %s\n租金 %s" if is_tight() else "打工 %s　課程 %s　租金 %s") % [signed(week.income), signed(-week.action_cost), signed(-week.rent)], "CaptionLabel", UiTokens.PAPER))
	for entry: LedgerEntry in week.interrupted:
		result.add_child(wrapped("%s沒上%s，那一格改成了休息。這項能力一週最多 %d 堂。" % [Demo.slot_name(entry.slot), Demo.action_name(catalog, entry.planned_id), catalog.courses.weekly_limit], "CaptionLabel", UiTokens.CORAL))
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(fill(box(true, 12, [person, fill(radar, true, true), fill(result, true, true)]), true, true))
	rows.add_child(box(true, 12, [space(), button("看每天做了什麼", "Button", 300), button("安排第 %d 週" % (week.week + 1), "PrimaryButton", 290)]))
