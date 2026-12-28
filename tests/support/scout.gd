class_name Scout
extends RefCounted
## 測試用：不經畫面，直接以規則推進探索。


## 只補上簽約所需的標記，供不關心劇情的規則測試使用。
static func qualify(session: GameSession, artist_id: String) -> void:
	StateAccess.knowledge(session.state, artist_id).add(StateAccess.AUDITIONED)


## 不經談判，直接讓雙方談妥指定的公司分成。評價不夠時一併補上，因此只供不關心談判的測試使用。
static func agree(session: GameSession, artist_id: String, share: int = Contract.ORIGINAL_SHARE) -> void:
	qualify(session, artist_id)
	var talks: ContractTalks = StateAccess.talks(session.state, artist_id)
	var relationship: RelationshipState = StateAccess.relationship(session.state, artist_id)
	# 新合約至少公司 50%。較低的分成只存在於舊條款，供原始規則的樣例與舊合約的測試使用。
	var people: People = session.catalog.people
	talks.terms = people.current_terms if ContractRules.is_share(people.current(), share) else "trial"
	if RelationshipRules.share_ceiling(people.terms[talks.terms], session.contract_score(artist_id)) < share:
		relationship.events.clear()
		for axis: String in People.AXES:
			relationship.start[axis] = 0 if axis == People.WARINESS else People.AXIS_MAX
	talks.moves.append(ContractTalks.Move.new(session.state.prep_day, ContractTalks.Kind.OPENED, share))
	talks.basis = session.share_ceiling(artist_id)


## 預設為原始規則的公司 40%，屬於舊條款。
static func sign(session: GameSession, artist_id: String, share: int = Contract.ORIGINAL_SHARE) -> GameSession.Outcome:
	if session.catalog.artists.has(artist_id) and session.state.phase == GameState.Phase.SCOUTING:
		agree(session, artist_id, share)
	var outcome: GameSession.Outcome = session.sign_artist(artist_id, share)
	# 舊合約簽下時還沒有忠誠度，讀進來一律從基準開始。
	if outcome == GameSession.Outcome.OK and StateAccess.artist(session.state).contract.terms != session.catalog.people.current_terms:
		StateAccess.artist(session.state).loyalty = session.catalog.people.loyalty_initial
	return outcome


## 坐下來，直接接受對方目前的條件。
static func deal(session: GameSession, artist_id: String) -> GameSession.Outcome:
	var outcome: GameSession.Outcome = session.open_talks(artist_id)
	return outcome if outcome != GameSession.Outcome.OK else session.sign_artist(artist_id, StateAccess.talks(session.state, artist_id).offer())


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
