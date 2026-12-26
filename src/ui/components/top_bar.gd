class_name TopBar
extends HBoxContainer
## 上方資源列：返回、地點、週次、資金與設定。數值只讀取遊戲狀態，不自行計算。

signal back_pressed
signal settings_pressed

var back_button: Button
var settings_button: Button
var place_sign: PlaceSign = PlaceSign.new()
var week_label: Label = Label.new()
var cash_label: Label = Label.new()

var _resources: HBoxContainer = HBoxContainer.new()


func setup(library: ArtLibrary, can_go_back: bool) -> void:
	add_theme_constant_override("separation", 12)
	back_button = _icon_button(library, "BackButton", "icon_back", "返回", back_pressed)
	back_button.visible = can_go_back
	place_sign.hide()
	add_child(place_sign)
	var space: Control = Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(space)
	_resources.add_theme_constant_override("separation", 10)
	for entry: Array in [["icon_week", week_label], ["icon_cash", cash_label]]:
		_resources.add_child(IconView.create(library, entry[0], 36, UiTokens.AMBER))
		var label: Label = entry[1]
		label.theme_type_variation = "EmphasisLabel"
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_resources.add_child(label)
	add_child(_resources)
	settings_button = _icon_button(library, "SettingsButton", "icon_settings", "設定", settings_pressed)


func show_place(library: ArtLibrary, text: String, icon_id: String, accent: Color) -> void:
	place_sign.setup(library, text, icon_id, accent)
	place_sign.show()


func show_state(state: GameState) -> void:
	_resources.visible = state != null
	if state:
		week_label.text = "%s　" % date_text(state)
		cash_label.text = "%s 元" % UiTokens.money(state.cash)


## 簽約前為準備期的日期，之後為養成的週次。
static func date_text(state: GameState) -> String:
	return "準備期 第 %d 天" % state.prep_day if state.phase == GameState.Phase.SCOUTING else "第 %d 週" % state.week


func _icon_button(library: ArtLibrary, node_name: String, icon_id: String, hint: String, target: Signal) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.theme_type_variation = "IconButton"
	button.custom_minimum_size = Vector2(UiTokens.TOUCH, UiTokens.TOUCH)
	button.tooltip_text = hint
	button.icon = library.texture(icon_id)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.add_theme_constant_override("icon_max_width", 48)
	button.pressed.connect(target.emit)
	add_child(button)
	return button
