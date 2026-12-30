class_name ScheduleWords
extends RefCounted
## 行程畫面與工作室共用的日期、時段與活動文字。

const DAYS: Array[String] = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]
const PERIODS: Array[String] = ["早", "午", "晚"]


## 例如「週五晚」。
static func slot_name(slot: int) -> String:
	@warning_ignore("integer_division")
	return DAYS[slot / WeekPlan.PERIODS] + PERIODS[slot % WeekPlan.PERIODS]


static func activity_name(catalog: Catalog, id: String) -> String:
	var known: String = catalog.name_of(id)
	return known if known else "已取消的活動"


## 活動分布，例如「課程 6・打工 6・休息 9」。不說還有幾格沒排，因為休息也是正式的安排。
static func counts(session: GameSession) -> String:
	var found: Dictionary[String, int] = session.plan_counts(session.current_plan())
	var parts: Array[String] = []
	for kind: String in found:
		parts.append("%s %d" % ["課程" if kind == Catalog.Action.COURSE else activity_name(session.catalog, kind), found[kind]])
	return "・".join(parts)


static func signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + UiTokens.money(amount)
