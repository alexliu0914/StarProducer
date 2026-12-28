class_name SaveCodec
extends RefCounted
## 在遊戲狀態與存檔內容之間轉換。格式見 docs/SAVE_FORMAT.md。
## 改動任何欄位都必須提高 SaveMigrations.CURRENT_SCHEMA 並加入遷移步驟。

## JSON 數字能精確表示的最大整數。
const MAX_INT: int = 9007199254740991
const ENTRIES_PER_WEEK: int = WeekPlan.SLOT_COUNT + 1

## 存檔使用固定的文字代號，因此 enum 可以重新排序。
const PHASES: Dictionary[GameState.Phase, String] = {
	GameState.Phase.SCOUTING: "scouting",
	GameState.Phase.PLANNING: "planning",
	GameState.Phase.REPORT: "report",
	GameState.Phase.FINISHED: "finished",
}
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
const BODY_FIELDS: Array[String] = [
	"catalog", "game_version", "saved_at", "seed", "rng_state",
	"week", "phase", "cash", "debt_weeks", "roster", "plan", "ledger",
	"rival_id", "scouting", "story", "prep_day",
]
const ENTRY_FIELDS: Array[String] = [
	"week", "slot", "reason", "planned_id", "action_id", "income", "artist_income", "expense",
	"cash_after", "stat", "ability_before", "ability_after", "formula", "gain", "stage", "effect", "condition", "crossed", "rest", "fatigue_before", "fatigue_after",
]

## 這些步驟之後，對方同意的條件不變。
const KEEPS_OFFER: Array[ContractTalks.Kind] = [
	ContractTalks.Kind.HEARD, ContractTalks.Kind.HELD, ContractTalks.Kind.STRAINED, ContractTalks.Kind.BROKE, ContractTalks.Kind.ENDED, ContractTalks.Kind.REOPENED,
]

var _catalog: Catalog
## 第一個錯誤。之後的檢查結果不可靠，因此只回報一個。
var _error: String
## 目前讀到最新的公式。之後的紀錄不可能使用更舊的公式。
var _latest_formula: LedgerEntry.Formula = LedgerEntry.Formula.NONE


static func encode(session: GameSession, saved_at: int, game_version: String) -> Dictionary:
	var state: GameState = session.state
	var random: Dictionary[String, String] = session.rng.to_save()
	var roster: Array[Dictionary] = []
	if state.artist:
		var artist: Dictionary = {"id": state.artist.id, "fatigue": state.artist.fatigue, "contract": _encode_contract(state.artist.contract), "loyalty": state.artist.loyalty}
		artist.merge(state.artist.abilities)
		artist["rests"] = state.artist.rests.duplicate()
		roster.append(artist)
	var scouting: Dictionary[String, Dictionary] = {}
	for id: String in state.candidates:
		scouting[id] = {
			"marks": state.candidates[id].marks.keys().map(func(mark: CandidateState.Mark) -> String: return CandidateState.MARK_IDS[mark]),
			"potential": _encode_potential(state.candidates[id].potential),
			"traits": _encode_traits(state.candidates[id]),
			"revealed": state.candidates[id].revealed.keys(),
			"visits": state.candidates[id].visits.duplicate(),
			"facts": state.candidates[id].facts.keys(),
			"relationship": _encode_relationship(state.candidates[id].relationship),
			"talks": _encode_talks(state.candidates[id].talks),
		}
	var plan: Dictionary[String, String] = {}
	for slot: int in state.plan.slots:
		plan[str(slot)] = state.plan.slots[slot]
	var weeks: Array[int] = state.ledger.keys()
	weeks.sort()
	var ledger: Array[Dictionary] = []
	for week: int in weeks:
		for entry: LedgerEntry in state.ledger[week]:
			ledger.append(_encode_entry(entry))
	return {
		"catalog": session.catalog.version,
		"game_version": game_version,
		"saved_at": saved_at,
		"seed": random["seed"],
		"rng_state": random["rng_state"],
		"week": state.week,
		"phase": PHASES[state.phase],
		"cash": state.cash,
		"debt_weeks": state.debt_weeks,
		"roster": roster,
		"plan": plan,
		"ledger": ledger,
		"rival_id": state.rival_id,
		"scouting": scouting,
		"prep_day": state.prep_day,
		"story": {"read": state.story.read.duplicate(), "choices": state.story.choices.duplicate(), "skipped": state.story.skipped.keys()},
	}


## 全部檢查通過才會帶有 session。產生的狀態不與 body 共用任何物件。
static func decode(body: Dictionary, catalog: Catalog) -> LoadResult:
	var codec: SaveCodec = SaveCodec.new()
	codec._catalog = catalog
	return codec._decode(body)


static func _encode_potential(potential: Potential) -> Dictionary:
	return {"generation": potential.generation, "aptitude": potential.aptitude, "start": potential.start.duplicate(), "caps": potential.caps.duplicate()}


static func _encode_traits(candidate: CandidateState) -> Dictionary:
	return {
		"generation": candidate.traits.generation, "cores": candidate.traits.cores.duplicate(), "positives": candidate.traits.positives.duplicate(), "negative": candidate.traits.negative,
		"known": candidate.known_traits.keys(), "progress": candidate.trait_progress.duplicate(),
	}


static func _encode_relationship(relationship: RelationshipState) -> Dictionary:
	return {
		"start": relationship.start.duplicate(),
		"events": relationship.events.map(func(event: RelationshipState.Event) -> Dictionary:
			return {"source": event.source, "approach": event.approach, "change": event.change.duplicate(), "setback": event.is_setback}),
	}


static func _encode_contract(contract: Contract) -> Dictionary:
	return {"terms": contract.terms, "company_share": contract.company_share, "signed_day": contract.signed_day, "promises": contract.promises.duplicate()}


static func _encode_talks(talks: ContractTalks) -> Dictionary:
	return {
		"terms": talks.terms,
		"basis": talks.basis,
		"moves": talks.moves.map(func(move: ContractTalks.Move) -> Dictionary:
			return {"day": move.day, "kind": ContractTalks.KIND_IDS[move.kind], "asked": move.asked, "offer": move.offer}),
	}


static func _encode_entry(entry: LedgerEntry) -> Dictionary:
	return {
		"week": entry.week,
		"slot": entry.slot,
		"reason": REASONS[entry.reason],
		"planned_id": entry.planned_id,
		"action_id": entry.action_id,
		"income": entry.income,
		"artist_income": entry.artist_income,
		"expense": entry.expense,
		"cash_after": entry.cash_after,
		"stat": entry.stat,
		"ability_before": entry.ability_before,
		"ability_after": entry.ability_after,
		"formula": FORMULAS[entry.formula],
		"gain": entry.gain,
		"stage": entry.stage,
		"effect": entry.effect,
		"condition": entry.condition,
		"crossed": entry.crossed.map(func(stage: Vector2i) -> Array: return [stage.x, stage.y]),
		"rest": entry.rest,
		"fatigue_before": entry.fatigue_before,
		"fatigue_after": entry.fatigue_after,
	}


func _decode(body: Dictionary) -> LoadResult:
	# 內容版本不同時，後面的 ID 與數值範圍都不能用目前的資料判斷。
	if _is_int(body.get("catalog"), 1, MAX_INT) and int(body["catalog"]) != _catalog.version:
		return LoadResult.failed(LoadResult.Status.INCOMPATIBLE_CATALOG,
			"存檔的內容版本為 %d，目前為 %d" % [body["catalog"], _catalog.version])
	var result: LoadResult = LoadResult.new()
	var state: GameState = GameState.new()
	var random: SeededRng = SeededRng.from_save(body)
	_check_fields(body, BODY_FIELDS, "存檔")
	_check(random != null, "亂數種子或狀態不正確")
	_check(body.get("game_version") is String, "game_version 必須是文字")
	_int(body, "catalog", 1, MAX_INT)
	result.saved_at = _int(body, "saved_at", 0, MAX_INT)
	state.week = _int(body, "week", 1, _catalog.final_week)
	state.prep_day = _int(body, "prep_day", 1, MAX_INT)
	state.cash = _int(body, "cash", -MAX_INT, MAX_INT)
	state.debt_weeks = _int(body, "debt_weeks", 0, MAX_INT)
	state.phase = _id(body, "phase", PHASES)
	_read_scouting(body.get("scouting"), state)
	_read_roster(body.get("roster"), state)
	_read_plan(body.get("plan"), state)
	_read_ledger(body.get("ledger"), state)
	_read_rival(body.get("rival_id"), state)
	_read_story(body.get("story"), state)
	if not _error:
		_check_phase(state)
	if _error:
		return LoadResult.failed(LoadResult.Status.DAMAGED, _error)
	result.status = LoadResult.Status.LOADED
	result.game_version = body["game_version"]
	result.session = GameSession.new(_catalog, state, random)
	return result


func _read_roster(value: Variant, state: GameState) -> void:
	if not _check(value is Array and (value as Array).size() <= 1, "roster 必須是最多一位藝人的清單") \
			or (value as Array).is_empty() or _error:
		return
	var record: Variant = value[0]
	if not _check(record is Dictionary, "roster 的藝人必須是物件"):
		return
	var id: Variant = record.get("id")
	if not _check(id is String and _catalog.artists.has(id), "未知藝人 %s" % _describe(id)):
		return
	var fields: Array[String] = ["id", "fatigue", "contract", "loyalty", "rests"]
	fields.append_array(Abilities.IDS)
	_check_fields(record, fields, "藝人 %s" % id)
	var artist: ArtistState = ArtistState.new()
	artist.id = id
	artist.fatigue = _int(record, "fatigue", 0, 100)
	for ability: String in Abilities.IDS:
		artist.abilities[ability] = _int(record, ability, 0, state.candidates[id].potential.caps[ability])
	if _check(record.get("rests") is Dictionary, "rests 必須是物件"):
		_check_fields(record["rests"], Abilities.IDS, "rests ")
		for ability: String in Abilities.IDS:
			artist.rests[ability] = _int(record["rests"], ability, 0, AbilityRules.POINT - 1)
	artist.loyalty = _int(record, "loyalty", 0, LoyaltyRules.MAXIMUM)
	artist.contract = _read_contract(record.get("contract"), state)
	state.artist = artist
	_check(state.candidates[id].has(CandidateState.Mark.AUDITIONED), "已簽約的藝人沒有完成試演")
	# 由第 3 版升級的合約沒有談判紀錄。
	var talks: ContractTalks = state.candidates[id].talks
	_check(artist.contract.company_share == (talks.offer() if talks.is_open() else Contract.ORIGINAL_SHARE) and not talks.is_closed(), "合約的分成與談判結果不同")
	_check(artist.contract.terms == talks.terms or not talks.is_started(), "合約的條款與談判不同")


## 分成依簽約時的條款判斷，因此舊合約不受新合約的範圍限制。
## 不檢查約定是否仍存在，因此調整人格資料不會讓舊存檔失效。
func _read_contract(value: Variant, state: GameState) -> Contract:
	var contract: Contract = Contract.new()
	if _check(value is Dictionary, "contract 必須是物件"):
		_check_fields(value, ["terms", "company_share", "signed_day", "promises"] as Array[String], "contract ")
		contract.terms = _terms(value)
		contract.company_share = _share(value, "company_share", contract.terms)
		contract.signed_day = _int(value, "signed_day", state.prep_day, state.prep_day)
		contract.promises = _texts(value.get("promises"), "promises")
	return contract


## 必須是發布過的條款。
func _terms(record: Dictionary) -> String:
	var id: Variant = record.get("terms")
	return id if _check(id is String and _catalog.people.terms.has(id), "未知條款 %s" % _describe(id)) else ""


## 必須是這套條款可以選擇的分成。terms 為空字串時，任何一套發布過的條款都可以。
func _share(record: Dictionary, field: String, terms: String) -> int:
	var share: int = _int(record, field, 1, 100)
	_check(_catalog.people.terms.values().any(func(each: People.Terms) -> bool:
		return (terms.is_empty() or each.id == terms) and ContractRules.is_share(each, share)), "%s 不可為 %d" % [field, share])
	return share


## 每位新人都必須有一筆。
func _read_scouting(value: Variant, state: GameState) -> void:
	if not _check(value is Dictionary, "scouting 必須是物件"):
		return
	var ids: Array[String] = _catalog.artists.keys()
	_check_fields(value, ids, "scouting ")
	for id: String in _catalog.artists:
		var record: Variant = value.get(id)
		if _error or not _check(record is Dictionary, "scouting 的 %s 必須是物件" % id):
			return
		_check_fields(record, ["potential", "traits", "marks", "revealed", "visits", "facts", "relationship", "talks"] as Array[String], "scouting 的 %s" % id)
		var candidate: CandidateState = CandidateState.new()
		candidate.potential = _read_potential(record.get("potential"), id)
		_read_traits(record.get("traits"), candidate, id)
		for mark: String in _texts(record.get("marks"), "marks", CandidateState.MARK_IDS.values()):
			candidate.marks[CandidateState.MARK_IDS.find_key(mark)] = true
		for mark: CandidateState.Mark in candidate.marks:
			_check(not CandidateState.REQUIRES.has(mark) or candidate.has(CandidateState.REQUIRES[mark]),
				"%s 的 %s 缺少先前的步驟" % [id, CandidateState.MARK_IDS[mark]])
		for ability: String in _texts(record.get("revealed"), "revealed", Abilities.IDS):
			candidate.revealed[ability] = true
		candidate.visits = _days(record.get("visits"), id, state.prep_day)
		for fact: String in _texts(record.get("facts"), "facts"):
			candidate.facts[fact] = true
		_read_relationship(record.get("relationship"), candidate.relationship, id)
		_read_talks(record.get("talks"), candidate, id, state.prep_day)
		state.candidates[id] = candidate


## 一律使用存檔記錄的數值，不重新產生，也不與目前的範圍比較，因此日後調整產生規則不會改變既有的人物。
func _read_potential(value: Variant, id: String) -> Potential:
	var potential: Potential = Potential.new()
	if not _check(value is Dictionary and value.get("start") is Dictionary and value.get("caps") is Dictionary, "%s 的 potential 不正確" % id):
		return potential
	_check_fields(value, ["generation", "aptitude", "start", "caps"] as Array[String], "%s 的 potential " % id)
	_check_fields(value["start"], Abilities.IDS, "%s 的 start " % id)
	_check_fields(value["caps"], Abilities.IDS, "%s 的 caps " % id)
	potential.generation = _int(value, "generation", Potential.FROM_OLD_SAVE, _catalog.abilities.generation)
	if _check(value.get("aptitude") is String and _catalog.abilities.aptitude(value["aptitude"]) != null, "%s 的資質 %s 不存在" % [id, _describe(value.get("aptitude"))]):
		potential.aptitude = value["aptitude"]
	for ability: String in Abilities.IDS:
		potential.caps[ability] = _int(value["caps"], ability, 0, Abilities.MAXIMUM)
		potential.start[ability] = _int(value["start"], ability, 0, potential.caps[ability])
	return potential


## 一律使用存檔記錄的天賦，不重新產生，也不與人物資料的核心天賦比較，因此日後調整天賦不會改變既有的人物。
func _read_traits(value: Variant, candidate: CandidateState, id: String) -> void:
	candidate.traits = TraitSet.new()
	if not _check(value is Dictionary, "%s 的 traits 必須是物件" % id):
		return
	_check_fields(value, ["generation", "cores", "positives", "negative", "known", "progress"] as Array[String], "%s 的 traits " % id)
	candidate.traits.generation = _int(value, "generation", TraitSet.FROM_OLD_SAVE, _catalog.traits.generation)
	candidate.traits.cores = _texts(value.get("cores"), "cores", _traits_of(Traits.Kind.CORE))
	candidate.traits.positives = _texts(value.get("positives"), "positives", _traits_of(Traits.Kind.POSITIVE))
	_check(candidate.traits.cores.size() == TraitSet.CORES and candidate.traits.positives.size() == TraitSet.POSITIVES, "%s 的天賦數量不正確" % id)
	if _check(value.get("negative") is String and value["negative"] in _traits_of(Traits.Kind.NEGATIVE), "%s 的負面特質 %s 不存在" % [id, _describe(value.get("negative"))]):
		candidate.traits.negative = value["negative"]
	for known: String in _texts(value.get("known"), "known", candidate.traits.ids()):
		candidate.known_traits[known] = true
	if _check(value.get("progress") is Dictionary, "%s 的 progress 必須是物件" % id):
		for hidden: Variant in value["progress"]:
			if _error or not _check(hidden is String and hidden in candidate.traits.ids() and not candidate.known_traits.has(hidden), "%s 的 progress 有不正確的天賦 %s" % [id, _describe(hidden)]):
				return
			candidate.trait_progress[hidden] = _int(value["progress"], hidden, 1, MAX_INT)


func _traits_of(kind: Traits.Kind) -> Array[String]:
	var result: Array[String] = []
	for item: Traits.Trait in _catalog.traits.all.values():
		if item.kind == kind:
			result.append(item.id)
	return result


## 數值由起點與事件推導，每一步都必須在範圍內。
## 不檢查做法與情報是否仍存在，因此調整人格資料不會讓舊存檔失效。
func _read_relationship(value: Variant, relationship: RelationshipState, id: String) -> void:
	if not _check(value is Dictionary, "%s 的 relationship 必須是物件" % id):
		return
	_check_fields(value, ["start", "events"] as Array[String], "%s 的 relationship " % id)
	if not _check(value.get("start") is Dictionary and value.get("events") is Array, "%s 的 start 或 events 不正確" % id):
		return
	_check_fields(value["start"], People.AXES, "%s 的 start " % id)
	var values: Dictionary[String, int] = {}
	for axis: String in People.AXES:
		relationship.start[axis] = _int(value["start"], axis, 0, People.AXIS_MAX)
		values[axis] = relationship.start[axis]
	for record: Variant in value["events"]:
		if _error or not _check(record is Dictionary, "%s 的事件必須是物件" % id):
			return
		_check_fields(record, ["source", "approach", "change", "setback"] as Array[String], "%s 的事件" % id)
		if not _check(record.get("source") is String and record["source"] and record.get("approach") is String and record["approach"]
				and record.get("change") is Dictionary and record.get("setback") is bool, "%s 的事件內容不正確" % id):
			return
		if not _check(not relationship.has_event(record["source"]), "%s 的事件重複 %s" % [id, record["source"]]):
			return
		var event: RelationshipState.Event = RelationshipState.Event.new()
		event.source = record["source"]
		event.approach = record["approach"]
		event.is_setback = record["setback"]
		for axis: Variant in record["change"]:
			if not _check(axis is String and axis in People.AXES, "%s 的事件有未知數值" % id):
				return
			event.change[axis] = _int(record["change"], axis, -People.AXIS_MAX, People.AXIS_MAX)
			values[axis] += event.change[axis]
			_check(values[axis] >= 0 and values[axis] <= People.AXIS_MAX, "%s 的 %s 超出範圍" % [id, axis])
		relationship.events.append(event)


## 依發生順序逐步核對：先開價才有後續，破裂或結束之後必須重新接觸，沒有提案的步驟不可有要求的分成。
func _read_talks(value: Variant, candidate: CandidateState, id: String, today: int) -> void:
	if not _check(value is Dictionary, "%s 的 talks 必須是物件" % id):
		return
	_check_fields(value, ["terms", "basis", "moves"] as Array[String], "%s 的 talks " % id)
	if not _check(value.get("moves") is Array, "%s 的 moves 必須是清單" % id):
		return
	var talks: ContractTalks = candidate.talks
	if not (value["moves"] as Array).is_empty():
		talks.terms = _terms(value)
	else:
		_check(value.get("terms") is String and value["terms"] == "", "%s 還沒談過，不可有條款" % id)
	# 舊條款談完的那幾輪留在紀錄裡，只有最後一輪屬於目前的條款。
	var latest: int = (value["moves"] as Array).rfind_custom(func(record: Variant) -> bool: return record is Dictionary and record.get("kind") is String and record["kind"] == ContractTalks.KIND_IDS[ContractTalks.Kind.OPENED])
	for record: Variant in value["moves"]:
		var terms: String = talks.terms if talks.moves.size() >= latest else ""
		if _error or not _check(record is Dictionary, "%s 的談判紀錄必須是物件" % id):
			return
		_check_fields(record, ["day", "kind", "asked", "offer"] as Array[String], "%s 的談判紀錄" % id)
		var kind: ContractTalks.Kind = _id(record, "kind", ContractTalks.KIND_IDS)
		var asked: int = _share(record, "asked", terms) if kind in ContractTalks.REPLIES else _int(record, "asked", 0, 0)
		var day: int = _int(record, "day", talks.moves[-1].day if talks.is_started() else 1, today)
		var offer: int = _share(record, "offer", terms)
		if _error:
			return
		var starts: bool = kind in [ContractTalks.Kind.OPENED, ContractTalks.Kind.REOPENED]
		_check(talks.is_open() or starts, "%s 的談判沒有開始就有 %s" % [id, record["kind"]])
		_check(kind != ContractTalks.Kind.REOPENED or talks.is_closed(), "%s 的談判沒有中斷就重新接觸" % id)
		_check(offer == asked or not kind in [ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.CONCEDED], "%s 同意的分成與要求不同" % id)
		_check(not kind in [ContractTalks.Kind.LOWERED, ContractTalks.Kind.CONCEDED] or offer < talks.offer(), "%s 降低後的條件沒有變低" % id)
		_check(not kind in [ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.ASKED_WHY, ContractTalks.Kind.COUNTERED] or (offer > talks.offer() and offer <= asked), "%s 的 %s 不在原條件與要求之間" % [id, record["kind"]])
		_check(not kind in KEEPS_OFFER or offer == talks.offer(), "%s 的 %s 不可改變條件" % [id, record["kind"]])
		talks.moves.append(ContractTalks.Move.new(day, kind, offer, asked))
	talks.basis = _share(value, "basis", talks.terms) if talks.is_started() else _int(value, "basis", 0, 0)
	_check(not talks.is_started() or candidate.has(CandidateState.Mark.AUDITIONED), "%s 還沒試演就談了合約" % id)


func _read_rival(value: Variant, state: GameState) -> void:
	if not _check(value is String, "rival_id 必須是文字"):
		return
	state.rival_id = value
	var expected: String = GameSession.new(_catalog, state, null).other_artist(state.artist.id) if state.artist else ""
	_check(state.rival_id == expected, "rival_id 應為 %s，實際 %s" % [expected, state.rival_id])


## 只檢查形狀。劇情改寫後可能不再有某個節點，這不應該讓玩家的存檔失效。
func _read_story(value: Variant, state: GameState) -> void:
	if not _check(value is Dictionary, "story 必須是物件"):
		return
	_check_fields(value, ["read", "choices", "skipped"] as Array[String], "story ")
	if not _check(value.get("read") is Dictionary, "read 必須是物件"):
		return
	for id: String in value["read"]:
		if not _check(not id.is_empty(), "read 的節點不可為空"):
			return
		state.story.read[id] = _int(value["read"], id, 1, state.prep_day)
	for id: String in _texts(value.get("skipped"), "skipped"):
		state.story.skipped[id] = true
	if not _check(value.get("choices") is Dictionary, "choices 必須是物件"):
		return
	var choices: Dictionary = value["choices"]
	for id: String in choices:
		if not _check(id and choices[id] is String and choices[id], "choices 的 %s 不正確" % id):
			return
		state.story.choices[id] = choices[id]


## 拜訪日期必須由早到晚，且不晚於今天。
func _days(value: Variant, id: String, today: int) -> Array[int]:
	var result: Array[int] = []
	if not _check(value is Array, "%s 的 visits 必須是清單" % id):
		return result
	for day: Variant in value:
		if not _check(_is_int(day, result[-1] + 1 if not result.is_empty() else 1, today), "%s 的 visits 有不正確的日期" % id):
			return result
		result.append(int(day))
	return result


## 讀取不重複的文字清單。allowed 不為空時，只接受其中的內容。
func _texts(value: Variant, field: String, allowed: Array = []) -> Array[String]:
	var result: Array[String] = []
	if not _check(value is Array, "%s 必須是清單" % field):
		return result
	for item: Variant in value:
		if not _check(item is String and item, "%s 只能包含文字" % field) \
				or not _check(not item in result, "%s 重複 %s" % [field, item]) \
				or not _check(allowed.is_empty() or item in allowed, "%s 有未知內容 %s" % [field, item]):
			return result
		result.append(item)
	return result


func _read_plan(value: Variant, state: GameState) -> void:
	state.plan = WeekPlan.new(state.week)
	if not _check(value is Dictionary, "plan 必須是物件"):
		return
	for key: Variant in value:
		# 過長的數字會讓引擎報錯，因此先看長度。
		var slot: int = str(key).to_int() if str(key).length() <= 2 else LedgerEntry.NO_SLOT
		var action_id: Variant = value[key]
		if not _check(str(slot) == key and WeekPlan.has_slot(slot), "plan 的格子 %s 不正確" % key) \
				or not _check(action_id is String, "plan 第 %s 格必須是文字" % key) \
				or not _check(_catalog.actions.has(action_id), "未知行程 %s" % action_id):
			return
		state.plan.slots[slot] = action_id


## 依固定順序核對每一筆，因此重複、缺漏與順序錯誤都會被發現。
## 同時從開局狀態逐筆推算，最後必須等於存檔記錄的現金、能力、疲勞與負債週數。
func _read_ledger(value: Variant, state: GameState) -> void:
	if not _check(value is Array, "ledger 必須是清單") or _error:
		return
	var records: Array = value
	var settled: int = state.week if state.phase in [GameState.Phase.REPORT, GameState.Phase.FINISHED] else state.week - 1
	if not _check(records.size() == settled * ENTRIES_PER_WEEK,
			"帳本應有 %d 筆，實際 %d 筆" % [settled * ENTRIES_PER_WEEK, records.size()]):
		return
	if state.artist == null:
		_check(state.phase == GameState.Phase.SCOUTING, "roster 沒有藝人，但遊戲已開始")
		_check(state.cash == _catalog.starting_cash and state.debt_weeks == 0, "探索階段的現金與 debt_weeks 必須是開局狀態")
		return

	var expected: GameState = GameState.new()
	expected.cash = _catalog.starting_cash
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
		if week < settled and expected.debt_weeks > _catalog.debt_grace_weeks:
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


func _check_phase(state: GameState) -> void:
	var session: GameSession = GameSession.new(_catalog, state, null)
	match state.phase:
		GameState.Phase.SCOUTING:
			_check(state.artist == null and state.week == 1 and state.plan.slots.is_empty(), "探索階段不可有藝人、行程或進度")
		GameState.Phase.PLANNING:
			_check(not session.is_bankrupt(), "已破產的遊戲不可繼續排程")
			_check(session.check_plan(state.plan) == GameSession.Outcome.OK, "plan 違反排程限制")
		_:
			if state.phase == GameState.Phase.FINISHED:
				_check(state.week == _catalog.final_week or session.is_bankrupt(), "尚未達到結束條件")
			for entry: LedgerEntry in state.ledger[state.week]:
				if entry.slot != LedgerEntry.NO_SLOT:
					_check(state.plan.action_at(entry.slot) == entry.planned_id, "plan 與已執行的帳本不同")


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
