class_name GoldenScript
extends RefCounted
## 對照基準使用的固定操作。只經由 GameSession 與 StoryPlayer 的公開指令推進，不直接修改狀態，也不使用亂數。
## 每一步都記下指令的結果與推進之後的內容。凍結之後不可修改，否則與預期結果的操作不同。

## 不含主能力的基礎課程，依序輪流。
const BASICS: Dictionary[String, Array] = {
	"mu": ["vocal", "idea_sparks", "drama", "rhythm_basics", "posture", "speech_basics"],
	"yuan": ["drama", "speech_basics", "vocal", "posture", "rhythm_basics", "idea_sparks"],
}
const ADVANCED: Dictionary[String, String] = {"mu": "pop_singing", "yuan": "scene_acting"}
const SHIFTS: Array[int] = [0, 3, 6, 9, 12, 15]
const PLANS: Array[String] = ["steady", "varied", "spend"]
## 坐上談判桌之後依序調整的分成。兩位不同，才會遇到不同的回應。
const RAISES: Dictionary[String, Array] = {"mu": [5, 5, -5], "yuan": [10, 15, -5]}
## 走不到談判桌時，最多再相處幾天。
const MAX_DAYS: int = 30

var session: GameSession
var story: Story
## 依序執行過的每一步。
var steps: Array = []
## 記下簽約當下的全部內容，以及課程查詢的結果。其他時候只記指紋，檔案才不會太大。
var is_detailed: bool = false
## 上一步之後發出的訊號，以及發出當時的內容。自動存檔依賴這個順序。
var _signals: Array = []


func _init(game: GameSession, content: Story) -> void:
	session = game
	story = content
	session.progressed.connect(_heard.bind("progressed"))
	session.explored.connect(_heard.bind("explored"))


func _heard(name: String) -> void:
	var artist: ArtistState = StateAccess.artist(session.state)
	_signals.append("%s %s %s 第 %d 週 第 %d 天 行程 %d 格" % [name, GameState.Phase.find_key(session.state.phase), artist.id if artist else "-", session.state.week, session.state.prep_day, session.state.plan.slots.size()])


func _take_signals() -> Array:
	var result: Array = _signals
	_signals = []
	return result


## 某一週的固定行程，格子對應動作。
static func plan_for(style: String, week: int, id: String) -> Dictionary[int, String]:
	var plan: Dictionary[int, String] = {}
	var basics: Array = BASICS[id]
	match style:
		"steady":
			# 標準攻略：六份打工、兩堂主課、兩格排練。
			for slot: int in SHIFTS:
				plan[slot] = "shift"
			for slot: int in [1, 4]:
				plan[slot] = basics[0]
			for slot: int in [7, 10]:
				plan[slot] = "rehearse"
		"varied":
			match week % 4:
				1:
					# 同一項能力排五堂，第四堂起超額。另有還不能上的高階課程與六項基礎課程。
					for slot: int in SHIFTS:
						plan[slot] = "shift"
					for slot: int in [1, 4, 7, 10, 13]:
						plan[slot] = basics[0]
					plan[2] = "vocal_master"
					plan[16] = basics[1]
					plan[18] = basics[2]
				2:
					# 沒有休息，後半週因疲勞停課。
					for slot: int in WeekPlan.SLOT_COUNT:
						plan[slot] = "shift" if slot in SHIFTS else basics[slot % 6]
				3:
					for slot: int in [0, 6, 12]:
						plan[slot] = "shift"
					for slot: int in [2, 8, 14]:
						plan[slot] = ADVANCED[id]
					for slot: int in [4, 10, 16, 18]:
						plan[slot] = basics[(slot + 1) % 6]
				0:
					for slot: int in SHIFTS:
						plan[slot] = "shift"
					for index: int in 6:
						plan[index * 3 + 1] = basics[index]
		"spend":
			# 只花錢不工作，第三週以後沒錢停課、負債並破產。
			for slot: int in WeekPlan.SLOT_COUNT:
				if slot % 5 != 4:
					plan[slot] = basics[(slot + week) % 6]
		"rescue":
			for slot: int in SHIFTS:
				plan[slot] = "shift"
		"edge":
			# 沒有收入。江沐禾三週共 24 堂，第三週結束時現金剛好 0 元。許知遠 23 堂，第四週第一堂課剛好付得起。
			var lessons: int = 8 if week < 3 or id == "mu" else (7 if week == 3 else 2)
			for index: int in lessons:
				plan[[0, 3, 6, 9, 12, 15, 18, 20][index]] = basics[index % 6]
	return plan


## 照固定行程經營到結束，最多 weeks 週。keep_plan 為真時，第一週保留原本排好的行程，沒有排過則照樣填入。
func manage(style: String, keep_plan: bool = false, weeks: int = 99) -> void:
	for count: int in weeks:
		if session.state.phase == GameState.Phase.REPORT:
			_note("close_report", session.close_report())
		if session.state.phase != GameState.Phase.PLANNING:
			break
		if not keep_plan or count > 0 or session.state.plan.slots.is_empty():
			if style == "lavish":
				_arrange_lavishly()
			else:
				_arrange(plan_for(style, session.state.week, StateAccess.artist(session.state).id))
		run_week()


## 查詢與預覽之後執行目前的行程，再看完週報。
func run_week() -> void:
	var week: int = session.state.week
	var before: Dictionary = GoldenCapture.full(session)
	var expected: Variant = GoldenCapture.report(session.preview(session.state.plan))
	var step: Dictionary = {
		"do": "week", "week": week,
		"lessons": _pairs(session.weekly_lessons(session.state.plan)),
	}
	var offers: Array = GoldenCapture.offers(session.courses_at(session.state.plan, 14))
	if is_detailed:
		step["offers"] = offers
	for id: String in session.catalog.artists:
		session.known_abilities(id)
		session.known_traits(id)
		session.unknown_trait_count(id)
		story.has_news_tomorrow(session, id)
		story.impression_of(session, id)
	step["queries_changed"] = _changes(before, GoldenCapture.full(session))
	_take_signals()
	step["outcome"] = _outcome(session.commit_week(session.state.plan))
	step["signals"] = _take_signals()
	step["report"] = GoldenCapture.report(session.report(week))
	step["preview_differs"] = _changes(expected, step["report"])
	step["gains"] = {}
	for id: String in session.catalog.artists:
		step["gains"][id] = session.latest_gains(id)
	step["after"] = GoldenCapture.brief(session)
	step["reload_differs"] = _reload_differences()
	steps.append(step)
	_try_in_report()
	_note("close_report", session.close_report())


## 寫出再讀回之後，內容、亂數與接下來的結果有沒有任何不同。
func _reload_differences() -> PackedStringArray:
	var body: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 1, "0")))
	var loaded: GameSession = SaveCodec.decode(body, session.catalog).session
	if loaded == null:
		return ["讀不回來"]
	return _changes(GoldenCapture.full(session), GoldenCapture.full(loaded))


## 相同時不必逐項列出。型別化的內容經過 JSON 後才能與讀回的內容比較，因此不同時再確認一次。
static func _changes(before: Variant, after: Variant) -> PackedStringArray:
	return [] if before == after else Golden.differences(Golden.normalized(before), Golden.normalized(after))


func _arrange(plan: Dictionary[int, String]) -> void:
	var outcomes: Dictionary = {}
	for slot: int in WeekPlan.SLOT_COUNT:
		var outcome: String = _outcome(session.set_slot(slot, plan.get(slot, Catalog.REST)))
		outcomes[outcome] = outcomes.get(outcome, 0) + 1
	steps.append({"do": "plan", "outcomes": outcomes, "check": _outcome(session.check_plan(session.state.plan))})


## 每一格都排當時能上的最貴課程，沒有收入。價格相同時選還沒到 400、但最接近的能力，才會儘早解鎖高階課程。
## 花費快到第三週就可能破產，也會實際上到高階課程。
func _arrange_lavishly() -> void:
	var outcomes: Dictionary = {}
	for slot: int in WeekPlan.SLOT_COUNT:
		var best: CourseOffer = null
		for offer: CourseOffer in session.courses_at(session.state.plan, slot):
			if offer.can_join() and (best == null or _is_better(offer, best)):
				best = offer
		var outcome: String = _outcome(session.set_slot(slot, best.course.id if best else Catalog.REST))
		outcomes[outcome] = outcomes.get(outcome, 0) + 1
	steps.append({"do": "plan", "outcomes": outcomes, "check": _outcome(session.check_plan(session.state.plan)), "plan": GoldenCapture.brief(session)["plan"]})


static func _is_better(offer: CourseOffer, best: CourseOffer) -> bool:
	if offer.course.cost != best.course.cost:
		return offer.course.cost > best.course.cost
	return (offer.value if offer.value < 400 else -1) > (best.value if best.value < 400 else -1)


## 與這位相處到可以談合約，坐下來談，再以談到的條件簽約。
func court_and_sign(id: String) -> void:
	_try_early(id)
	court(id)
	negotiate(id)
	_reopen(id)
	seal(id)


## 還不能談合約時的指令，以及探索階段不能使用的指令。已經可以談的人只試後者。
func _try_early(id: String) -> void:
	_take_signals()
	var before: Dictionary = GoldenCapture.full(session)
	var outcomes: Dictionary = {
		"set_slot": _outcome(session.set_slot(0, "shift")), "commit_week": _outcome(session.commit_week(session.state.plan)), "close_report": _outcome(session.close_report()),
		"nobody": [_outcome(session.open_talks("nobody")), _outcome(session.sign_artist("nobody", 60)), _outcome(session.propose("nobody", 60, 0)), _outcome(session.end_talks("nobody"))],
		"can_sign": session.can_sign(id), "can_start_over": session.can_start_over(id), "is_refused": session.is_refused(id),
	}
	if not session.can_sign(id) or session.is_refused(id):
		outcomes["person"] = [_outcome(session.open_talks(id)), _outcome(session.sign_artist(id, 60)), _outcome(session.propose(id, 60, 0))]
	steps.append({"do": "try_early", "outcomes": outcomes, "signals": _take_signals(), "changed": _changes(before, GoldenCapture.full(session))})


## 兩位第一天都見面，之後連續幾天只找另一位，再回來找這位。隔幾天沒去、當天聊過沒有，都必須各自計算。
func alternate(id: String) -> void:
	var other: String = session.catalog.artists.keys().filter(func(person: String) -> bool: return person != id)[0]
	for day: Array in [[id, other], [other], [other], [], [other], [id], [id, other]]:
		for person: String in day:
			session.visit(person)
			for action: String in [Story.MEET] if not session.knows(person, StateAccess.MET) else [Story.TALK, Story.OBSERVE]:
				play(person, action)
		var people: Dictionary = {}
		for person: String in session.catalog.artists:
			people[person] = {"record": GoldenCapture.person(session, person), "news": story.has_news(session, person), "news_tomorrow": story.has_news_tomorrow(session, person), "impression": story.impression_of(session, person)}
		steps.append({"do": "day", "people": people, "read": session.state.story.read.keys().size(), "signals": _take_signals()})
		_note("end_day", session.end_day())


## 每天看完新的劇情、觀察並試演，直到願意坐下來談。
func court(id: String) -> void:
	for day: int in MAX_DAYS:
		session.visit(id)
		if not session.knows(id, StateAccess.MET):
			play(id, Story.MEET)
		elif story.has_news(session, id):
			play(id, Story.TALK)
		play(id, Story.OBSERVE)
		if session.knows(id, StateAccess.TALKED) and not session.can_sign(id):
			play(id, Story.AUDITION)
		if session.can_sign(id) and not session.is_refused(id):
			break
		_note("end_day", session.end_day())
	steps.append({"do": "court", "person": id, "day": session.state.prep_day})


## 坐下來、聽條件、提出兩次更高的分成，再讓一次。破裂或中斷時隔天重新接觸。
func negotiate(id: String) -> void:
	for attempt: int in 6:
		var opened: GameSession.Outcome = session.open_talks(id)
		_note("open_talks", opened)
		if opened == GameSession.Outcome.OK:
			break
		if opened == GameSession.Outcome.REFUSED:
			play(id, Story.REFUSE)
		_note("end_day", session.end_day())
		session.visit(id)
		if story.has_news(session, id):
			play(id, Story.TALK)
	session.hear_terms(id)
	for raise: int in RAISES[id]:
		_propose(id, raise)


## 談判破裂時隔天重新接觸，直接接受原本的條件。
func _reopen(id: String) -> void:
	for attempt: int in MAX_DAYS:
		if StateAccess.talks(session.state, id).is_open():
			return
		_note("end_day", session.end_day())
		session.visit(id)
		# 因為傷了感情而不願意談時，先重新拿出誠意。
		if session.is_refused(id):
			play(id, Story.TALK)
		_note("open_talks", session.open_talks(id))
		session.hear_terms(id)


func _propose(id: String, raise: int) -> void:
	var talks: ContractTalks = StateAccess.talks(session.state, id)
	_note("propose", session.propose(id, talks.offer() + raise, talks.moves.size()))


## 離譜的要求，直到談判破裂。
func quarrel(id: String) -> void:
	_note("open_talks", session.open_talks(id))
	session.hear_terms(id)
	for attempt: int in 4:
		var talks: ContractTalks = StateAccess.talks(session.state, id)
		if talks.is_closed():
			break
		_note("propose", session.propose(id, 85, talks.moves.size()))


## 以目前的條件簽約，再聽完簽約當晚的劇情，和旗下的藝人與對手各聊一次。
func seal(id: String) -> void:
	_take_signals()
	_note("sign", session.sign_artist(id, StateAccess.talks(session.state, id).offer()))
	steps.append({"do": "signed", "after": GoldenCapture.full(session) if is_detailed else GoldenCapture.outline(session)})
	play(id, Story.SIGNED)
	for person: String in session.catalog.artists:
		play(person, Story.TALK)
	steps.append({"do": "chat", "after": GoldenCapture.outline(session), "signals": _take_signals()})
	_try_invalid(id)


## 簽約之後不能再談判、簽約或拜訪任何人，包含談判還開著的對手。以對方目前的條件嘗試，才不會因為分成不對而被拒絕。
func _try_people() -> Dictionary:
	var result: Dictionary = {}
	for person: String in session.catalog.artists:
		var talks: ContractTalks = StateAccess.talks(session.state, person)
		var share: int = talks.offer() if talks.is_started() else 60
		session.visit(person)
		session.hear_terms(person)
		result[person] = [_outcome(session.open_talks(person)), _outcome(session.propose(person, share - ContractRules.STEP, talks.moves.size())), _outcome(session.end_talks(person)), _outcome(session.sign_artist(person, share))]
	return result


## 看週報時不能再次結算、改行程、換日或簽約。
func _try_in_report() -> void:
	var before: Dictionary = GoldenCapture.full(session)
	var plan: WeekPlan = session.state.plan.copy()
	var outcomes: Dictionary = {
		"commit_week": _outcome(session.commit_week(plan)), "check_plan": _outcome(session.check_plan(plan)), "set_slot": _outcome(session.set_slot(0, "rest")),
		"preview": session.preview(plan) == null, "offers": session.courses_at(plan, 0).size(), "end_day": _outcome(session.end_day()), "people": _try_people(),
	}
	steps.append({"do": "try_in_report", "outcomes": outcomes, "signals": _take_signals(), "changed": _changes(before, GoldenCapture.full(session))})


## 排程階段不合法的指令。每一種都必須拒絕，而且不改變任何內容。
func _try_invalid(id: String) -> void:
	var before: Dictionary = GoldenCapture.full(session)
	var plans: Dictionary[String, WeekPlan] = {"stale": WeekPlan.new(session.state.week + 1), "slot": WeekPlan.new(session.state.week), "unknown": WeekPlan.new(session.state.week),
		"event": WeekPlan.new(session.state.week), "seven_shifts": WeekPlan.new(session.state.week)}
	plans["slot"].slots[WeekPlan.SLOT_COUNT] = "shift"
	plans["unknown"].slots[0] = "nothing"
	plans["event"].slots[0] = "joint"
	for slot: int in 7:
		plans["seven_shifts"].slots[slot] = "shift"
	var outcomes: Dictionary = {}
	for name: String in plans:
		outcomes[name] = [_outcome(session.check_plan(plans[name])), _outcome(session.commit_week(plans[name])), session.preview(plans[name]) == null, session.courses_at(plans[name], 0).size(), session.weekly_lessons(plans[name]).size()]
	outcomes["set_slot"] = [_outcome(session.set_slot(-1, "shift")), _outcome(session.set_slot(0, "nothing")), _outcome(session.set_slot(0, "joint"))]
	outcomes["scouting"] = _try_people()
	outcomes["other"] = [_outcome(session.end_day()), _outcome(session.close_report())]
	steps.append({"do": "try_invalid", "outcomes": outcomes, "signals": _take_signals(), "changed": _changes(before, GoldenCapture.full(session))})


## 播放一種行動到結束，每次都選第一個可以選的選項。沒有場景時略過。
func play(id: String, action: String) -> void:
	var scene: Story.Scene = story.scene_for(session, id, action)
	if scene == null:
		return
	var player: StoryPlayer = StoryPlayer.new(story, session, scene)
	while player.step:
		if player.is_waiting_for_choice():
			player.choose(player.options()[0].id)
		else:
			player.advance()


## 每一種指令在目前階段的結果，以及執行之後有沒有改變任何內容。用來確認已經結束的遊戲。
func try_everything() -> void:
	var before: Dictionary = GoldenCapture.full(session)
	var outcomes: Dictionary = {
		"set_slot": _outcome(session.set_slot(0, "shift")),
		"check_plan": _outcome(session.check_plan(session.state.plan)),
		"commit_week": _outcome(session.commit_week(session.state.plan)),
		"close_report": _outcome(session.close_report()),
		"end_day": _outcome(session.end_day()),
		"preview": session.preview(session.state.plan) == null,
		"offers": session.courses_at(session.state.plan, 0).size(),
		"lessons": session.weekly_lessons(session.state.plan).size(),
		"reports": range(0, 6).map(func(week: int) -> bool: return session.report(week) != null),
	}
	outcomes["people"] = _try_people()
	for id: String in session.catalog.artists:
		outcomes[id] = {"can_sign": session.can_sign(id), "is_negotiating": session.is_negotiating(id)}
	steps.append({"do": "try_everything", "outcomes": outcomes, "signals": _take_signals(), "changed": _changes(before, GoldenCapture.full(session))})


func finish() -> Array:
	steps.append({"do": "end", "after": GoldenCapture.outline(session)})
	return steps


func _note(command: String, outcome: GameSession.Outcome) -> void:
	steps.append({"do": command, "outcome": _outcome(outcome), "signals": _take_signals()})


static func _outcome(outcome: GameSession.Outcome) -> String:
	return GameSession.Outcome.find_key(outcome)


static func _pairs(lessons: Dictionary[String, Vector2i]) -> Dictionary:
	var result: Dictionary = {}
	for ability: String in lessons:
		result[ability] = [lessons[ability].x, lessons[ability].y]
	return result
