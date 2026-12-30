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
	var player: StoryPlayer = Stories.play(story, session, scene.id)
	var chapter: Chapter = null
	while true:
		var step: Story.Step = player.step
		if step == null:
			return
		if chapter == null or player.scene_id() != chapter.scene:
			chapter = Chapter.new()
			chapter.day = session.state.prep_day
			chapter.scene = player.scene_id()
			chapters.append(chapter)
		chapter.lines.append(step)
		chapter.texts.append(SpokenText.fill(step.text, session, artist_id))
		if player.is_waiting_for_choice():
			var option: Story.Option = policy.call(self, player.options())
			chapter.picks.append(option.id)
			chapter.labels.append(option.label)
			if not player.choose(option.id):
				# 停在同一句，再選也一樣。錯誤訊息會讓測試失敗。
				push_error("可以選的選項被拒絕：%s %s" % [step.id, option.id])
				return
		else:
			player.advance()


## 坐下來談合約：聽對方開出條件，或接著上次的進度。不願意時由對方說明。
func sit_down() -> GameSession.Outcome:
	var outcome: GameSession.Outcome = session.open_talks(artist_id)
	if outcome == GameSession.Outcome.REFUSED:
		play(Story.REFUSE)
	elif outcome == GameSession.Outcome.OK and talks().moves[-1].kind == ContractTalks.Kind.OPENED:
		play(Story.TERMS)
		session.hear_terms(artist_id)
	return outcome


## 提出公司分成並聽完回應。規則不接受時不播放任何台詞。
func propose(share: int) -> GameSession.Outcome:
	var outcome: GameSession.Outcome = session.propose(artist_id, share, talks().moves.size())
	if outcome == GameSession.Outcome.OK:
		play(Story.REPLY)
	return outcome


## 依目前談妥的條件簽約，並聽完簽約後的台詞。
func sign() -> GameSession.Outcome:
	var outcome: GameSession.Outcome = session.sign_artist(artist_id, talks().offer())
	if outcome == GameSession.Outcome.OK:
		play(Story.SIGNED)
	return outcome


## 已經坐上談判桌時，談到對方目前願意接受的上限。真正的玩家看不到上限，這裡只用來找出走得到的路線。
func bargain() -> void:
	if session.share_ceiling(artist_id) > talks().offer() and not session.has_explained_plan(artist_id):
		play(Story.DIRECTION)
	while talks().is_open() and talks().offer() < session.share_ceiling(artist_id):
		var step: int = session.terms_of(artist_id).styles[artist_id].plan_step if session.has_explained_plan(artist_id) else ContractRules.STEP
		if propose(mini(talks().offer() + step, session.share_ceiling(artist_id))) != GameSession.Outcome.OK:
			return


## 以各種相處方式玩到簽約，每一種公司分成各保留第一條成交的路線。
static func deals(play_story: Story, catalog: Catalog, id: String, routes: int = 250) -> Dictionary[int, Playthrough]:
	var found: Dictionary[int, Playthrough] = {}
	var rng: SeededRng = SeededRng.new(1)
	for route: int in routes:
		var choose: Callable = [Playthrough.by_score(1), Playthrough.in_the_middle()][route] if route < 2 else Playthrough.at_random(rng)
		var journey: Playthrough = Playthrough.new(play_story, GameSession.new_game(catalog, 42), id, choose).run(route % 2 == 0)
		if journey.sit_down() != GameSession.Outcome.OK:
			continue
		journey.bargain()
		var share: int = journey.talks().offer()
		if not found.has(share) and journey.sign() == GameSession.Outcome.OK:
			found[share] = journey
	return found


func talks() -> ContractTalks:
	return session.state.candidates[artist_id].talks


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


## 供審稿用的對話內容，以 Markdown 逐行輸出。from 為從第幾段開始。
func transcript(rival: String, from: int = 0) -> PackedStringArray:
	var lines: PackedStringArray = []
	var artists: Dictionary[String, Catalog.Artist] = session.catalog.artists
	var values: Dictionary = {"age": artists[artist_id].age, "rival": rival, "other": artists[session.other_artist(artist_id)].name}
	values.merge(session.state.candidates[artist_id].potential.start)
	for chapter: Chapter in chapters.slice(from):
		# 平常的觀察沒有內容差異，不重複列出。
		if chapter.scene.ends_with("_observe_again"):
			continue
		lines.append_array(["**準備期第 %d 天　`%s`**" % [chapter.day, chapter.scene], ""])
		var picks: Array[String] = chapter.labels.duplicate()
		for index: int in chapter.lines.size():
			var step: Story.Step = chapter.lines[index]
			var speaker: String = {Story.NARRATOR: "", Story.PLAYER: "你：", Story.GUEST: step.guest_name + "："}.get(step.speaker, "%s：" % artists[artist_id].name)
			var text: String = chapter.texts[index].format(values)
			lines.append_array([speaker + text if speaker else "*%s*" % text, ""])
			if not step.options.is_empty():
				lines.append_array(["> 你選擇：%s" % picks.pop_front(), ""])
	return lines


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
