class_name Playthrough
extends RefCounted
## 測試與開發工具用：以正式規則，從第一次見面玩到沒有新內容為止。


## 一段播放過的劇情。
class Chapter extends RefCounted:
	var day: int
	var scene: String
	var picks: Array[String] = []
	var labels: Array[String] = []
	var lines: Array[Story.Step] = []
	## 每一句已代換日期的文字，順序與 lines 相同。
	var texts: Array[String] = []


const MAX_DAYS: int = 40

var story: Story
var session: GameSession
var artist_id: String
## 收到 (playthrough, options)，回傳要選的選項。
var policy: Callable
var chapters: Array[Chapter] = []


func _init(play_story: Story, play_session: GameSession, id: String, choose: Callable) -> void:
	story = play_story
	session = play_session
	artist_id = id
	policy = choose


## 每天拜訪一次：看完新的劇情，順便觀察。能試演時就試演，沒有新內容後邀請簽約並選擇再考慮。
## watch 為 false 時完全不觀察。gap 為每次相隔的天數。
func run(watch: bool = true, gap: int = 1) -> Playthrough:
	for turn: int in MAX_DAYS:
		session.visit(artist_id)
		if not session.knows(artist_id, CandidateState.Mark.MET):
			play(Story.MEET)
		elif story.has_news(session, artist_id) and story.scene_for(session, artist_id, Story.TALK).is_remembered:
			play(Story.TALK)
		elif turn > 1:
			break
		if watch:
			play(Story.OBSERVE)
		if session.knows(artist_id, CandidateState.Mark.TALKED) and not session.can_sign(artist_id):
			play(Story.AUDITION)
		for day: int in gap:
			session.end_day()
	play(Story.TALK)
	play(Story.INVITE)
	return self


func play(action: String) -> void:
	var scene: Story.Scene = story.scene_for(session, artist_id, action)
	var player: StoryPlayer = StoryPlayer.new(story, session, scene)
	var chapter: Chapter = null
	var current: Story.Scene = null
	while player.step:
		if player.scene != current:
			current = player.scene
			chapter = Chapter.new()
			chapter.day = session.state.prep_day
			chapter.scene = current.id
			chapters.append(chapter)
		chapter.lines.append(player.step)
		chapter.texts.append(DayWords.fill(player.step.text, session))
		if player.is_waiting_for_choice():
			var option: Story.Option = policy.call(self, player.options())
			chapter.picks.append(option.id)
			chapter.labels.append(option.label)
			player.choose(option.id)
		else:
			player.advance()


## 每天重新拿出誠意，直到對方願意談。回傳花了幾天，走不到時為 -1。
func start_over(limit: int = 10) -> int:
	policy = Playthrough.by_score(1)
	for days: int in limit:
		if not session.is_refused(artist_id):
			return days
		session.end_day()
		session.visit(artist_id)
		play(Story.TALK)
	return -1


func relationship() -> RelationshipState:
	return session.state.candidates[artist_id].relationship


func score() -> int:
	return session.contract_score(artist_id)


func characters() -> int:
	return chapters.reduce(func(total: int, chapter: Chapter) -> int:
		return total + chapter.lines.reduce(func(sum: int, step: Story.Step) -> int: return sum + step.text.length(), 0), 0)


## 影響關係的選擇次數。
func effective_choices() -> int:
	return relationship().events.size()


func seen() -> Array[String]:
	var result: Array[String] = []
	for chapter: Chapter in chapters:
		for step: Story.Step in chapter.lines:
			result.append(step.id)
	return result


## 選擇目前最能（sign 為 1）或最不能（sign 為 -1）提高評價的選項。
static func by_score(sign_value: int) -> Callable:
	return func(play_through: Playthrough, options: Array[Story.Option]) -> Story.Option:
		var best: Story.Option = options[0]
		var best_value: float = -INF
		for option: Story.Option in options:
			var trial: GameSession = GameSession.new(play_through.session.catalog, play_through.session.state.copy(), null)
			trial._apply(option.effects, "trial")
			var value: float = 0.0
			for axis: String in People.AXES:
				var amount: int = trial.state.candidates[play_through.artist_id].relationship.value(axis)
				value += trial.catalog.people.weights[axis] * (100 - amount if axis == People.WARINESS else amount)
			if value * sign_value > best_value:
				best_value = value * sign_value
				best = option
		return best


## 選擇效果居中的選項，代表沒有特別用心、也沒有刻意冒犯的玩家。
static func in_the_middle() -> Callable:
	return func(play_through: Playthrough, options: Array[Story.Option]) -> Story.Option:
		var rest: Array[Story.Option] = options.duplicate()
		while rest.size() > 2:
			rest.erase(by_score(1).call(play_through, rest))
			rest.erase(by_score(-1).call(play_through, rest))
		return rest[0]


static func at_random(rng: SeededRng) -> Callable:
	return func(_play_through: Playthrough, options: Array[Story.Option]) -> Story.Option:
		return options[rng.roll(0, options.size() - 1)]
