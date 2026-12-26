class_name Scout
extends RefCounted
## 測試用：不經畫面，直接以規則推進探索。


## 只補上簽約所需的標記，供不關心劇情的規則測試使用。
static func qualify(session: GameSession, artist_id: String) -> void:
	session.state.candidates[artist_id].add(CandidateState.Mark.AUDITIONED)


## 不經談判，直接讓雙方談妥指定的公司分成。評價不夠時一併補上，因此只供不關心談判的測試使用。
static func agree(session: GameSession, artist_id: String, share: int = Contract.ORIGINAL_SHARE) -> void:
	qualify(session, artist_id)
	var candidate: CandidateState = session.state.candidates[artist_id]
	if session.share_ceiling(artist_id) < share:
		candidate.relationship.events.clear()
		for axis: String in People.AXES:
			candidate.relationship.start[axis] = 0 if axis == People.WARINESS else People.AXIS_MAX
	candidate.talks.moves.append(ContractTalks.Move.new(session.state.prep_day, ContractTalks.Kind.OPENED, share))
	candidate.talks.basis = session.share_ceiling(artist_id)


## 原始規則的基準為公司 40%。
static func sign(session: GameSession, artist_id: String, share: int = Contract.ORIGINAL_SHARE) -> GameSession.Outcome:
	if session.catalog.artists.has(artist_id) and session.state.phase == GameState.Phase.SCOUTING:
		agree(session, artist_id, share)
	return session.sign_artist(artist_id, share)


## 坐下來，直接接受對方目前的條件。
static func deal(session: GameSession, artist_id: String) -> GameSession.Outcome:
	var outcome: GameSession.Outcome = session.open_talks(artist_id)
	return outcome if outcome != GameSession.Outcome.OK else session.sign_artist(artist_id, session.state.candidates[artist_id].talks.offer())


## 播放一種行動到結束。找不到場景時會出錯，等同測試失敗。
## picks 依序為每個選項節點的選擇，用完後選第一個。回傳讀過的節點 ID。
static func play(story: Story, session: GameSession, artist_id: String, action: String, picks: Array = []) -> Array[String]:
	var seen: Array[String] = []
	var player: StoryPlayer = StoryPlayer.new(story, session, story.scene_for(session, artist_id, action))
	while player.step:
		seen.append(player.step.id)
		if player.is_waiting_for_choice():
			player.choose(picks.pop_front() if not picks.is_empty() else player.step.options[0].id)
		else:
			player.advance()
	return seen


## 由相遇走到試演結束。
static func audition(story: Story, session: GameSession, artist_id: String) -> void:
	for action: String in [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]:
		play(story, session, artist_id, action)
