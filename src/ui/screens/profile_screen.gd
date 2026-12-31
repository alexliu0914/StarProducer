class_name ProfileScreen
extends GameScreen
## 人物資料。左側是人物，右側以頁籤切換能力、情報與天賦。只顯示目前已經知道的內容，其餘以問號表示。

enum Tab { ABILITIES, NOTES, TRAITS }

const HIDDEN: String = "？"
const SCALE_BUTTONS: Dictionary[RadarChart.Mode, String] = {
	RadarChart.Mode.AUTO: "%AutoButton", RadarChart.Mode.LOW: "%LowButton", RadarChart.Mode.HIGH: "%HighButton",
}

var artist_id: String

var _chart: RadarChart


func _setup() -> void:
	artist_id = params["artist"]
	var session: GameSession = context.service.session
	var artist: Catalog.Artist = session.catalog.artists[artist_id]
	var location: World.Location = context.world.location_of(artist_id)
	(%Background as ArtView).asset_id = context.world.prologue_background if session.is_signed(artist_id) else location.background
	(%Character as CharacterView).show_character(artist.id, "smile")
	setup_top_bar(%TopBar)
	%NameLabel.text = artist.name
	var is_known: bool = _knows_person(session, artist_id)
	%AgeLabel.text = "%d 歲" % artist.age if is_known else ""
	%RoleLabel.text = context.world.profiles[artist_id].role if is_known else role_text(context, artist_id)
	for label: Label in [%AgeLabel, %RoleLabel]:
		label.add_theme_color_override("font_color", location.accent)
	%ImpressionLabel.text = context.content.story.impression_of(session, artist_id)
	%FactsLabel.text = "\n".join(notes(context, artist_id))
	_setup_abilities(session, location.accent)
	_setup_buttons(session)
	(%Traits as TraitPanel).setup(session.catalog, session.known_traits(artist_id), session.unknown_trait_count(artist_id), not session.is_rival(artist_id))
	%AbilityTab.pressed.connect(show_tab.bind(Tab.ABILITIES))
	%NotesTab.pressed.connect(show_tab.bind(Tab.NOTES))
	%TraitTab.pressed.connect(show_tab.bind(Tab.TRAITS))
	_link_focus()
	# 還沒有任何能力可看時，先看情報。
	show_tab(Tab.NOTES if session.known_abilities(artist_id).is_empty() else Tab.ABILITIES)


## 大字模式時按鈕彼此很近，自動判斷的方向會跳到別列，因此明確指定。
func _link_focus() -> void:
	var back: Button = (%TopBar as TopBar).back_button
	for tab: Button in [%AbilityTab, %NotesTab, %TraitTab]:
		tab.focus_neighbor_top = tab.get_path_to(back)
	for pair: Array in [[%AbilityTab, %NotesTab], [%NotesTab, %TraitTab], [%AutoButton, %LowButton], [%LowButton, %HighButton], [%AgainButton, %SignButton]]:
		pair[0].focus_neighbor_right = pair[0].get_path_to(pair[1])
		pair[1].focus_neighbor_left = pair[1].get_path_to(pair[0])


func show_tab(tab: Tab) -> void:
	for entry: Array in [[Tab.ABILITIES, %Abilities, %AbilityTab], [Tab.NOTES, %Notes, %NotesTab], [Tab.TRAITS, %Traits, %TraitTab]]:
		entry[1].visible = entry[0] == tab
		entry[2].set_pressed_no_signal(entry[0] == tab)


## 上週的外形由最近一次結算推算，沒有結算過就只畫現在。
func _setup_abilities(session: GameSession, accent: Color) -> void:
	var known: Dictionary[String, int] = session.known_abilities(artist_id)
	var gains: Dictionary[String, int] = session.latest_gains(artist_id)
	var shown: Array[RadarChart.Series] = [RadarChart.Series.create("現在", known, accent)]
	if not gains.is_empty():
		var earlier: Dictionary[String, int] = known.duplicate()
		for ability: String in gains:
			earlier[ability] -= gains[ability]
		shown.append(RadarChart.Series.create("上週", earlier, UiTokens.PAPER, true))
	_chart = %Radar
	_chart.setup(session.catalog.abilities, shown, context.radar_mode)
	for ability: String in Abilities.IDS:
		_add_cell(Abilities.NAMES[ability], "EmphasisLabel")
		_add_cell(str(known[ability]) if known.has(ability) else HIDDEN, "EmphasisLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		_add_cell(AbilityRules.grade_of(session.catalog.abilities, known[ability]) if known.has(ability) else "", "EmphasisLabel").add_theme_color_override("font_color", UiTokens.AMBER_LIGHT)
		_add_cell("+%d" % gains[ability] if gains.has(ability) else "", "EmphasisLabel", HORIZONTAL_ALIGNMENT_RIGHT).add_theme_color_override("font_color", UiTokens.SUCCESS)
	for mode: RadarChart.Mode in SCALE_BUTTONS:
		(get_node(SCALE_BUTTONS[mode]) as Button).pressed.connect(_choose_scale.bind(mode))
	%LowButton.disabled = RadarChart.exceeds_low(shown)
	_show_scale()


func _add_cell(text: String, variation: String, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = alignment
	label.custom_minimum_size.x = 62.0
	%Details.add_child(label)
	return label


func _choose_scale(mode: RadarChart.Mode) -> void:
	var before: int = _chart.limit()
	context.radar_mode = mode
	_chart.set_mode(mode)
	_show_scale(before)


## 外圈改變時一定說明能力沒有變，否則圖形忽然變小會被當成退步。
func _show_scale(before: int = 0) -> void:
	var is_forced: bool = RadarChart.exceeds_low(_chart.series)
	for mode: RadarChart.Mode in SCALE_BUTTONS:
		(get_node(SCALE_BUTTONS[mode]) as Button).set_pressed_no_signal(_chart.mode == mode or is_forced and mode == RadarChart.Mode.HIGH and _chart.mode == RadarChart.Mode.LOW)
	if is_forced:
		%ScaleLabel.text = "能力超過 500，改用 1000"
	elif before and before != _chart.limit():
		%ScaleLabel.text = "外圈改為 %d，能力沒變" % _chart.limit()
	else:
		%ScaleLabel.text = "雷達圖外圈 %d" % _chart.limit()


## 年齡與職業，交談後才知道。
static func role_text(ui: UiContext, id: String) -> String:
	if not _knows_person(ui.service.session, id):
		return "年齡、職業　%s" % HIDDEN
	return "%d 歲　%s" % [ui.content.catalog.artists[id].age, ui.world.profiles[id].role]


## 已知情報。還不知道的事不會列出，也不提示還有多少。
static func notes(ui: UiContext, id: String) -> Array[String]:
	var session: GameSession = ui.service.session
	var profile: World.Profile = ui.world.profiles[id]
	var lines: Array[String] = []
	if session.is_signed(id):
		var contract: Contract = session.state.artist.contract
		lines.append("合約　公司 %d%%，藝人 %d%%" % [contract.company_share, contract.artist_share()])
	lines.append("線索　%s" % clue(ui, id))
	lines.append("外表　%s" % profile.look)
	var known: Array[String] = known_facts(session, id)
	if not known.is_empty():
		lines.append("已知情報　%d 項" % known.size())
		for text: String in known:
			lines.append("・%s" % text)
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
	# 這一局已經結束，日常的對話不再成立，只看資料。
	if session.state.phase == GameState.Phase.FINISHED:
		%SignButton.hide()
		(%TopBar as TopBar).back_button.grab_focus(true)
		return
	if session.is_signed(artist_id):
		%SignButton.text = "聊一聊"
		%SignButton.icon = context.art.texture("icon_talk")
		%SignButton.pressed.connect(_play.bind(Story.TALK))
	elif session.can_sign(artist_id):
		%SignButton.text = LocationScreen.talks_text(session, artist_id)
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
