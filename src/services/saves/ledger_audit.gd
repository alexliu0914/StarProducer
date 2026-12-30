class_name LedgerAudit
extends RefCounted
## 讀取存檔的歷史帳本，並從開局狀態逐筆推算，確認它與存檔記錄的現金、能力、疲勞、零頭與負債週數一致。
## 由 SaveCodec 在讀檔時呼叫，格式見 docs/SAVE_FORMAT.md 的「帳本」。
##
## 只負責帳本：每一筆的欄位與型別、前後是否銜接、收支、成長公式、每週堂數與破產。
## 行程、階段與其他內容的檢查在 SaveCodec。這裡依賴目前資料的地方列在 docs/SAVE_FORMAT.md 的「讀檔時依賴目前資料的項目」。

## JSON 數字能精確表示的最大整數。
const MAX_INT: int = SaveEnvelope.MAX_INT
const ENTRIES_PER_WEEK: int = WeekPlan.SLOT_COUNT + 1

## 存檔使用固定的文字代號，因此 enum 可以重新排序。SaveCodec 寫入時使用同一份。
const REASONS: Dictionary[LedgerEntry.Reason, String] = {
	LedgerEntry.Reason.PLANNED: "planned",
	LedgerEntry.Reason.EXHAUSTED: "exhausted",
	LedgerEntry.Reason.NO_CASH: "no_cash",
	LedgerEntry.Reason.RENT: "rent",
	LedgerEntry.Reason.LOCKED: "locked",
	LedgerEntry.Reason.CAPPED: "capped",
	LedgerEntry.Reason.WEEKLY_LIMIT: "weekly_limit",
}
const FORMULAS: Dictionary[LedgerEntry.Formula, String] = {
	LedgerEntry.Formula.NONE: "",
	LedgerEntry.Formula.LEGACY: "legacy",
	LedgerEntry.Formula.STAGED: "staged",
	LedgerEntry.Formula.SEGMENTED: "segmented",
}

## 舊公式的零頭只到百分之一點。
const LEGACY_REST: int = 10000
## 倍率的合理範圍，避免損壞的數字相乘後溢位。
const MAX_PERCENT: int = 1000
## 一堂課最多跨過幾個階段。
const MAX_CROSSED: int = 20

const ENTRY_FIELDS: Array[String] = [
	"week", "slot", "reason", "planned_id", "action_id", "income", "artist_income", "expense",
	"cash_after", "stat", "ability_before", "ability_after", "formula", "gain", "stage", "effect", "condition", "crossed", "rest", "fatigue_before", "fatigue_after",
]

var _catalog: Catalog
## 第一個錯誤。之後的檢查結果不可靠，因此只回報一個。
var _error: String
## 目前讀到最新的公式。之後的紀錄不可能使用更舊的公式。
var _latest_formula: LedgerEntry.Formula = LedgerEntry.Formula.NONE


## 讀取 value 的帳本並寫入 state.ledger。回傳第一個錯誤，沒有錯誤時為空字串。
## state 必須已經讀好週次、階段、現金、負債週數、藝人與每位新人的潛力。有錯誤時 state.ledger 的內容不可使用。
static func read(value: Variant, state: GameState, catalog: Catalog) -> String:
	var audit: LedgerAudit = LedgerAudit.new()
	audit._catalog = catalog
	audit._read_ledger(value, state)
	return audit._error


## 依固定順序核對每一筆，因此重複、缺漏與順序錯誤都會被發現。
## 同時從開局狀態逐筆推算，最後必須等於存檔記錄的現金、能力、疲勞與負債週數。
func _read_ledger(value: Variant, state: GameState) -> void:
	if not _check(value is Array, "ledger 必須是清單"):
		return
	var records: Array = value
	var settled: int = state.week if state.phase in [GameState.Phase.REPORT, GameState.Phase.FINISHED] else state.week - 1
	if not _check(records.size() == settled * ENTRIES_PER_WEEK,
			"帳本應有 %d 筆，實際 %d 筆" % [settled * ENTRIES_PER_WEEK, records.size()]):
		return
	if state.artist == null:
		_check(state.phase == GameState.Phase.SCOUTING, "roster 沒有藝人，但遊戲已開始")
		_check(state.cash == state.frame.starting_cash and state.debt_weeks == 0, "探索階段的現金與 debt_weeks 必須是開局狀態")
		return

	var expected: GameState = GameState.new()
	expected.cash = state.frame.starting_cash
	# 只讀取潛力上限，不會修改。
	expected.candidates = state.candidates
	expected.artist = ArtistState.begin(state.artist.id, state.candidates[state.artist.id].potential, state.artist.contract, state.artist.loyalty)
	for week: int in range(1, settled + 1):
		var page: Array[LedgerEntry] = []
		for index: int in ENTRIES_PER_WEEK:
			var slot: int = index if index < WeekPlan.SLOT_COUNT else LedgerEntry.NO_SLOT
			var entry: LedgerEntry = _read_entry(records[(week - 1) * ENTRIES_PER_WEEK + index], week, slot, expected)
			if _error:
				return
			page.append(entry)
		_check_weekly_limit(page)
		if _error:
			_error = "帳本第 %d 週：%s" % [week, _error]
			return
		page.make_read_only()
		state.ledger[week] = page
		expected.debt_weeks = expected.debt_weeks + 1 if expected.cash < 0 else 0
		if week < settled and expected.debt_weeks > state.frame.debt_grace_weeks:
			_check(false, "第 %d 週已破產，不應有之後的帳本" % week)
			return
	_check(expected.cash == state.cash, "現金 %d 與帳本 %d 不符" % [state.cash, expected.cash])
	_check(expected.debt_weeks == state.debt_weeks, "debt_weeks 與帳本不符")
	_check(expected.artist.abilities == state.artist.abilities, "藝人能力與帳本不符")
	_check(expected.artist.fatigue == state.artist.fatigue, "藝人疲勞與帳本不符")
	_check(expected.artist.rests == state.artist.rests, "藝人成長的零頭與帳本不符")
	for ability: String in Abilities.IDS:
		_check(state.artist.rests[ability] == 0 or state.artist.abilities[ability] < state.candidates[state.artist.id].potential.caps[ability], "%s 到達上限後不應該有零頭" % ability)


func _read_entry(value: Variant, week: int, slot: int, expected: GameState) -> LedgerEntry:
	var entry: LedgerEntry = LedgerEntry.new()
	if _check(value is Dictionary, "必須是物件"):
		var record: Dictionary = value
		_check_fields(record, ENTRY_FIELDS, "")
		if not _error:
			_fill_entry(entry, record, week, slot)
		if not _error:
			_check_entry(entry, expected)
	# 長期存檔有數萬筆，只在出錯時才組合位置說明。
	if _error:
		_error = "帳本第 %d 週第 %d 格：%s" % [week, slot, _error]
	return entry


func _fill_entry(entry: LedgerEntry, record: Dictionary, week: int, slot: int) -> void:
	entry.week = _int(record, "week", week, week)
	entry.slot = _int(record, "slot", slot, slot)
	entry.reason = _id(record, "reason", REASONS)
	if _check(record["planned_id"] is String and record["action_id"] is String and record["stat"] is String,
			"planned_id、action_id 與 stat 必須是文字"):
		entry.planned_id = record["planned_id"]
		entry.action_id = record["action_id"]
		entry.stat = record["stat"]
	entry.income = _int(record, "income", 0, MAX_INT)
	entry.artist_income = _int(record, "artist_income", 0, MAX_INT)
	entry.expense = _int(record, "expense", 0, MAX_INT)
	entry.cash_after = _int(record, "cash_after", -MAX_INT, MAX_INT)
	entry.ability_before = _int(record, "ability_before", 0, MAX_INT)
	entry.ability_after = _int(record, "ability_after", 0, MAX_INT)
	entry.formula = _id(record, "formula", FORMULAS)
	entry.gain = _int(record, "gain", 0, Abilities.MAXIMUM)
	entry.stage = _int(record, "stage", 0, MAX_PERCENT)
	entry.effect = _int(record, "effect", 0, MAX_PERCENT)
	entry.condition = _int(record, "condition", 0, MAX_PERCENT)
	entry.crossed = _read_crossed(record["crossed"], entry.ability_before)
	entry.rest = _int(record, "rest", 0, AbilityRules.POINT - 1)
	entry.fatigue_before = _int(record, "fatigue_before", 0, 100)
	entry.fatigue_after = _int(record, "fatigue_after", 0, 100)


## 核對一筆紀錄與前一筆銜接，並把 expected 推進到這一筆之後。
func _check_entry(entry: LedgerEntry, expected: GameState) -> void:
	expected.cash += entry.income - entry.expense
	_check(entry.cash_after == expected.cash, "現金與收支不符")
	var artist: ArtistState = expected.artist
	if entry.slot == LedgerEntry.NO_SLOT:
		_check(entry.reason == LedgerEntry.Reason.RENT and entry.action_id == LedgerEntry.RENT_SOURCE
			and not entry.planned_id and not entry.stat and entry.fatigue_before == 0 and entry.fatigue_after == 0,
			"租金紀錄不正確")
	else:
		if not _catalog.actions.has(entry.planned_id) or not _catalog.actions.has(entry.action_id):
			_check(false, "未知行程 %s 或 %s" % [entry.planned_id, entry.action_id])
		match entry.reason:
			LedgerEntry.Reason.PLANNED:
				_check(entry.action_id == entry.planned_id, "執行的動作與排程不同")
			LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.WEEKLY_LIMIT:
				_check(entry.action_id == Catalog.REST and entry.planned_id != Catalog.REST, "被迫休息的動作不正確")
			_:
				_check(false, "reason 不適用於行程")
		if entry.reason in [LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.WEEKLY_LIMIT] and _catalog.actions.has(entry.planned_id):
			var planned: String = _catalog.ability_of(entry.planned_id)
			# 不與目前的門檻比較，因此日後調整門檻不影響既有的紀錄。
			if _check(planned != "", "只有課程會因為門檻、上限或每週堂數改為休息"):
				_check((artist.abilities[planned] == expected.candidates[artist.id].potential.caps[planned]) == (entry.reason == LedgerEntry.Reason.CAPPED), "停課的原因與能力上限不符")
		_check(entry.fatigue_before == artist.fatigue, "疲勞與前一筆不連續")
		artist.fatigue = entry.fatigue_after
		if _catalog.actions.has(entry.action_id):
			_check(entry.stat == _catalog.ability_of(entry.action_id), "訓練的能力與動作不同")
	if not entry.stat:
		_check(entry.ability_before == 0 and entry.ability_after == 0 and entry.formula == LedgerEntry.Formula.NONE and entry.gain == 0
			and entry.stage == 0 and entry.effect == 0 and entry.condition == 0 and entry.crossed.is_empty() and entry.rest == 0, "沒有訓練卻有能力變化")
	elif _check(artist.abilities.has(entry.stat), "未知能力"):
		_check(entry.ability_before == artist.abilities[entry.stat], "能力與前一筆不連續")
		_check(entry.ability_after >= entry.ability_before, "訓練後能力下降")
		_check_growth(entry, artist.rests[entry.stat], expected.candidates[artist.id].potential.caps[entry.stat])
		artist.abilities[entry.stat] = entry.ability_after
		artist.rests[entry.stat] = entry.rest


## 每週堂數用完之後不可能再上同一項能力的課，而且同一週的六項能力使用相同的上限。
## 只核對有這種停課的週次，也不與目前的上限比較，因此規則加入之前的紀錄與日後調整上限都不受影響。
func _check_weekly_limit(page: Array[LedgerEntry]) -> void:
	var taken: Dictionary[String, int] = {}
	var stopped: Dictionary[String, int] = {}
	for entry: LedgerEntry in page:
		if entry.stat:
			_check(not stopped.has(entry.stat), "每週堂數用完之後又上了課")
			taken[entry.stat] = taken.get(entry.stat, 0) + 1
		elif entry.reason == LedgerEntry.Reason.WEEKLY_LIMIT:
			var ability: String = _catalog.ability_of(entry.planned_id)
			stopped[ability] = taken.get(ability, 0)
	if stopped.is_empty():
		return
	var limit: int = stopped.values()[0]
	_check(limit > 0 and stopped.values().all(func(count: int) -> bool: return count == limit)
		and taken.values().all(func(count: int) -> bool: return count <= limit), "每週堂數的上限不一致")


## 依當時的公式核對成長。第 7 版以前只記得結果，因此只檢查能不能銜接，不以新公式重算。
## 其餘的公式以紀錄自己的數字重算，不讀取現在的課程資料，因此日後調整平衡不影響既有的紀錄。
func _check_growth(entry: LedgerEntry, rest: int, cap: int) -> void:
	_check(entry.formula != LedgerEntry.Formula.NONE, "訓練沒有公式版本")
	_check(entry.formula >= _latest_formula, "較舊公式的紀錄出現在新公式之後")
	_latest_formula = entry.formula
	match entry.formula:
		LedgerEntry.Formula.LEGACY:
			_check(entry.effect > 0 and entry.gain == 0 and entry.stage == 0 and entry.condition == 0 and entry.crossed.is_empty() and entry.rest % LEGACY_REST == 0, "舊公式的紀錄不正確")
		LedgerEntry.Formula.STAGED, LedgerEntry.Formula.SEGMENTED:
			if not _check(entry.gain > 0 and entry.stage > 0 and entry.effect > 0 and entry.condition > 0, "訓練沒有成長倍率"):
				return
			# 第 8 版整堂課只使用上課前的階段，等於只有一個階段的分段計算。
			var stages: Array[Vector2i] = [Vector2i(0, entry.stage)]
			if entry.formula == LedgerEntry.Formula.SEGMENTED:
				stages.append_array(entry.crossed)
			if not _check(AbilityRules.common_multiple(stages) > 0, "能力階段的效率不合理"):
				return
			var growth: AbilityRules.Growth = AbilityRules.train(entry.ability_before, rest, entry.gain * entry.effect * entry.condition, stages, cap)
			_check(entry.ability_before < cap and entry.ability_after == growth.value and entry.rest == growth.rest and entry.crossed == growth.crossed, "成長與紀錄的倍率不符")


## 途中跨進的階段。起點必須高於上課前的能力，而且由低到高。
func _read_crossed(value: Variant, before: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _check(value is Array and (value as Array).size() <= MAX_CROSSED, "crossed 必須是清單"):
		return result
	var previous: int = before
	for stage: Variant in value:
		if not _check(stage is Array and stage.size() == 2 and _is_int(stage[0], previous + 1, Abilities.MAXIMUM) and _is_int(stage[1], 1, MAX_PERCENT), "crossed 的階段不正確"):
			return result
		previous = int(stage[0])
		result.append(Vector2i(previous, int(stage[1])))
	return result


## 以下六個函式與 SaveCodec 的同名函式相同。各自記錄自己的第一個錯誤，因此不共用。


## 不允許未知欄位，否則下次存檔會默默丟掉它們。
func _check_fields(record: Dictionary, fields: Array[String], label: String) -> void:
	if record.has_all(fields) and record.size() == fields.size():
		return
	for field: String in fields:
		if not record.has(field):
			_check(false, "%s缺少欄位 %s" % [label, field])
	for field: Variant in record:
		if not field in fields:
			_check(false, "%s有未知欄位 %s" % [label, field])


func _int(record: Dictionary, field: String, minimum: int, maximum: int) -> int:
	var value: Variant = record.get(field)
	if _is_int(value, minimum, maximum):
		return int(value)
	_check(false, "%s 必須是 %d 到 %d 的整數" % [field, minimum, maximum])
	return minimum


func _is_int(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float and value == floorf(value)) and value >= minimum and value <= maximum


## 由文字代號找回 enum 值。
func _id(record: Dictionary, field: String, ids: Dictionary) -> int:
	var value: Variant = record.get(field)
	var key: Variant = ids.find_key(value) if value is String else null
	if key == null:
		_check(false, "%s 的值 %s 不正確" % [field, _describe(value)])
		return 0
	return key


## 錯誤訊息中的內容。不是文字時只寫型別，它可能是很大的物件。
func _describe(value: Variant) -> String:
	return value if value is String else type_string(typeof(value))


func _check(condition: bool, message: String) -> bool:
	if not condition and not _error:
		_error = message
	return condition
