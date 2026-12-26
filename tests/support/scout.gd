class_name Scout
extends RefCounted
## 測試用：不經畫面，直接以規則推進探索。


## 只補上簽約所需的標記，供不關心劇情的規則測試使用。
static func qualify(session: GameSession, artist_id: String) -> void:
	session.state.candidates[artist_id].add(CandidateState.Mark.AUDITIONED)


static func sign(session: GameSession, artist_id: String) -> GameSession.Outcome:
	if session.catalog.artists.has(artist_id):
		qualify(session, artist_id)
	return session.sign_artist(artist_id)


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
