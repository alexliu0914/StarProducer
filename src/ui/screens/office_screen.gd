class_name OfficeScreen
extends GameScreen
## 經紀公司主畫面。所有功能由這裡出發。


func _setup() -> void:
	var bar: TopBar = %TopBar
	setup_top_bar(bar)
	bar.show_place(context.art, context.world.studio.name, context.world.studio.icon, context.world.studio.accent)
	var session: GameSession = context.service.session
	var artist: ArtistState = session.state.artist
	%Portrait.visible = artist != null
	%StatusLabel.visible = artist != null
	%RivalLabel.visible = artist != null
	if artist:
		_show_artist_status(session)
	else:
		%HeadlineLabel.text = "還沒有簽下任何人"
		%HintLabel.text = _scouting_hint(session)
	%ArtistButton.text = "藝人" if artist else "新人"
	for entry: Array in [
		[%ArtistButton, "icon_artist", _show_people], [%ScheduleButton, "icon_lock", Callable()],
		[%SaveButton, "icon_save", go_to.bind(Routes.SAVES, {"saving": true})], [%ExploreButton, "icon_map", go_to.bind(Routes.CITY_MAP)],
	]:
		var button: Button = entry[0]
		button.icon = context.art.texture(entry[1])
		if entry[2].is_valid():
			button.pressed.connect(entry[2])
	%ScheduleButton.disabled = true
	%ExploreButton.grab_focus(true)


func _show_artist_status(session: GameSession) -> void:
	var artist: ArtistState = session.state.artist
	var catalog: Catalog = session.catalog
	(%Portrait as PortraitView).setup(context.art, artist.id)
	%HeadlineLabel.text = catalog.artists[artist.id].name
	var numbers: Array[String] = []
	for ability: String in Catalog.ABILITIES:
		numbers.append("%s %d" % [StatMeter.ABILITY_NAMES[ability], artist.abilities[ability]])
	%StatusLabel.text = "%s　疲勞 %d／100" % ["　".join(numbers), artist.fatigue]
	%RivalLabel.text = "對手　%s簽下了%s" % [context.world.rival, catalog.artists[session.state.rival_id].name]
	%HintLabel.text = "每週行程還沒有開放。現在可以存檔，或和%s聊聊。" % catalog.artists[artist.id].name


## 依探索進度提示下一步。
func _scouting_hint(session: GameSession) -> String:
	var ready: Array[String] = []
	var met: int = 0
	for id: String in session.catalog.artists:
		met += int(session.knows(id, CandidateState.Mark.MET))
		if session.can_sign(id):
			ready.append(session.catalog.artists[id].name)
	if not ready.is_empty():
		return "%s試演過了。可以談簽約，也可以再比較看看。" % "和".join(ready)
	return "今晚河岸廣場和小劇場都有演出。" if met == 0 else "多聊幾句，再請對方試演一次。"


func _on_back() -> void:
	context.service.flush_exploration()
	var note: String = "還沒存檔的進度會消失。"
	if context.service.is_exploration_saved():
		note = "探索進度已自動保存。\n可以從「讀取存檔」的「探索」繼續。"
	elif context.service.is_exploring() and not context.state().story.read.is_empty():
		note = "探索進度沒有保存，現在離開就會消失。\n可以先留下來，再手動存檔。"
	modal.confirm("回到標題？", note, "回到標題", restart_at.bind(Routes.TITLE), "留下來")


func _show_people() -> void:
	var artist: ArtistState = context.state().artist
	if artist:
		go_to(Routes.PROFILE, {"artist": artist.id})
	else:
		go_to(Routes.CANDIDATES)
