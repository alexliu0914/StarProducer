class_name ScheduleWords
extends RefCounted
## 行程畫面與工作室共用的日期、時段與活動文字。

const DAYS: Array[String] = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]
const PERIODS: Array[String] = ["早", "午", "晚"]
## 停課原因的簡短說法。週報與行程使用同一份。
const STOPPED_BY: Dictionary[LedgerEntry.Reason, String] = {
	LedgerEntry.Reason.EXHAUSTED: "太累", LedgerEntry.Reason.NO_CASH: "資金不足", LedgerEntry.Reason.LOCKED: "還沒解鎖",
	LedgerEntry.Reason.CAPPED: "沒有成長空間", LedgerEntry.Reason.WEEKLY_LIMIT: "這週上滿",
}
## 行程還有不能執行的格子時，選項的數字是把它們當成休息算出來的。
const ESTIMATE: String = "未修正的行程暫以休息估算"


## 例如「週五晚」。
static func slot_name(slot: int) -> String:
	@warning_ignore("integer_division")
	return DAYS[slot / WeekPlan.PERIODS] + PERIODS[slot % WeekPlan.PERIODS]


static func activity_name(catalog: Catalog, id: String) -> String:
	var known: String = catalog.name_of(id)
	return known if known else "停辦活動"


## 活動分布，例如「課程 6・打工 6・休息 9」。不說還有幾格沒排，因為休息也是正式的安排。
## 名稱相同的合併計算，例如兩種已經停辦的活動。
static func counts(session: GameSession) -> String:
	var found: Dictionary[String, int] = session.plan_counts(session.current_plan())
	var shown: Dictionary[String, int] = {}
	for kind: String in found:
		var name: String = "課程" if kind == Catalog.Action.COURSE else activity_name(session.catalog, kind)
		shown[name] = shown.get(name, 0) + found[kind]
	return "・".join(shown.keys().map(func(name: String) -> String: return "%s %d" % [name, shown[name]]))


## 一項能力這週的堂數，count 為安排與實際會上的堂數。全部上得到時寫每週上限，例如「2/3」，否則寫「4上3」。
static func lessons(count: Vector2i, limit: int) -> String:
	return "%d上%d" % [count.x, count.y] if count.y < count.x else "%d/%d" % [count.x, limit]


## 行程還不能執行時，不知道會上幾堂。
static func unknown_lessons(limit: int) -> String:
	return "—/%d" % limit


## 沒有任何成長時說明原因，判定來自 WeekSummary。
static func no_growth(summary: WeekSummary, is_final: bool) -> String:
	match summary.no_growth:
		WeekSummary.NoGrowth.NO_LESSONS:
			return "這週沒有安排課程"
		WeekSummary.NoGrowth.TOO_SMALL:
			return "上了 %d 堂，不足 1 點%s" % [summary.held_lessons, "" if is_final else "，會累積到之後"]
	# 原因不只一種時不挑其中一個說，每一格的原因點開就看得到。
	var stops: Array[WeekSummary.Stop] = summary.stops.filter(func(stop: WeekSummary.Stop) -> bool: return stop.lessons > 0)
	return "排了 %d 堂課，%s會改成休息" % [summary.planned_lessons, "都因為%s" % STOPPED_BY[stops[0].reason] if stops.size() == 1 else "全部"]


static func signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + UiTokens.money(amount)
