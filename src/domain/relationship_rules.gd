class_name RelationshipRules
extends RefCounted
## 關係變化與合約評價的純規則。全部使用整數，各平台結果相同。


static func begin(person: People.Person) -> RelationshipState:
	var state: RelationshipState = RelationshipState.new()
	state.start = person.initial.duplicate()
	return state


## 對這位新人使用一種做法。同一個來源只計算一次，重讀劇情或讀檔都不會重複得到效果。
static func act(people: People, artist_id: String, state: RelationshipState, approach: String, source: String) -> void:
	if state.has_event(source):
		return
	var event: RelationshipState.Event = RelationshipState.Event.new()
	event.source = source
	event.approach = approach
	var past: History = history(people, state)
	var repairing: bool = past.has_setback and people.has_tag(approach, People.REPAIR)
	var repeated: int = past.repairs if repairing else state.count(approach)
	var percent: int = people.repeat_percent[mini(repeated, people.repeat_percent.size() - 1)]
	var reaction: People.Reaction = _reaction(people, artist_id, state, approach, past)
	event.is_setback = reaction.change.get("trust", 0) <= -people.setback_trust
	for axis: String in reaction.change:
		var change: int = reaction.change[axis]
		var before: int = state.value(axis)
		if _is_gain(axis, change):
			# 重複同一招會越來越沒用，但造成的傷害不會打折。
			@warning_ignore("integer_division")
			var gain: int = absi(change) * percent / 100
			if repairing:
				@warning_ignore("integer_division")
				gain = mini(gain, past.losses.get(axis, 0) * people.repair_percent / 100)
			else:
				# 失望還沒修復時，以沒有受傷的數值計算，否則受傷反而更容易加分。
				var room: int = before if axis == People.WARINESS else People.AXIS_MAX - before
				gain = _taper(gain, maxi(0, room - past.losses.get(axis, 0)), people.taper_room)
			change = gain * signi(change)
		change = clampi(before + change, 0, People.AXIS_MAX) - before
		if change != 0:
			event.change[axis] = change
	state.events.append(event)


## 重新拿出誠意，也算為先前的失望道過歉。能不能使用由 GameSession.can_start_over 決定：
## 只有暫時拒絕時、每天一次，因此最多只會回到最低的分成門檻附近，不能用來刷分。
static func start_over(people: People, state: RelationshipState, source: String) -> void:
	var event: RelationshipState.Event = RelationshipState.Event.new()
	event.source = source
	event.approach = People.START_OVER
	for axis: String in people.start_over:
		var before: int = state.value(axis)
		var change: int = clampi(before + people.start_over[axis], 0, People.AXIS_MAX) - before
		if change != 0:
			event.change[axis] = change
	state.events.append(event)


## 越接近頂點越難再進步，離頂點還有距離時至少為 1。
static func _taper(gain: int, room: int, taper_room: int) -> int:
	@warning_ignore("integer_division")
	return (gain * mini(room, taper_room) + taper_room - 1) / taper_room


static func _is_gain(axis: String, change: int) -> bool:
	return change < 0 if axis == People.WARINESS else change > 0


## 合約評價，0 到 100。加權後無條件捨去小數。
static func score(people: People, state: RelationshipState) -> int:
	var total: int = 0
	for axis: String in People.AXES:
		var value: int = state.value(axis)
		total += people.weights[axis] * (People.AXIS_MAX - value if axis == People.WARINESS else value)
	@warning_ignore("integer_division")
	return total / 100


## 這個評價願意接受的公司分成上限。People.REFUSED 代表暫時拒絕。
static func share_ceiling(terms: People.Terms, contract_score: int) -> int:
	for band: People.Band in terms.bands:
		if contract_score >= band.score:
			return band.company_share
	return People.REFUSED


## 失望與修復的經過，由事件依序推導。
class History extends RefCounted:
	## 讓對方失望之後，還沒有道歉。
	var has_setback: bool = false
	## 真正修復過失望的次數。沒做錯事時的道歉不算。
	var repairs: int = 0
	## 上次修復之後，讓人失望的事造成的各項損失。
	var losses: Dictionary[String, int] = {}

	func is_repaired() -> bool:
		return repairs > 0 and not has_setback


static func history(people: People, state: RelationshipState) -> History:
	var result: History = History.new()
	for event: RelationshipState.Event in state.events:
		if event.approach == People.START_OVER or people.has_tag(event.approach, People.REPAIR):
			if result.has_setback:
				result.repairs += 1
				result.has_setback = false
				result.losses.clear()
			continue
		if not event.is_setback:
			continue
		result.has_setback = true
		for axis: String in event.change:
			result.losses[axis] = result.losses.get(axis, 0) + absi(event.change[axis])
	return result


static func _reaction(people: People, artist_id: String, state: RelationshipState, approach: String, past: History) -> People.Reaction:
	for reaction: People.Reaction in people.persons[artist_id].reactions[approach]:
		if reaction.after.all(state.did) and (not reaction.setback or past.has_setback):
			return reaction
	# PeopleValidator 保證最後一種反應沒有條件。
	return People.Reaction.new()
