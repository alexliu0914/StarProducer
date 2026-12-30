extends RefCounted
## 設計原型共用的示範進度：江沐禾，第 2 週。全部由正式規則在記憶體中算出，不寫入任何存檔或正式資料。

const SEED: int = 42
const ARTIST: String = "mu"
const DAYS: Array[String] = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]
const PERIODS: Array[String] = ["早", "午", "晚"]
## 原型用的名稱。正式資料還沒有打工、休息與排練的名稱，見 docs/P1.4A-DESIGN.md。
const NAMES: Dictionary[String, String] = {"rest": "休息", "shift": "打工", "rehearse": "排練"}
const FIRST_WEEK: Array[String] = [
	"shift", "vocal", "rest", "shift", "vocal", "rest", "shift", "idea_sparks", "rest", "shift", "rest", "rest",
	"shift", "rest", "rest", "shift", "rest", "rest", "rest", "rest", "rest",
]
## 週五晚上是第 4 堂歌藝，超過每週上限，用來比較三個方案如何標示問題。
const SECOND_WEEK: Array[String] = [
	"shift", "vocal", "rest", "shift", "idea_sparks", "rest", "vocal", "shift", "rest", "shift", "posture", "rest",
	"vocal", "shift", "vocal", "shift", "idea_sparks", "rest", "rest", "rest", "rest",
]
const PROBLEM_SLOT: int = 14


static func begin(context: UiContext, is_settled: bool = false) -> void:
	context.service.start_new_game(SEED)
	var session: GameSession = context.service.session
	# 原型不可寫入存檔，因此中斷自動存檔。
	session.progressed.disconnect(context.service.autosave)
	session.explored.disconnect(context.service._on_explored)
	for action: String in [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]:
		if action == Story.TALK:
			# 第一次見面的隔天才有新的話題。
			_expect(session.end_day())
		Scout.play(context.content.story, session, ARTIST, action)
	_expect(Scout.sign(session, ARTIST, 60))
	_fill(session, FIRST_WEEK)
	_expect(session.commit_week(session.state.plan))
	_expect(session.close_report())
	_fill(session, SECOND_WEEK)
	if is_settled:
		_expect(session.commit_week(session.state.plan))


static func action_name(catalog: Catalog, id: String) -> String:
	var course: Courses.Course = catalog.actions[id].course
	return course.name if course else NAMES[id]


static func slot_name(slot: int) -> String:
	@warning_ignore("integer_division")
	return DAYS[slot / WeekPlan.PERIODS] + PERIODS[slot % WeekPlan.PERIODS]


static func _fill(session: GameSession, actions: Array[String]) -> void:
	for slot: int in actions.size():
		_expect(session.set_slot(slot, actions[slot]))


static func _expect(outcome: GameSession.Outcome) -> void:
	if outcome != GameSession.Outcome.OK:
		push_error("示範行程不合法：%s" % GameSession.Outcome.find_key(outcome))
