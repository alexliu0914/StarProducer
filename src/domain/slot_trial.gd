class_name SlotTrial
extends RefCounted
## 試著把一項活動排進某一格的結果。逐格安排與連續填入共用同一套判斷，畫面不自己決定能不能排。
## 只使用 GameSession 的正式查詢與 set_slot，沒有另一套規則。內容是副本。

const NOT_AVAILABLE: String = "現在不能安排這個活動"

var slot: int
var action_id: String
## 不能排入的原因。可以排入時為空字串。
var refusal: String
## 排入之後這一格的試算。整份行程不能使用時為 null。
var entry: LedgerEntry
## 本來可以照常進行，排入之後會改成休息的其他格子。
var disrupted: Array[LedgerEntry] = []
## 原本就是同一項活動，行程不會改變。
var is_unchanged: bool
## 這一格會改成休息的原因。照常進行時為空字串。
var interruption: String
## 排入之後這一週的處境。整份行程不能使用時為 null。
var outlook: WeekOutlook


## 不改變任何狀態。新排入的活動必須真的會進行：排了也只會改成休息的，一律拒絕並說明原因。
## 原本就是同一項活動時不算新增，因此前面的改變讓它超額之後，再選一次也不是錯誤。
static func of(session: GameSession, target: int, id: String) -> SlotTrial:
	var trial: SlotTrial = SlotTrial.new()
	trial.slot = target
	trial.action_id = id
	var plan: WeekPlan = session.current_plan()
	trial.is_unchanged = plan.action_at(target) == id
	var action: Catalog.Action = session.catalog.actions.get(id)
	if session.check_plan(plan) == GameSession.Outcome.WRONG_PHASE or not trial.is_unchanged and (action == null or not action.is_offered):
		trial.refusal = NOT_AVAILABLE
		return trial
	var changed: WeekPlan = plan.copy()
	changed.slots[target] = id
	trial.outlook = session.outlook(changed)
	if trial.outlook == null:
		if not trial.is_unchanged:
			trial.refusal = _explain_illegal(session, plan, target, id)
		return trial
	var after: WeekReport = trial.outlook.report
	trial.entry = after.entries[target]
	trial.interruption = session.explain_interruption(after, target)
	if not trial.is_unchanged:
		trial.refusal = trial.interruption
	var before: WeekReport = session.preview(plan)
	var stopped: Array = before.interrupted.map(func(other: LedgerEntry) -> int: return other.slot) if before else []
	trial.disrupted = after.interrupted.filter(func(other: LedgerEntry) -> bool: return other.slot != target and not other.slot in stopped)
	return trial


## 可以排入時才修改行程。
static func put(session: GameSession, target: int, id: String) -> SlotTrial:
	var trial: SlotTrial = of(session, target, id)
	if trial.refusal.is_empty() and not trial.is_unchanged and session.set_slot(target, id) != GameSession.Outcome.OK:
		trial.refusal = NOT_AVAILABLE
	return trial


## 行程本身不允許，例如打工已經排滿。
static func _explain_illegal(session: GameSession, plan: WeekPlan, target: int, id: String) -> String:
	for offer: ActivityOffer in session.activities_at(plan, target):
		if offer.id == id and not offer.can_plan():
			return offer.explain()
	return NOT_AVAILABLE
