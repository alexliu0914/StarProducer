class_name CandidatesScreen
extends GameScreen
## 並排比較兩位新人目前已知的資訊。

var _ids: Array[String] = []


func _setup() -> void:
	setup_top_bar(%TopBar)
	(%TopBar as TopBar).show_place(context.art, "新人筆記", "icon_artist", UiTokens.AMBER)
	_ids = context.content.catalog.artists.keys()
	for index: int in _ids.size():
		_fill(%Columns.get_child(index), _ids[index])
	# 兩欄的文字區也能取得焦點，因此明確指定左右方向鍵在兩位新人之間移動。
	var first: Button = %Columns.get_child(0).get_node("Button")
	var second: Button = %Columns.get_child(1).get_node("Button")
	first.focus_neighbor_right = first.get_path_to(second)
	second.focus_neighbor_left = second.get_path_to(first)
	first.grab_focus(true)


func _fill(column: Control, id: String) -> void:
	var session: GameSession = context.service.session
	var location: World.Location = context.world.location_of(id)
	var met: bool = session.knows(id, CandidateState.Mark.MET)
	var button: Button = column.get_node("Button")
	(column.get_node("Head/Portrait") as PortraitView).setup(context.art, id if met else "")
	column.get_node("Head/Names/NameLabel").text = session.catalog.artists[id].name if met else "？？？"
	column.get_node("Head/Names/StageLabel").text = stage_text(session, id)
	(column.get_node("Head/Names/StageLabel") as Label).add_theme_color_override("font_color", location.accent)
	if met:
		var known: int = ProfileScreen.known_facts(session, id).size()
		var lines: Array[String] = [ProfileScreen.role_text(context, id), "線索　%s" % ProfileScreen.clue(context, id)]
		lines.append("已知情報　%s" % ("%d 項" % known if known else ProfileScreen.HIDDEN))
		var impression: String = context.content.story.impression_of(session, id)
		if impression:
			lines.append(impression)
		column.get_node("Notes/Facts").text = "\n".join(lines)
		button.text = "看資料"
		button.pressed.connect(go_to.bind(Routes.PROFILE, {"artist": id}))
	else:
		column.get_node("Notes/Facts").text = "聽說%s今晚有演出。去看看是誰吧。" % location.name
		button.text = "去%s" % location.name
		button.pressed.connect(visit.bind(location))
	for ability: String in Abilities.IDS:
		var meter: StatMeter = StatMeter.new()
		meter.name = "Meter_%s" % ability
		meter.make_compact()
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.setup(StatMeter.ABILITY_NAMES[ability], session.known_ability(id, ability), location.accent)
		column.get_node("Abilities").add_child(meter)


## 目前進展。觀察與交談沒有先後，因此分開顯示。
static func stage_text(session: GameSession, id: String) -> String:
	if session.is_signed(id):
		return "已簽約"
	if session.is_rival(id):
		return "已加入競爭公司"
	if session.can_sign(id):
		var talks: ContractTalks = session.state.candidates[id].talks
		# 還沒聽到條件，或對方不願意談的時候，不顯示分成。
		if session.is_negotiating(id):
			return "合約談到公司 %d%%" % talks.offer()
		if not talks.is_closed() or session.is_refused(id):
			return "試演完成，可以談簽約"
		return "合約沒有談成，隔天可以重談" if talks.moves[-1].day == session.state.prep_day else "合約沒有談成，可以重新談"
	var done: Array[String] = []
	if session.knows(id, CandidateState.Mark.OBSERVED):
		done.append("觀察過")
	if session.knows(id, CandidateState.Mark.TALKED):
		done.append("聊過")
	if not done.is_empty():
		return "、".join(done)
	return "見過一面" if session.knows(id, CandidateState.Mark.MET) else "尚未遇見"
