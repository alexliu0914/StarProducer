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
static func counts(session: GameSession) -> String:
	var found: Dictionary[String, int] = session.plan_counts(session.current_plan())
	var parts: Array[String] = []
	for kind: String in found:
		parts.append("%s %d" % ["課程" if kind == Catalog.Action.COURSE else activity_name(session.catalog, kind), found[kind]])
	return "・".join(parts)


## 一項能力這週的堂數，count 為安排與實際會上的堂數。全部上得到時寫每週上限，例如「2/3」，否則寫「4上3」。
static func lessons(count: Vector2i, limit: int) -> String:
	return "%d上%d" % [count.x, count.y] if count.y < count.x else "%d/%d" % [count.x, limit]


static func signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + UiTokens.money(amount)
