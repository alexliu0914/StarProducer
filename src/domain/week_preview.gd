class_name WeekPreview
extends RefCounted
## 玩家在執行前看到的那一份試算，由 GameSession.preview_week 產生，再交給 GameSession.commit_preview 執行。
## 記下當時的行程、前提與試算的每一筆紀錄。只要有任何一項不同，就不是玩家確認過的那一份，必須重新預覽。

var plan: WeekPlan
var outlook: WeekOutlook

## 產生當時的內容。之後改動上面兩個物件不會影響它。
var _basis: Array


## expected 為 state 執行 used 的試算。
func _init(state: GameState, used: WeekPlan, expected: WeekOutlook) -> void:
	plan = used.copy()
	outlook = expected
	_basis = _describe(state, plan, outlook)


## 由目前狀態重新產生的 latest，是不是和這一份完全相同。預覽物件被改過內容時也不相同。
func matches(latest: WeekPreview) -> bool:
	return _basis == latest._basis and _slots(plan) == _slots(latest.plan)


## 每一筆紀錄已經包含資金、疲勞、上課的能力與天賦的影響。沒有上課的能力與這一局的前提另外列出。
static func _describe(state: GameState, used: WeekPlan, expected: WeekOutlook) -> Array:
	return [used.week, _slots(used), state.artist.id, state.artist.abilities.duplicate(), state.debt_weeks, state.frame.starting_cash, state.frame.final_week, state.frame.debt_grace_weeks,
		expected.debt_weeks, expected.standing(), expected.report.entries.map(_values)]


## 依格子排列，與排入的先後無關。
static func _slots(used: WeekPlan) -> Array:
	return range(WeekPlan.SLOT_COUNT).map(used.action_at)


## 紀錄的全部欄位，日後新增欄位時自動包含。
static func _values(entry: LedgerEntry) -> Array:
	return entry.get_property_list().filter(func(property: Dictionary) -> bool: return property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(property: Dictionary) -> Variant: return entry.get(property["name"]))
