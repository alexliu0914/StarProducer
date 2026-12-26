class_name OfficeScreen
extends GameScreen
## 經紀公司主畫面。所有功能由這裡出發。


func _setup() -> void:
	var bar: TopBar = %TopBar
	setup_top_bar(bar)
	bar.show_place(context.art, context.story.studio.name, context.story.studio.icon, context.story.studio.accent)
	var state: GameState = context.state()
	var artist: ArtistState = state.artist if state else null
	if artist:
		%HeadlineLabel.text = "%s 在練習室等你" % context.content.catalog.artists[artist.id].name
		%HintLabel.text = "行程安排會在之後的版本開放。"
	else:
		%HeadlineLabel.text = "還沒有簽下任何人"
		%HintLabel.text = "今晚河岸廣場和小劇場都有演出。"
	for entry: Array in [
		[%ArtistButton, "icon_artist", _show_artist], [%ScheduleButton, "icon_lock", Callable()],
		[%SaveButton, "icon_save", go_to.bind(Routes.SAVES, {"saving": true})], [%ExploreButton, "icon_map", go_to.bind(Routes.CITY_MAP)],
	]:
		var button: Button = entry[0]
		button.icon = context.art.texture(entry[1])
		if entry[2].is_valid():
			button.pressed.connect(entry[2])
	%ScheduleButton.disabled = true
	%ExploreButton.grab_focus(true)


func _on_back() -> void:
	modal.confirm("回到標題？", "還沒存檔的進度會消失。", "回到標題", restart_at.bind(Routes.TITLE), "留下來")


func _show_artist() -> void:
	var artist: ArtistState = context.state().artist if context.state() else null
	if artist == null:
		modal.notice("還沒有藝人", "先到城市裡走走，找到想合作的人。")
		return
	for location: PrototypeStory.Location in context.story.locations.values():
		if location.artist_id == artist.id:
			go_to(Routes.PROFILE, {"location": location.id})
