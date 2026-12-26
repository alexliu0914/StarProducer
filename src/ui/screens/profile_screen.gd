class_name ProfileScreen
extends GameScreen
## 人物資料。只顯示目前已經知道的內容，其餘以問號表示。

const HIDDEN: String = "？"

var artist_id: String


func _setup() -> void:
	artist_id = params["artist"]
	var session: GameSession = context.service.session
	var artist: Catalog.Artist = session.catalog.artists[artist_id]
	var location: World.Location = context.world.location_of(artist_id)
	(%Background as ArtView).asset_id = context.world.prologue_background if session.is_signed(artist_id) else location.background
	(%Character as CharacterView).show_character(artist.id, "smile")
	setup_top_bar(%TopBar)
	%NameLabel.text = artist.name
	%RoleLabel.text = role_text(context, artist_id)
	%RoleLabel.add_theme_color_override("font_color", location.accent)
	%FactsLabel.text = "\n".join(notes(context, artist_id))
	for ability: String in Catalog.ABILITIES:
		var meter: StatMeter = StatMeter.new()
		meter.name = "Meter_%s" % ability
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.setup(StatMeter.ABILITY_NAMES[ability], session.known_ability(artist_id, ability), location.accent)
		%Abilities.add_child(meter)
	_setup_buttons(session)


## 年齡與職業，交談後才知道。
static func role_text(ui: UiContext, id: String) -> String:
	if not _knows_person(ui.service.session, id):
		return "年齡、職業　%s" % HIDDEN
	return "%d 歲　%s" % [ui.content.catalog.artists[id].age, ui.world.profiles[id].role]


## 已知情報與目前印象。還不知道的事不會列出，也不提示還有多少。
static func notes(ui: UiContext, id: String) -> Array[String]:
	var session: GameSession = ui.service.session
	var profile: World.Profile = ui.world.profiles[id]
	var lines: Array[String] = []
	if session.is_signed(id):
		var contract: Contract = session.state.artist.contract
		lines.append("合約　公司 %d%%，藝人 %d%%" % [contract.company_share, contract.artist_share()])
	var impression: String = ui.content.story.impression_of(session, id)
	if impression:
		lines.append("目前印象　%s" % impression)
	var known: Array[String] = known_facts(session, id)
	if not known.is_empty():
		lines.append("已知情報　%d 項" % known.size())
		for text: String in known:
			lines.append("・%s" % text)
	lines.append("線索　%s" % clue(ui, id))
	lines.append("外表　%s" % profile.look)
	return lines


static func clue(ui: UiContext, id: String) -> String:
	var session: GameSession = ui.service.session
	if session.knows(id, CandidateState.Mark.AUDITIONED) or session.is_signed(id):
		return ui.world.profiles[id].potential
	return ui.world.profiles[id].hint if session.knows(id, CandidateState.Mark.OBSERVED) else HIDDEN


## 依得知的先後排列。舊存檔中已移除的情報不顯示。
static func known_facts(session: GameSession, id: String) -> Array[String]:
	var texts: Dictionary[String, String] = session.catalog.people.persons[id].facts
	var result: Array[String] = []
	for fact: String in session.state.candidates[id].facts:
		if texts.has(fact):
			result.append(texts[fact])
	return result


static func _knows_person(session: GameSession, id: String) -> bool:
	return session.knows(id, CandidateState.Mark.TALKED) or session.is_signed(id)


func _setup_buttons(session: GameSession) -> void:
	%SignButton.icon = context.art.texture("icon_sign")
	%AgainButton.visible = session.can_sign(artist_id)
	%AgainButton.pressed.connect(_play.bind(Story.AUDITION))
	if session.is_signed(artist_id):
		%SignButton.text = "聊一聊"
		%SignButton.icon = context.art.texture("icon_talk")
		%SignButton.pressed.connect(_play.bind(Story.TALK))
	elif session.can_sign(artist_id):
		if session.state.candidates[artist_id].talks.is_open():
			%SignButton.text = "接著談合約"
		%SignButton.pressed.connect(_play.bind(Story.INVITE))
	else:
		%SignButton.disabled = true
		%SignButton.icon = context.art.texture("icon_lock")
		%SignButton.text = "已是對手" if session.is_rival(artist_id) else "試演後可簽約"
		(%TopBar as TopBar).back_button.grab_focus(true)
		return
	%SignButton.grab_focus(true)


func _play(action: String) -> void:
	go_to(Routes.DIALOGUE, {"artist": artist_id, "action": action})
