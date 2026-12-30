class_name SaveCodec
extends RefCounted
## 在遊戲狀態與存檔內容之間轉換。格式見 docs/SAVE_FORMAT.md。歷史帳本的讀取與稽核在 LedgerAudit。
## 改動任何欄位都必須提高 SaveMigrations.CURRENT_SCHEMA 並加入遷移步驟。

## JSON 數字能精確表示的最大整數。
const MAX_INT: int = SaveEnvelope.MAX_INT
## 行程 ID 的長度上限。目前最長的不到 20 個字元，這裡只擋掉明顯不是 ID 的內容。
const MAX_ACTION_ID: int = 64

## 存檔使用固定的文字代號，因此 enum 可以重新排序。
const PHASES: Dictionary[GameState.Phase, String] = {
	GameState.Phase.SCOUTING: "scouting",
	GameState.Phase.PLANNING: "planning",
	GameState.Phase.REPORT: "report",
	GameState.Phase.FINISHED: "finished",
}
const BODY_FIELDS: Array[String] = [
	"catalog", "game_version", "saved_at", "seed", "rng_state", "frame",
	"week", "phase", "cash", "debt_weeks", "roster", "plan", "ledger",
	"rival_id", "scouting", "story", "prep_day",
]
const FRAME_FIELDS: Array[String] = ["starting_cash", "final_week", "debt_grace_weeks"]
## 這些步驟之後，對方同意的條件不變。
const KEEPS_OFFER: Array[ContractTalks.Kind] = [
	ContractTalks.Kind.HEARD, ContractTalks.Kind.HELD, ContractTalks.Kind.STRAINED, ContractTalks.Kind.BROKE, ContractTalks.Kind.ENDED, ContractTalks.Kind.REOPENED,
]

var _catalog: Catalog
## 第一個錯誤。之後的檢查結果不可靠，因此只回報一個。
var _error: String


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
		"frame": {"starting_cash": state.frame.starting_cash, "final_week": state.frame.final_week, "debt_grace_weeks": state.frame.debt_grace_weeks},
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
		"reason": LedgerAudit.REASONS[entry.reason],
		"planned_id": entry.planned_id,
		"action_id": entry.action_id,
		"income": entry.income,
		"artist_income": entry.artist_income,
		"expense": entry.expense,
		"cash_after": entry.cash_after,
		"stat": entry.stat,
		"ability_before": entry.ability_before,
		"ability_after": entry.ability_after,
		"formula": LedgerAudit.FORMULAS[entry.formula],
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
	state.frame = _read_frame(body.get("frame"))
	state.week = _int(body, "week", 1, state.frame.final_week)
	state.prep_day = _int(body, "prep_day", 1, MAX_INT)
	state.cash = _int(body, "cash", -MAX_INT, MAX_INT)
	state.debt_weeks = _int(body, "debt_weeks", 0, MAX_INT)
	state.phase = _id(body, "phase", PHASES)
	_read_scouting(body.get("scouting"), state)
	_read_roster(body.get("roster"), state)
	_read_plan(body.get("plan"), state)
	# 前面已經有錯誤時，帳本推算所依據的狀態不可靠，因此不讀取。
	if not _error:
		_error = LedgerAudit.read(body.get("ledger"), state, _catalog)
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


## 這一局的前提。範圍是 GameFrame 的固定常數，不與目前的遊戲資料比較。
## 讀不出來時回傳最小的前提，讓後面的讀取可以繼續；第一個錯誤已經記下，結果不會被採用。
func _read_frame(value: Variant) -> GameFrame:
	if not _check(value is Dictionary, "frame 必須是物件"):
		return GameFrame.new(0, 1, 0)
	_check_fields(value, FRAME_FIELDS, "frame ")
	return GameFrame.new(
		_int(value, "starting_cash", 0, GameFrame.MAX_STARTING_CASH),
		_int(value, "final_week", 1, GameFrame.MAX_WEEKS),
		_int(value, "debt_grace_weeks", 0, GameFrame.MAX_WEEKS))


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
				or not _check(action_id is String and not action_id.is_empty() and action_id.length() <= MAX_ACTION_ID, "plan 第 %s 格必須是行程的 ID" % key):
			return
		# 不檢查行程是否還存在：還沒執行的行程保留原本的文字，由 GameSession.plan_problems 標示，玩家修正後才能結算。
		# 已經執行的行程在帳本裡，帳本的 ID 仍然必須存在，見 LedgerAudit。
		state.plan.slots[slot] = action_id


func _check_phase(state: GameState) -> void:
	var session: GameSession = GameSession.new(_catalog, state, null)
	match state.phase:
		GameState.Phase.SCOUTING:
			_check(state.artist == null and state.week == 1 and state.plan.slots.is_empty(), "探索階段不可有藝人、行程或進度")
		GameState.Phase.PLANNING:
			_check(not session.is_bankrupt(), "已破產的遊戲不可繼續排程")
			# 行程不符合目前的排程限制（上限調低、課程關閉、行程移除）不是存檔的錯誤，照常讀取。
		_:
			if state.phase == GameState.Phase.FINISHED:
				_check(state.week == state.frame.final_week or session.is_bankrupt(), "尚未達到結束條件")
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
