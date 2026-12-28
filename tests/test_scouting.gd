extends TestCase
## 探索、揭露、試演與簽約的規則。不經畫面。

const MET: CandidateState.Mark = StateAccess.MET
const OBSERVED: CandidateState.Mark = StateAccess.OBSERVED
const TALKED: CandidateState.Mark = StateAccess.TALKED
const AUDITIONED: CandidateState.Mark = StateAccess.AUDITIONED
## 新人與他試演的能力。
const MAIN: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}

var _content: ContentLoader = ContentLoader.load_all()
var _story: Story = Stories.classic()


func _new_session() -> GameSession:
	return GameSession.new_game(_content.catalog, 42)


func _play(session: GameSession, artist_id: String, action: String, picks: Array = []) -> Array[String]:
	return Scout.play(_story, session, artist_id, action, picks)


func _marks(session: GameSession, artist_id: String) -> Array:
	var marks: Array = StateAccess.knowledge(session.state, artist_id).marks.keys()
	marks.sort()
	return marks


## 週次、資金與能力等，探索不可改變的內容。
func _money_and_time(session: GameSession) -> Array:
	return [session.state.week, StateAccess.cash(session.state), StateAccess.debt_weeks(session.state), session.state.phase, session.state.ledger.size(), session.rng.to_save()]


func test_full_route_for_both_artists() -> void:
	for id: String in MAIN:
		var session: GameSession = _new_session()
		var other: String = session.other_artist(id)
		var before: Array = _money_and_time(session)
		check_eq(_marks(session, id), [], "尚未遇見")
		_play(session, id, Story.MEET)
		check_eq(_marks(session, id), [MET], "已遇見")
		_play(session, id, Story.OBSERVE)
		check_eq(_marks(session, id), [MET, OBSERVED], "已觀察")
		_play(session, id, Story.TALK)
		check_eq(_marks(session, id), [MET, OBSERVED, TALKED], "已交談")
		check(not session.can_sign(id), "試演前不可簽約")
		_play(session, id, Story.AUDITION)
		check_eq(_marks(session, id), [MET, OBSERVED, TALKED, AUDITIONED], "已試演")
		check(session.can_sign(id), "可簽約")
		check_eq(_money_and_time(session), before, "探索不花錢也不過週")
		check_eq(_marks(session, other), [], "另一位不受影響")
		check_eq(Scout.deal(session, id), GameSession.Outcome.OK, "簽約")
		check(session.is_signed(id) and not session.is_rival(id), "加入玩家")
		check(session.is_rival(other) and not session.is_signed(other), "另一位加入競爭公司")
		check_eq([session.state.week, StateAccess.cash(session.state)], [1, 60000], "簽約不花錢也不過週")


func test_observing_and_talking_work_in_any_order() -> void:
	for order: Array in [[Story.OBSERVE, Story.TALK], [Story.TALK, Story.OBSERVE], [Story.TALK]]:
		var session: GameSession = _new_session()
		_play(session, "mu", Story.MEET)
		for action: String in order:
			_play(session, "mu", action)
		_play(session, "mu", Story.AUDITION)
		check(session.can_sign("mu"), "順序 %s" % [order])
		check_eq(session.knows("mu", OBSERVED), Story.OBSERVE in order, "沒觀察就不算觀察過")


## 直接加上後面的標記時，先決條件一起補上，觀察則保持未完成。
func test_marks_always_include_their_prerequisites() -> void:
	var candidate: CandidateState = CandidateState.new()
	candidate.add(OBSERVED)
	check(candidate.has(MET) and not candidate.has(TALKED), "觀察需要先遇見")
	candidate = CandidateState.new()
	candidate.add(AUDITIONED)
	check(candidate.has(MET) and candidate.has(TALKED), "試演需要先遇見與交談")
	check(not candidate.has(OBSERVED), "觀察不是試演的條件")


func test_audition_needs_a_conversation_first() -> void:
	var session: GameSession = _new_session()
	_play(session, "yuan", Story.MEET)
	_play(session, "yuan", Story.OBSERVE)
	check(_story.scene_for(session, "yuan", Story.AUDITION) == null, "只觀察過不能試演")
	check(_story.scene_for(session, "yuan", Story.INVITE) == null, "也不能談簽約")


func test_signing_is_refused_until_the_audition_is_done() -> void:
	var session: GameSession = _new_session()
	check_eq(Scout.deal(session, "mu"), GameSession.Outcome.NOT_AUDITIONED, "還沒遇見")
	Scout.audition(_story, session, "yuan")
	check_eq(Scout.deal(session, "mu"), GameSession.Outcome.NOT_AUDITIONED, "看過的是另一位")
	check(StateAccess.artist(session.state) == null and StateAccess.rival_id(session.state) == "", "狀態不變")
	check_eq(session.state.phase, GameState.Phase.SCOUTING, "仍在探索")


func test_signing_happens_only_once() -> void:
	var session: GameSession = _new_session()
	for id: String in MAIN:
		Scout.audition(_story, session, id)
	var signals: Array[int] = [0]
	session.progressed.connect(func() -> void: signals[0] += 1)
	check_eq(Scout.deal(session, "yuan"), GameSession.Outcome.OK, "第一次")
	var artist: ArtistState = StateAccess.artist(session.state)
	for id: String in ["yuan", "mu", "yuan"]:
		check_eq(Scout.deal(session, id), GameSession.Outcome.WRONG_PHASE, "再次簽約 %s" % id)
	check(StateAccess.artist(session.state) == artist and StateAccess.rival_id(session.state) == "mu", "藝人與對手不變")
	check(not session.can_sign("yuan") and not session.can_sign("mu"), "簽約後兩位都不再可簽")
	check_eq(signals[0], 1, "只觸發一次自動存檔")


## 只有主能力在試演後揭露，其餘一直到簽約才知道。
func test_abilities_stay_hidden_until_revealed() -> void:
	for id: String in MAIN:
		var session: GameSession = _new_session()
		var main: String = MAIN[id]
		var start: Dictionary[String, int] = StateAccess.potential(session.state, id).start
		for action: String in [Story.MEET, Story.OBSERVE, Story.TALK]:
			_play(session, id, action)
			check(Abilities.IDS.all(func(ability: String) -> bool: return session.known_ability(id, ability) == GameSession.UNKNOWN), "%s 後六項仍未知" % action)
		_play(session, id, Story.AUDITION)
		for ability: String in Abilities.IDS:
			check_eq(session.known_ability(id, ability), start[ability] if ability == main else GameSession.UNKNOWN, "試演只揭露主能力，%s 的 %s" % [id, ability])
		var other: String = session.other_artist(id)
		Scout.audition(_story, session, other)
		Scout.deal(session, id)
		for ability: String in Abilities.IDS:
			check_eq(session.known_ability(id, ability), start[ability], "簽約後六項全部公開")
			check_eq(session.known_ability(other, ability) == GameSession.UNKNOWN, ability != MAIN[other], "對手沒揭露的能力仍未知")
	check_eq(_new_session().known_ability("nobody", "sing"), GameSession.UNKNOWN, "不存在的藝人")


func test_revealed_ability_follows_this_game_and_training() -> void:
	var session: GameSession = Baseline.new_game(_content.catalog, 42)
	StateAccess.potential(session.state, "mu").start["sing"] = 333
	Scout.audition(_story, session, "mu")
	check_eq(session.known_ability("mu", "sing"), 333, "沒有寫死的數字")
	Scout.deal(session, "mu")
	session.set_slot(0, "vocal")
	session.commit_week(session.state.plan)
	check_eq(session.known_ability("mu", "sing"), 345, "簽約後反映訓練結果")


func test_repeating_everything_changes_nothing() -> void:
	var session: GameSession = _new_session()
	Scout.audition(_story, session, "mu")
	var marks: Array = _marks(session, "mu")
	var before: Array = _money_and_time(session)
	for repeat: int in 5:
		for action: String in [Story.OBSERVE, Story.TALK, Story.AUDITION, Story.INVITE]:
			_play(session, "mu", action, ["later"] if action == Story.INVITE else [])
	check_eq(_marks(session, "mu"), marks, "標記相同")
	check_eq(StateAccess.knowledge(session.state, "mu").revealed, {"sing": true} as Dictionary[String, bool], "揭露的能力相同")
	check_eq(_money_and_time(session), before, "沒有得到金錢或時間")
	Scout.deal(session, "mu")
	check_eq(StateAccess.artist(session.state).abilities, StateAccess.potential(session.state, "mu").start, "能力沒有增加")


## 效果跟著「第一次讀到」執行。即使日後加入不可重複的效果，重看也安全。
func test_effects_run_only_on_the_first_reading() -> void:
	var session: GameSession = _new_session()
	Scout.audition(_story, session, "mu")
	StateAccess.knowledge(session.state, "mu").revealed.clear()
	_play(session, "mu", Story.AUDITION)
	check(StateAccess.knowledge(session.state, "mu").revealed.is_empty(), "重看試演不再執行效果")


func test_preview_and_settlement_keep_scouting_progress() -> void:
	var session: GameSession = _new_session()
	Scout.audition(_story, session, "yuan")
	Scout.deal(session, "yuan")
	var read: int = session.state.story.read.size()
	var copy: GameState = session.state.copy()
	StateAccess.knowledge(copy, "mu").add(AUDITIONED)
	copy.story.read["x"] = true
	copy.story.choices["x"] = "y"
	check_eq(_marks(session, "mu"), [], "副本不影響原本的探索紀錄")
	check(not session.state.story.read.has("x") and not session.state.story.choices.has("x"), "副本不影響劇情紀錄")
	session.commit_week(session.state.plan)
	session.close_report()
	check_eq(_marks(session, "yuan"), [MET, OBSERVED, TALKED, AUDITIONED], "結算後仍保留")
	check_eq([StateAccess.rival_id(session.state), session.state.story.read.size()], ["mu", read], "對手與已讀紀錄仍保留")
