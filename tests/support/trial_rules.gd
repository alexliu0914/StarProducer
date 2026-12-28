class_name TrialRules
extends RefCounted
## **只供平衡模擬，正式遊戲不使用，也不會匯出。** 同一位藝人在同一週重複上同一項能力的課時，四種候選規則的結算。
##
## 2026-12-28 採用方案 B，已寫入正式規則。這裡保留當時獨立的寫法，用來和正式結算互相核對，因此執行時會暫時解除正式的每週上限。
##
## 每一格都由正式的 WeekRules 執行，因此工作、資金、疲勞、門檻、上限與天賦完全相同，只在重複上課時另外處理。
## 次數依藝人、能力與週次獨立計算，不同等級共用，只計算真正執行的課程。改成休息的課不計算。

var id: String
var label: String
## 同一項能力每週最多幾堂，0 為不限制。
var limit: int = 0
## 第 1、2、3……堂的成長百分比，之後都使用最後一個。空白為一律 100%。
var percents: Array[int] = []
## 取代正式的能力階段效率，空白為使用正式數值。只有另外提出的方案使用。
var stages: Array[int] = []
## 因為超過 limit 而改成休息的次數。
var stopped: int = 0


static func create(rule_id: String) -> TrialRules:
	var rules: TrialRules = TrialRules.new()
	rules.id = rule_id
	match rule_id:
		"A":
			rules.label = "不限制"
		"B":
			rules.label = "每週最多 3 堂"
			rules.limit = 3
		"C":
			rules.label = "遞減"
			rules.percents = [100, 100, 100, 50, 25, 10]
		"D":
			rules.label = "較強的遞減"
			rules.percents = [100, 100, 75, 35, 15, 5]
		"E":
			rules.label = "每週最多 3 堂，700 以上效率 15%、8%、4%"
			rules.limit = 3
			rules.stages = [120, 110, 100, 75, 50, 15, 8, 4]
	return rules


## 這週第 order 堂同一項能力的課有多少成長。被限制的課為 0。
func percent_of(order: int) -> int:
	if limit > 0 and order > limit:
		return 0
	return percents[mini(order, percents.size()) - 1] if percents else 100


## 結算一週，直接修改 state。state 必須在排程階段，plan 必須已通過檢查。
func settle(catalog: Catalog, state: GameState, plan: WeekPlan) -> void:
	var official: int = catalog.courses.weekly_limit
	catalog.courses.weekly_limit = WeekPlan.SLOT_COUNT
	state.plan = plan.copy()
	var entries: Array[LedgerEntry] = []
	var taken: Dictionary[String, int] = {}
	for slot: int in WeekPlan.SLOT_COUNT:
		var planned: String = plan.action_at(slot)
		var ability: String = catalog.ability_of(planned)
		var percent: int = percent_of(taken.get(ability, 0) + 1) if ability else 100
		if percent == 0:
			stopped += 1
			entries.append(WeekRules.run_slot(catalog, state, slot, Catalog.REST, entries))
			continue
		var rest: int = StateAccess.artist(state).rests[ability] if ability else 0
		var entry: LedgerEntry = WeekRules.run_slot(catalog, state, slot, planned, entries)
		if entry.stat:
			taken[ability] = taken.get(ability, 0) + 1
			if percent < 100:
				_reduce(catalog, state, entry, rest, percent)
		entries.append(entry)
	WeekRules.finish_week(catalog, state, entries)
	catalog.courses.weekly_limit = official


## 以減少後的訓練量重新計算這堂課。百分比直接乘進訓練量，並把訓練量的單位細分為百分之一，因此沒有捨去。
func _reduce(catalog: Catalog, state: GameState, entry: LedgerEntry, rest: int, percent: int) -> void:
	var growth: AbilityRules.Growth = AbilityRules.train(entry.ability_before, rest, entry.gain * entry.effect * entry.condition * percent,
		catalog.courses.stages_from(entry.ability_before), StateAccess.potential(state, StateAccess.artist(state).id).caps[entry.stat], 100)
	entry.ability_after = growth.value
	entry.rest = growth.rest
	entry.crossed = growth.crossed
	StateAccess.artist(state).abilities[entry.stat] = growth.value
	StateAccess.artist(state).rests[entry.stat] = growth.rest
