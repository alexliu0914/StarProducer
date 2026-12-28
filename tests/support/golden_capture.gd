class_name GoldenCapture
extends RefCounted
## 把遊戲目前的內容寫成與類別結構無關的值，供對照基準比較。
##
## 這是日後重構時對照工具中唯一可以跟著修改的檔案，修改時輸出必須完全不變，審查時集中檢查。
## 只能直接讀出既有的值，不可計算、修正或略過任何內容，也不可呼叫 SaveCodec 的欄位轉換。

## 帳本每一筆的欄位，依序輸出。
const COLUMNS: Array[String] = [
	"week", "slot", "reason", "planned_id", "action_id", "income", "artist_income", "expense", "cash_after", "stat", "ability_before", "ability_after",
	"formula", "gain", "stage", "effect", "condition", "crossed", "rest", "fatigue_before", "fatigue_after",
]
## 每次比較之後的幾個亂數。
const ROLLS: int = 8


## 全部內容。帳本只記每一週的指紋，逐欄內容在當週的週報與存檔的預期結果中。
static func full(session: GameSession) -> Dictionary:
	var state: GameState = session.state
	var people: Dictionary = {}
	for id: String in session.catalog.artists:
		people[id] = person(session, id)
	var ledger: Dictionary = {}
	for week: int in state.ledger:
		ledger[str(week)] = Golden.sha256(JSON.stringify(rows(state.ledger[week])).to_utf8_buffer())
	var result: Dictionary = brief(session)
	result.merge({
		"prep_day": state.prep_day,
		"people": people,
		"ledger": ledger,
		"story": {"read": state.story.read.duplicate(), "choices": state.story.choices.duplicate(), "skipped": state.story.skipped.keys()},
	})
	return result


## 每週都會改變的內容，加上每一位人物、帳本與劇情各自的指紋。
## 完整內容在簽約當下與存檔的預期結果都有，因此這裡只需要知道是哪一部分不同。
static func outline(session: GameSession) -> Dictionary:
	var everything: Dictionary = full(session)
	var result: Dictionary = brief(session)
	result["prep_day"] = everything["prep_day"]
	result["ledger"] = everything["ledger"]
	result["story_sha256"] = _digest(everything["story"])
	result["people_sha256"] = {}
	for id: String in everything["people"]:
		result["people_sha256"][id] = _digest(everything["people"][id])
	return result


static func _digest(value: Variant) -> String:
	return Golden.sha256(JSON.stringify(Golden.normalized(value), "", true).to_utf8_buffer())


## 每週都會改變的內容。
static func brief(session: GameSession) -> Dictionary:
	var state: GameState = session.state
	return {
		"phase": GameState.Phase.find_key(state.phase),
		"week": state.week,
		"cash": StateAccess.cash(state),
		"debt_weeks": StateAccess.debt_weeks(state),
		"bankrupt": session.is_bankrupt(),
		"signed": signed(session),
		"plan": _plan(state.plan),
		"random": random(session.rng),
	}


## 種子、狀態，以及接下來的結果。在副本上抽取，不影響遊戲。
static func random(rng: SeededRng) -> Dictionary:
	var saved: Dictionary[String, String] = rng.to_save()
	var copy: SeededRng = SeededRng.from_save(saved)
	return {"seed": saved["seed"], "state": saved["rng_state"], "next": range(ROLLS).map(func(_index: int) -> int: return copy.roll(1, 1000000))}


## 旗下的藝人，還沒簽約時為 null。
static func signed(session: GameSession) -> Variant:
	var artist: ArtistState = StateAccess.artist(session.state)
	if artist == null:
		return null
	var known: CandidateState = session.state.candidates[artist.id]
	return {
		"id": artist.id,
		"abilities": artist.abilities.duplicate(),
		"rests": artist.rests.duplicate(),
		"fatigue": artist.fatigue,
		"loyalty": artist.loyalty,
		"contract": {"terms": artist.contract.terms, "company_share": artist.contract.company_share, "signed_day": artist.contract.signed_day, "promises": artist.contract.promises.duplicate()},
		"known_traits": known.known_traits.keys(),
		"trait_progress": known.trait_progress.duplicate(),
	}


## 一位人物的先天條件與玩家的了解，包含對手。
static func person(session: GameSession, id: String) -> Dictionary:
	var known: CandidateState = session.state.candidates[id]
	var potential: Potential = StateAccess.potential(session.state, id)
	var traits: TraitSet = StateAccess.traits(session.state, id)
	return {
		"signed": session.is_signed(id),
		"rival": session.is_rival(id),
		"shown_abilities": session.known_abilities(id),
		# 由紀錄推算的每人查詢。別人的紀錄混進來時，只看原始紀錄不會發現。
		"queries": {
			"days_since_visit": session.days_since_visit(id), "contract_score": session.contract_score(id), "share_ceiling": session.share_ceiling(id), "counters_left": session.counters_left(id),
			"can_sign": session.can_sign(id), "is_refused": session.is_refused(id), "can_start_over": session.can_start_over(id), "is_negotiating": session.is_negotiating(id),
			"has_explained_plan": session.has_explained_plan(id), "unknown_traits": session.unknown_trait_count(id), "promises": session.promises_to(id), "terms": session.terms_of(id).id,
			"latest_gains": session.latest_gains(id),
		},
		"potential": {"generation": potential.generation, "aptitude": potential.aptitude, "start": potential.start.duplicate(), "caps": potential.caps.duplicate()},
		"traits": {"generation": traits.generation, "cores": traits.cores.duplicate(), "positives": traits.positives.duplicate(), "negative": traits.negative},
		"known_traits": known.known_traits.keys(),
		"trait_progress": known.trait_progress.duplicate(),
		"marks": known.marks.keys().map(func(mark: CandidateState.Mark) -> String: return CandidateState.Mark.find_key(mark)),
		"revealed": known.revealed.keys(),
		"visits": known.visits.duplicate(),
		"facts": known.facts.keys(),
		"relationship": {
			"start": known.relationship.start.duplicate(),
			"events": known.relationship.events.map(func(event: RelationshipState.Event) -> Array: return [event.source, event.approach, event.is_setback, event.change.duplicate()]),
		},
		"talks": {
			"terms": known.talks.terms,
			"basis": known.talks.basis,
			"moves": known.talks.moves.map(func(move: ContractTalks.Move) -> Array: return [move.day, ContractTalks.Kind.find_key(move.kind), move.asked, move.offer]),
		},
	}


## 每一筆一行，依 COLUMNS 的順序以 | 分隔。
static func rows(entries: Array) -> Array:
	return entries.map(func(entry: LedgerEntry) -> String:
		return "|".join(COLUMNS.map(func(column: String) -> String:
			match column:
				"reason":
					return LedgerEntry.Reason.find_key(entry.reason)
				"formula":
					return LedgerEntry.Formula.find_key(entry.formula)
				"crossed":
					return " ".join(entry.crossed.map(func(stage: Vector2i) -> String: return "%d:%d" % [stage.x, stage.y]))
			return str(entry.get(column)))))


## 週報的彙總與每一筆帳本。沒有週報時為 null。
static func report(source: WeekReport) -> Variant:
	if source == null:
		return null
	return {
		"week": source.week, "cash_start": source.cash_start, "cash_end": source.cash_end, "income": source.income, "action_cost": source.action_cost, "rent": source.rent,
		"ability_gains": source.ability_gains.duplicate(),
		"interrupted": source.interrupted.map(func(entry: LedgerEntry) -> Array: return [entry.slot, LedgerEntry.Reason.find_key(entry.reason)]),
		"entries": rows(source.entries),
	}


static func offers(found: Array[CourseOffer]) -> Array:
	return found.map(func(offer: CourseOffer) -> String:
		return "|".join([offer.course.id, LedgerEntry.Reason.find_key(offer.reason), str(offer.value), str(offer.gain), str(offer.is_partial), str(offer.is_slowed), str(offer.is_tired), str(offer.taken), str(offer.weekly_limit), offer.explain()]))


static func _plan(plan: WeekPlan) -> Dictionary:
	var result: Dictionary = {}
	for slot: int in plan.slots:
		result[str(slot)] = plan.slots[slot]
	return result
