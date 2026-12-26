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
	%FactsLabel.text = "\n".join(facts(context, artist_id))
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


## 三行介紹。得到更深入的了解後，取代原本的第一印象。
static func facts(ui: UiContext, id: String) -> Array[String]:
	var session: GameSession = ui.service.session
	var profile: World.Profile = ui.world.profiles[id]
	var person: bool = _knows_person(session, id)
	var clue: String = HIDDEN
	if session.knows(id, CandidateState.Mark.AUDITIONED) or session.is_signed(id):
		clue = profile.potential
	elif session.knows(id, CandidateState.Mark.OBSERVED):
		clue = profile.hint
	return [
		"個性　%s" % profile.personality if person else "外表　%s" % profile.look,
		"線索　%s" % clue,
		"夢想　%s" % (profile.dream if person else HIDDEN),
	]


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
