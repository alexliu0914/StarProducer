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
			return "這週的訓練未能如期進行"
		WeekSummary.Headline.WORKED:
			return "打工收入入帳了"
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
## 2026-12-30 核准的正式文字。最後機會一定要直接說出破產。is_brief 為大字模式放不下全文時的精簡版本，意思相同，2026-12-31 核准。
static func standing(outlook: WeekOutlook, is_brief: bool = false) -> String:
	var debt: String = UiTokens.money(-outlook.report.cash_end)
	match outlook.standing():
		WeekOutlook.Standing.IN_DEBT:
			return "公司目前負債 %s 元，記得安排收入。" % debt
		WeekOutlook.Standing.LAST_CHANCE:
			if is_brief:
				return "負債 %s 元，下週若未還清就會破產。" % debt
			return "公司已負債 %s 元，下週結算時若仍有負債，公司將會破產。" % debt
		WeekOutlook.Standing.BANKRUPT:
			return "公司負債 %s 元，已無法繼續經營。" % debt
		WeekOutlook.Standing.ENDED:
			return "第一個月結束了"
		WeekOutlook.Standing.ENDED_IN_DEBT:
			return "第一個月結束了，公司仍有 %s 元的負債。" % debt
	return ""


## 結束畫面的文字。2026-12-30 核准。不提重新開局會繼承任何東西，也不說沒有發生過的事。
class Ending extends RefCounted:
	## 這一局怎麼結束的。
	var kind: String
	var title: String
	## 每段一行。
	var story: String
	## 首月體驗版之後還有內容。破產時這一局已經結束，不提示。
	var has_more: bool


static func ending(outlook: WeekOutlook, artist_name: String, has_trained: bool) -> Ending:
	var result: Ending = Ending.new()
	result.kind = "首月體驗版結束"
	result.has_more = true
	match outlook.standing():
		WeekOutlook.Standing.BANKRUPT:
			result.kind = "公司破產｜本局結束"
			result.title = "暫時落幕的星途"
			result.story = "公司的資金已經耗盡，這段經營旅程只能暫時畫下句點。\n和%s一起努力的日子，依然值得記住。\n如果有機會重新開始，你會做出什麼不同的選擇呢？" % artist_name
			result.has_more = false
		WeekOutlook.Standing.ENDED_IN_DEBT:
			result.title = "夢想仍在繼續"
			result.story = "第一個月結束了，公司仍有%s元的負債。\n經營的路比想像中艱難，但你和%s還是一起走到了這裡。\n下一步，得在夢想與現實之間找到平衡。" % [UiTokens.money(-outlook.report.cash_end), artist_name]
		_:
			result.title = "星途的第一步"
			# 整個月沒有上過課時，不可說每一次練習。
			var effort: String = "每一次練習、每一個決定，都讓夢想更靠近了一點。" if has_trained else "每一天的相處、每一個決定，都是這段路的一部分。"
			result.story = "從第一次見面到現在，你和%s一起走過了第一個月。\n%s\n屬於你們的星途，才正要開始。" % [artist_name, effort]
	return result


## 停課的一組，例如「這週上滿（歌藝）1 格」。
static func stop(group: WeekSummary.Stop) -> String:
	var about: String = ""
	if group.reason in [LedgerEntry.Reason.WEEKLY_LIMIT, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED]:
		about = "（%s）" % "、".join(group.abilities.map(func(ability: String) -> String: return Abilities.NAMES[ability]))
	return "%s%s %d 格" % [ScheduleWords.STOPPED_BY[group.reason], about, group.slots.size()]
