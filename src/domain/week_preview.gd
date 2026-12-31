class_name WeekPreview
extends RefCounted
## 玩家在執行前看到的那一份試算，由 GameSession.preview_week 產生，再交給 GameSession.commit_preview 執行。
## 執行時重新試算並核對這裡的全部內容與結算的前提。只要有任何一項不同，包含這個物件被改過，
## 就不是玩家確認過的那一份，必須重新預覽。

var plan: WeekPlan
var outlook: WeekOutlook

## 產生當時的前提：試算的紀錄看不出來的部分，例如沒有上課的能力與這一局的寬限。
var _basis: Array


## expected 為 state 執行 used 的試算。
func _init(state: GameState, used: WeekPlan, expected: WeekOutlook) -> void:
	plan = used.copy()
	outlook = expected
	_basis = [state.artist.id, state.artist.abilities.duplicate(), state.debt_weeks, state.frame.starting_cash, state.frame.final_week, state.frame.debt_grace_weeks]


## 由目前狀態重新產生的 latest，是不是和這一份完全相同。比較的是現在的內容，不是產生時的快照。
func matches(latest: WeekPreview) -> bool:
	return _basis == latest._basis and _contents(plan) == _contents(latest.plan) and _contents(outlook) == _contents(latest.outlook)


## 物件的全部欄位，包含裡面的週報與每一筆紀錄。日後新增欄位時自動包含。
static func _contents(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(_contents)
	if not value is Object:
		return value
	return (value as Object).get_property_list().filter(func(property: Dictionary) -> bool: return property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(property: Dictionary) -> Variant: return _contents((value as Object).get(property["name"])))
