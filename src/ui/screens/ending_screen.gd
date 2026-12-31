class_name EndingScreen
extends OutcomeScreen
## 首月結束或破產的提示。可以看人物、存檔或回到標題，不能再安排行程。


## 段落之間的分隔，與一段之內的換行不同，段落之間才會多空一點。
const PARAGRAPH: String = "\u2029"

## 每段一行。
var _story: String


func _setup() -> void:
	super()
	(%TopBar as TopBar).show_place(context.art, "結算", "icon_schedule", UiTokens.AMBER)
	var artist_id: String = _session.active_artist_id()
	var words: ReportWords.Ending = ReportWords.ending(_outlook, _session.catalog.artists[artist_id].name, _session.has_trained())
	%KindLabel.text = words.kind
	%KindLabel.add_theme_color_override("font_color", UiTokens.CORAL if _outlook.is_bankrupt else UiTokens.AMBER_LIGHT)
	%TitleLabel.text = words.title
	_story = words.story
	(%StoryLabel as Label).paragraph_separator = PARAGRAPH
	%StoryLabel.resized.connect(_write_story)
	%NoticeTag.visible = words.has_more
	for radar: RadarChart in [%Radar, %PageRadar]:
		radar.setup(_session.catalog.abilities, [RadarChart.Series.create("現在", _session.known_abilities(artist_id), _accent)] as Array[RadarChart.Series])
	%AbilityButton.pressed.connect(_when_ready.bind(show_page.bind(%Abilities)))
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
	%TitleLabel.add_theme_font_size_override("font_size", 46 if _is_roomy() else 40)
	%Words.add_theme_constant_override("separation", 12 if _is_roomy() else 6)
	%StoryLabel.add_theme_constant_override("paragraph_spacing", 10 if _is_roomy() else 4)
	_write_story()
	# 大字模式並排放不下故事，不縮小字體，把雷達圖移到另外一頁。
	%Radar.visible = _is_roomy()
	%AbilityButton.visible = not _is_roomy()
	if _is_roomy() and %Abilities.visible:
		_show_highlight()


## 寬度改變時依標點重新換行。文字的長度不影響寬度，因此不會重複觸發。
func _write_story() -> void:
	var label: Label = %StoryLabel
	var lines: PackedStringArray = []
	for paragraph: String in _story.split("\n"):
		lines.append(PhraseWrap.wrap(paragraph, label.get_theme_font("font"), label.get_theme_font_size("font_size"), label.size.x))
	label.text = PARAGRAPH.join(lines)


func _on_back() -> void:
	if Time.get_ticks_msec() < _ready_at:
		return
	if is_at_highlight():
		ask_to_leave()
	else:
		_show_highlight()
