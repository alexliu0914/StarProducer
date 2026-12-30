class_name ActivityPicker
extends GridContainer
## 選活動：六項能力各一欄，由上到下是基礎、進階、專業，最後一欄是休息與打工。18 門課都看得到。
## 不能排的也可以點，用來看原因與怎麼解鎖。

signal picked(id: String)

const GAP: int = 5

var cards: Dictionary[String, ActivityTile] = {}
## 目前這一格的查詢結果，以活動 ID 取用。
var courses: Dictionary[String, CourseOffer] = {}
var activities: Dictionary[String, ActivityOffer] = {}

var _heads: Dictionary[String, Label] = {}


func _init() -> void:
	columns = 2 + Abilities.IDS.size()
	add_theme_constant_override("h_separation", GAP)
	add_theme_constant_override("v_separation", GAP)


## others 為課程以外的活動，由上到下放在最後一欄。
func setup(catalog: Catalog, others: Array[String], label_width: float) -> void:
	add_child(_label(""))
	for key: String in Abilities.IDS + ["others"]:
		_heads[key] = _label(" \n ")
		add_child(_heads[key])
	for level: String in Courses.LEVELS:
		var label: Label = _label("\n".join(Courses.LEVELS[level].split("")))
		label.custom_minimum_size.x = label_width
		add_child(label)
		for ability: String in Abilities.IDS:
			for course: Courses.Course in catalog.courses.all:
				if course.ability == ability and course.level == level:
					_add_card(course.id)
		var row: int = Courses.LEVELS.keys().find(level)
		if row < others.size():
			_add_card(others[row])
		else:
			var space: Control = Control.new()
			space.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(space)


## slot 為要安排的格子。連續填入時還沒有指定格子，由畫面給一格作為例子。
func show_options(library: ArtLibrary, session: GameSession, slot: int, chosen: String, accent: Color, has_icons: bool) -> void:
	var plan: WeekPlan = session.current_plan()
	var catalog: Catalog = session.catalog
	courses.clear()
	activities.clear()
	for offer: CourseOffer in session.courses_at(plan, slot):
		courses[offer.course.id] = offer
	for offer: ActivityOffer in session.activities_at(plan, slot):
		activities[offer.id] = offer
	var lessons: Dictionary[String, Vector2i] = session.weekly_lessons(plan)
	for ability: String in Abilities.IDS:
		var planned: int = lessons[ability].x if lessons else 0
		var is_over: bool = planned > catalog.courses.weekly_limit
		_heads[ability].text = "%s %d\n%d/%d 堂" % [Abilities.NAMES[ability], _value_of(session, ability), planned, catalog.courses.weekly_limit]
		_heads[ability].add_theme_color_override("font_color", UiTokens.CORAL if is_over else UiTokens.PAPER)
	_heads["others"].text = "其他\n "
	for id: String in cards:
		var action: Catalog.Action = catalog.actions[id]
		var card: ActivityTile = cards[id]
		var is_ready: bool = courses[id].can_join() if courses.has(id) else (activities.has(id) and activities[id].explain().is_empty())
		card.write(action.name, _note_of(id), UiTokens.SUCCESS if is_ready else UiTokens.MUTED)
		card.paint(WeekBoard.tint_of(action, accent) if is_ready else UiTokens.MUTED, ActivityTile.Edge.CHOSEN if id == chosen else (ActivityTile.Edge.NORMAL if is_ready else ActivityTile.Edge.QUIET))
		card.icon_view.show_action(library, action, UiTokens.PAPER if is_ready else UiTokens.MUTED)
		card.icon_view.visible = has_icons
		card.show_lock(library, courses.has(id) and _is_locked(courses[id]))


## 輪到這一格時的能力，包含這週稍早的課。
func _value_of(session: GameSession, ability: String) -> int:
	for offer: CourseOffer in courses.values():
		if offer.course.ability == ability:
			return offer.value
	return session.known_ability(session.active_artist_id(), ability)


## 卡片上最重要的一件事：會成長多少，或為什麼不行。
func _note_of(id: String) -> String:
	if activities.has(id):
		var activity: ActivityOffer = activities[id]
		if not activity.can_plan():
			return "已滿 %d 格" % activity.weekly_limit
		if activity.reason != LedgerEntry.Reason.PLANNED:
			return "太累了"
		if activity.income:
			return ScheduleWords.signed(activity.income)
		var change: int = activity.fatigue_after - activity.fatigue_before
		return "疲勞 %d" % change if change else "已經恢復"
	if not courses.has(id):
		return "不能安排"
	var offer: CourseOffer = courses[id]
	if _is_locked(offer):
		return "差 %d" % offer.missing()
	match offer.reason:
		LedgerEntry.Reason.WEEKLY_LIMIT:
			return "這週已滿"
		LedgerEntry.Reason.CAPPED:
			return "到頂了"
		LedgerEntry.Reason.NO_CASH:
			return "資金不足"
		LedgerEntry.Reason.EXHAUSTED:
			return "太累了"
	return "會累積" if offer.is_partial else "+%d" % offer.gain


## 已經沒有成長空間時，不必再說一個永遠達不到的門檻。
static func _is_locked(offer: CourseOffer) -> bool:
	return offer.missing() > 0 and not offer.is_capped()


func _add_card(id: String) -> void:
	var card: ActivityTile = ActivityTile.new()
	card.name = "Card_%s" % id
	card.pressed.connect(picked.emit.bind(id))
	add_child(card)
	cards[id] = card


static func _label(text: String) -> Label:
	var label: Label = WeekBoard.title(text)
	label.add_theme_constant_override("line_spacing", -8)
	return label
