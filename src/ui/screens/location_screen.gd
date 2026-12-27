class_name LocationScreen
extends GameScreen
## 可探索的地點。可做的事由新人目前的狀態決定，條件都來自 GameSession。

var location: World.Location

@onready var _background: ArtView = %Background
@onready var _character: CharacterView = %Character


func _setup() -> void:
	location = context.world.locations[params["location"]]
	_background.asset_id = location.background
	setup_top_bar(%TopBar)
	(%TopBar as TopBar).show_place(context.art, location.name, location.icon, location.accent)
	for entry: Array in [[%ObserveButton, "icon_eye"], [%TalkButton, "icon_talk"], [%ProfileButton, "icon_artist"]]:
		(entry[0] as Button).icon = context.art.texture(entry[1])
	var session: GameSession = context.service.session
	if session.is_signed(location.artist_id):
		_show_empty_place()
		return
	_character.zoom = location.figure_height
	_character.show_character(location.artist_id)
	_background.resized.connect(_place_character)
	_place_character()
	%ObserveButton.pressed.connect(_play.bind(Story.OBSERVE))
	%TalkButton.pressed.connect(_play.bind(Story.TALK))
	%ProfileButton.pressed.connect(go_to.bind(Routes.PROFILE, {"artist": location.artist_id}))
	%TalkButton.grab_focus(true)
	if session.is_rival(location.artist_id):
		%ObserveButton.hide()
		%NextButton.hide()
		%TalkButton.text = "打聲招呼"
		%NarrationLabel.text = location.rival
		return
	_show_candidate(session)


func _show_candidate(session: GameSession) -> void:
	var id: String = location.artist_id
	var profile: World.Profile = context.world.profiles[id]
	var observed: bool = session.knows(id, CandidateState.Mark.OBSERVED)
	var talked: bool = session.knows(id, CandidateState.Mark.TALKED)
	%ObserveButton.text = "再看一會兒" if observed else "先看一會兒"
	var has_news: bool = context.content.story.has_news(session, id)
	%TalkButton.text = "上前交談" if has_news else "隨口聊聊"
	%NarrationLabel.text = profile.hint if observed else location.description
	if context.content.story.has_news_tomorrow(session, id):
		%NarrationLabel.text = "今天想說的都說完了。結束今天，改天再來吧。"
	var talks: ContractTalks = session.state.candidates[id].talks
	if talks.is_closed() and talks.moves[-1].day == session.state.prep_day:
		%NarrationLabel.text = "合約今天談不下去了。結束今天，%s" % ("改天再來吧。" if session.is_refused(id) else "明天可以重新談。")
	# 聊過才能邀請試演，試演過才能談簽約。
	%NextButton.visible = talked
	if session.can_sign(id):
		%NextButton.text = talks_text(session, id)
		%NextButton.icon = context.art.texture("icon_sign")
		%NextButton.pressed.connect(_play.bind(Story.INVITE))
	else:
		%NextButton.text = "安排試演"
		%NextButton.icon = context.art.texture("icon_star")
		%NextButton.pressed.connect(_play.bind(Story.AUDITION))
	if talked:
		%NextButton.grab_focus(true)


## 談合約的按鈕，依目前的進度。人物資料也使用。
static func talks_text(session: GameSession, id: String) -> String:
	if session.is_negotiating(id):
		return "接著談合約"
	return "重新談合約" if session.state.candidates[id].talks.is_closed() and not session.is_refused(id) else "談談簽約"


## 簽約的藝人已搬進工作室，不會再出現在原本的地點。
func _show_empty_place() -> void:
	%Actions.hide()
	%NarrationLabel.text = location.absent
	%NextButton.text = "回到地圖"
	%NextButton.icon = context.art.texture("icon_map")
	%NextButton.pressed.connect(go_back)
	%NextButton.grab_focus(true)


func _play(action: String) -> void:
	go_to(Routes.DIALOGUE, {"artist": location.artist_id, "action": action})


## 腳底對準場景圖上的站立點，換背景或螢幕比例時都會跟著移動。
func _place_character() -> void:
	if _background.size.x > 0.0 and _background.size.y > 0.0:
		_character.anchor = _background.to_view(location.stand) / _background.size
		_character.queue_redraw()
