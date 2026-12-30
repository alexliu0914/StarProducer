class_name EndingScreen
extends OutcomeScreen
## 首月結束或破產的提示。可以看人物、存檔或回到標題，不能再安排行程。


func _setup() -> void:
	super()
	(%TopBar as TopBar).show_place(context.art, "結算", "icon_schedule", UiTokens.AMBER)
	var artist_id: String = _session.active_artist_id()
	var words: Array[String] = ReportWords.ending(_outlook, _session.catalog.artists[artist_id].name)
	%TitleLabel.text = words[0]
	%TitleLabel.add_theme_color_override("font_color", UiTokens.PAPER if _outlook.standing() == WeekOutlook.Standing.ENDED else UiTokens.CORAL)
	%StoryLabel.text = words[1]
	%CashLabel.text = "資金 %s 元" % UiTokens.money(_session.state.cash)
	%CashLabel.add_theme_color_override("font_color", UiTokens.CORAL if _outlook.is_in_debt() else UiTokens.PAPER)
	%WeeksLabel.text = "一起努力了 %d 週" % _session.state.week
	(%Radar as RadarChart).setup(_session.catalog.abilities, [RadarChart.Series.create("現在", _session.known_abilities(artist_id), _accent)] as Array[RadarChart.Series])
	%ArtistButton.pressed.connect(_when_ready.bind(go_to.bind(Routes.PROFILE, {"artist": artist_id})))
	%SaveButton.pressed.connect(_when_ready.bind(_save_elsewhere))
	%TitleButton.pressed.connect(_when_ready.bind(ask_to_leave))
	_arrange()
	_show_highlight()
	_ready_at = 0
	%TitleButton.grab_focus(true)


func show_page(page: Control) -> void:
	super(page)
	%Actions.visible = is_at_highlight()
	_refocus()


func _main_button() -> Button:
	return %TitleButton


func _arrange() -> void:
	super()
	%TitleLabel.add_theme_font_size_override("font_size", 46 if _is_roomy() else 36)
	%StoryLabel.add_theme_font_size_override("font_size", UiTokens.SIZE_BODY if _is_roomy() else 24)


func _on_back() -> void:
	if Time.get_ticks_msec() < _ready_at:
		return
	if is_at_highlight():
		ask_to_leave()
	else:
		_show_highlight()
