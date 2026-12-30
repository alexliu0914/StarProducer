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
		[%ArtistButton, "icon_artist", _show_people], [%ScheduleButton, "icon_lock", Callable()], [%EndDayButton, "icon_week", ask_to_end_day],
		[%SaveButton, "icon_save", go_to.bind(Routes.SAVES, {"saving": true})], [%ExploreButton, "icon_map", go_to.bind(Routes.CITY_MAP)],
	]:
		var button: Button = entry[0]
		button.icon = context.art.texture(entry[1])
		if entry[2].is_valid():
			button.pressed.connect(entry[2])
	%ScheduleButton.disabled = true
	# 簽約前還沒有行程可排，換成結束今日探索。
	%ScheduleButton.visible = artist != null
	%EndDayButton.visible = artist == null
	%ExploreButton.grab_focus(true)


func _show_artist_status(session: GameSession) -> void:
	var artist: ArtistState = session.state.artist
	var catalog: Catalog = session.catalog
	(%Portrait as PortraitView).setup(context.art, artist.id)
	%HeadlineLabel.text = catalog.artists[artist.id].name
	var numbers: Array[String] = []
	for ability: String in Abilities.IDS:
		numbers.append("%s %d" % [Abilities.NAMES[ability], artist.abilities[ability]])
	%StatusLabel.text = "%s\n%s　疲勞 %d／100" % ["　".join(numbers.slice(0, 3)), "　".join(numbers.slice(3)), artist.fatigue]
	%RivalLabel.text = "對手　%s簽下了%s" % [context.world.rival, catalog.artists[session.state.rival_id].name]
	%HintLabel.text = "每週行程還沒有開放。現在可以存檔，或和%s聊聊。" % catalog.artists[artist.id].name


## 依探索進度提示下一步。
func _scouting_hint(session: GameSession) -> String:
	var waiting: Array[String] = []
	var ready: Array[String] = []
	var unmet: Array[String] = []
	var tomorrow: bool = false
	for id: String in session.catalog.artists:
		var artist_name: String = session.catalog.artists[id].name
		if not session.knows(id, CandidateState.Mark.MET):
			unmet.append(context.world.location_of(id).name)
		elif context.content.story.has_news(session, id):
			waiting.append(artist_name)
		tomorrow = tomorrow or context.content.story.has_news_tomorrow(session, id)
		if session.can_sign(id):
			ready.append(artist_name)
	if not waiting.is_empty():
		return "%s今天在老地方。去打聲招呼吧。" % "和".join(waiting)
	if not unmet.is_empty():
		return "今晚%s有演出。" % "和".join(unmet)
	if not ready.is_empty():
		return "%s試演過了。可以談簽約%s" % ["和".join(ready), "，也可以改天再聊。" if tomorrow else "了。"]
	return "今天聊得差不多了。結束今天，改天再去找他們。" if tomorrow else "已經聊了很多。可以請他們試演看看。"


func _on_back() -> void:
	context.service.flush_progress()
	var note: String = "還沒存檔的進度會消失。"
	if context.service.is_progress_saved():
		note = "探索進度已自動保存。\n可以從「讀取存檔」的「探索」繼續。" if context.service.is_exploring() else "進度已自動保存。\n可以從「讀取存檔」的「自動」繼續。"
	elif not context.service.is_exploring() and context.service.is_progress_kept():
		note = "目前的進度和讀取的存檔相同，不會遺失。"
	elif context.service.is_exploring() and not context.state().story.read.is_empty():
		note = "探索進度沒有保存，現在離開就會消失。\n可以先留下來，再手動存檔。"
	modal.confirm("回到標題？", note, "回到標題", restart_at.bind(Routes.TITLE), "留下來")


func _show_people() -> void:
	var artist: ArtistState = context.state().artist
	if artist:
		go_to(Routes.PROFILE, {"artist": artist.id})
	else:
		go_to(Routes.CANDIDATES)
