class_name ReportWords
extends RefCounted
## 週報與結束提示的文字。情境與數字都由 GameSession 的查詢決定，這裡只對應成句子。


## 週報的標題。
static func headline(summary: WeekSummary) -> String:
	var names: Array = summary.highlights.map(func(growth: AbilityGrowth) -> String: return Abilities.NAMES[growth.ability])
	match summary.headline:
		WeekSummary.Headline.PROMOTED:
			if names.size() == 1:
				return "%s升上 %s 級" % [names[0], summary.highlights[0].grade_after]
			return "%s都升級了" % _together(names)
		WeekSummary.Headline.IMPROVED:
			if names.size() > 1:
				return "%s一起進步" % _together(names)
			# 只練一項時沒有比較的對象。
			return "%s進步%s" % [names[0], "最多" if summary.held_abilities > 1 else "了"]
		WeekSummary.Headline.ACCUMULATED:
			return "慢慢累積的一週"
		WeekSummary.Headline.ALL_STOPPED:
			return "這週沒上到課"
		WeekSummary.Headline.WORKED:
			return "認真打工的一週"
	if summary.is_blank:
		return "好好休息的一週"
	return "這週都在休息" if summary.stops else "平靜的一週"


static func _together(names: Array) -> String:
	return "與".join(names) if names.size() == 2 else "%d 項能力" % names.size()


## 沒有能力可以列出時，標題下方的一句說明。
static func explain(summary: WeekSummary, outlook: WeekOutlook) -> String:
	match summary.headline:
		WeekSummary.Headline.ACCUMULATED:
			return "上了 %d 堂課，還不足 1 點%s" % [summary.held_lessons, "" if outlook.is_final else "，會累積到之後"]
		WeekSummary.Headline.ALL_STOPPED:
			return "排了 %d 堂課，都改成休息了" % summary.planned_lessons
		WeekSummary.Headline.WORKED:
			return "打工 %d 格，收入 %s 元" % [summary.shifts, UiTokens.money(outlook.report.income)]
		WeekSummary.Headline.RESTED:
			# 舊存檔可能只排了排練，那時沒有任何一格被改掉。
			if summary.stops:
				return "排好的活動都改成休息了"
			return "疲勞 %d → %d" % [outlook.report.fatigue_start, outlook.report.fatigue_end]
	return ""


## 負債、破產與結束。沒有需要說的時為空字串。
static func standing(outlook: WeekOutlook) -> String:
	var debt: String = UiTokens.money(-outlook.report.cash_end)
	match outlook.standing():
		WeekOutlook.Standing.IN_DEBT:
			return "公司欠了 %s 元，要盡快還清" % debt
		WeekOutlook.Standing.LAST_CHANCE:
			return "公司欠 %s 元，下週再還不清就撐不下去" % debt
		WeekOutlook.Standing.BANKRUPT:
			return "欠了 %s 元，公司撐不下去了" % debt
		WeekOutlook.Standing.ENDED:
			return "第一個月結束了"
		WeekOutlook.Standing.ENDED_IN_DEBT:
			return "第一個月結束了，公司還欠 %s 元" % debt
	return ""


## 結束畫面的標題與說明。
static func ending(outlook: WeekOutlook, artist_name: String) -> Array[String]:
	match outlook.standing():
		WeekOutlook.Standing.BANKRUPT:
			return ["公司撐不下去了", "欠款還不清，辦公室只能先收起來。\n%s這段時間練到的，都還在。" % artist_name]
		WeekOutlook.Standing.ENDED_IN_DEBT:
			return ["第一個月結束了", "公司還欠 %s 元，不過你們撐過來了。\n和%s的故事，才剛開始。" % [UiTokens.money(-outlook.report.cash_end), artist_name]]
	return ["第一個月結束了", "公司還在，和%s的第一個月走完了。\n之後的故事還在製作中。" % artist_name]


## 停課的一組，例如「這週上滿（歌藝）1 格」。
static func stop(group: WeekSummary.Stop) -> String:
	var about: String = ""
	if group.reason in [LedgerEntry.Reason.WEEKLY_LIMIT, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED]:
		about = "（%s）" % "、".join(group.abilities.map(func(ability: String) -> String: return Abilities.NAMES[ability]))
	return "%s%s %d 格" % [ScheduleWords.STOPPED_BY[group.reason], about, group.slots.size()]
