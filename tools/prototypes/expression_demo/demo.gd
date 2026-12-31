extends Control
## 四位藝人的真實表情切換展示。獨立專案，不是遊戲，不讀寫任何檔案，也不碰遊戲的存檔。
##
## 所有切換都在同一個影格完成，刻意沒有淡入淡出，才看得出閃動、殘影與接縫。

const FigurePane = preload("res://figure_pane.gd")

const NEUTRAL: String = "neutral"
const INTERVALS: Array[float] = [0.5, 1.0, 2.0]
const NOTICE: String = "展示原型，不是遊戲畫面"
const HINT: String = "點畫面切換表情，長按或返回鍵恢復介面"
const HINT_SECONDS: float = 2.5
const LONG_PRESS: float = 0.6
## 最差的影格時間只看最近這段時間。
const WINDOW: float = 3.0
const PANEL_WIDTH: float = 312.0
const INK: Color = Color(0.063, 0.086, 0.165, 0.86)
const PAPER: Color = Color("fff4e2")
const ACCENT: Color = Color("e8a24a")

var people: Array[Dictionary] = []
var person_index: int = 0
var expression: String = NEUTRAL
var framing: FigurePane.Framing = FigurePane.Framing.FULL
var background_index: int = 0
var automatic: bool = false
var interval_index: int = 1
var compare: bool = false
var interface_shown: bool = true

var _about: Dictionary
var _backgrounds: Array = []
## 以路徑保存已載入的貼圖。立繪與覆蓋圖在開始時全部載入，第一次切換才不會卡頓。
var _textures: Dictionary[String, Texture2D] = {}
var _elapsed: float = 0.0
var _press_started: float = -1.0
var _hint_left: float = 0.0
var _frames: Array[float] = []
var _info_left: float = 0.0

var _main: FigurePane = FigurePane.new()
var _left: FigurePane = FigurePane.new()
var _right: FigurePane = FigurePane.new()
var _captions: Array[Label] = []
var _panel: PanelContainer = PanelContainer.new()
var _info: Label = Label.new()
var _notice: Label = Label.new()
var _hint: Label = Label.new()
var _person_buttons: Array[Button] = []
var _framing_buttons: Array[Button] = []
var _background_buttons: Array[Button] = []
var _switch_button: Button
var _auto_button: Button
var _interval_button: Button
var _compare_button: Button


func _init() -> void:
	# 點在人物或背景上時，事件要交給 _unhandled_input。
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_about = JSON.parse_string(FileAccess.get_file_as_string("res://demo.json"))
	_read_people()
	_backgrounds = _about["backgrounds"]
	theme = _make_theme()
	for pane: FigurePane in [_main, _left, _right]:
		add_child(pane)
	_left.centered = true
	_right.centered = true
	for index: int in 2:
		_captions.append(_label(26, HORIZONTAL_ALIGNMENT_CENTER))
		add_child(_captions[index])
	_build_panel()
	_notice.text = NOTICE
	for label: Label in [_notice, _hint]:
		_style_label(label, 16, HORIZONTAL_ALIGNMENT_RIGHT)
		add_child(label)
	_hint.text = HINT
	_hint.hide()
	resized.connect(refresh)
	refresh()


func _read_people() -> void:
	var canvas: Vector2 = _vector(_about["canvas"])
	for record: Dictionary in _about["figures"]:
		var area: Array = record["patch"]
		var face: Array = record["face"]
		var person: Dictionary = record.duplicate()
		person["canvas"] = canvas
		person["pivot"] = _vector(_about["pivot"])
		person["patch"] = Rect2(Vector2(area[0], area[1]) / canvas, Vector2(area[2], area[3]) / canvas)
		person["face"] = Rect2(face[0], face[1], face[2], face[3])
		people.append(person)
		for kind: String in ["body", NEUTRAL, record["expression"]]:
			_texture("%s_%s" % [record["id"], kind])


# ---- 操作。自動檢查與按鈕使用相同的函式 ----

func choose_person(index: int) -> void:
	person_index = index
	expression = NEUTRAL
	_elapsed = 0.0
	refresh()


## 普通與核准的表情互換，同一個影格完成。
func switch_expression() -> void:
	expression = person()["expression"] if expression == NEUTRAL else NEUTRAL
	_elapsed = 0.0
	refresh()


func set_automatic(enabled: bool) -> void:
	automatic = enabled
	_elapsed = 0.0
	refresh()


func next_interval() -> void:
	interval_index = (interval_index + 1) % INTERVALS.size()
	_elapsed = 0.0
	refresh()


func choose_framing(value: FigurePane.Framing) -> void:
	framing = value
	refresh()


func choose_background(index: int) -> void:
	background_index = index
	refresh()


func set_compare(enabled: bool) -> void:
	compare = enabled
	refresh()


func show_interface(enabled: bool) -> void:
	interface_shown = enabled
	_hint_left = 0.0 if enabled else HINT_SECONDS
	refresh()


func person() -> Dictionary:
	return people[person_index]


## 人物實際的顏色與透明度。永遠是白色，也就是沒有淡化。
func _figure_tint() -> Color:
	return _main.modulate * _main._figure.modulate


func label_of(name: String) -> String:
	return "普通" if name == NEUTRAL else person()["label"]


## 依目前的狀態重畫。沒有任何動畫，因此呼叫一次就是最後的畫面。
func refresh() -> void:
	var id: String = person()["id"]
	var chosen: Dictionary = _backgrounds[background_index]
	var scene: Texture2D = null if chosen.has("colour") else _texture(chosen["id"])
	var colour: Color = Color(chosen.get("colour", "#000000"))
	var shown: Dictionary = {_main: expression, _left: NEUTRAL, _right: person()["expression"]}
	for pane: FigurePane in shown:
		pane.visible = compare != (pane == _main)
		pane.framing = framing
		pane.set_background(scene, colour)
		pane.show_figure(person(), _texture(id + "_body"), _texture("%s_%s" % [id, shown[pane]]))
	var from: float = _panel_right() if interface_shown else 0.0
	var half: float = (size.x - from) / 2.0
	_main.position = Vector2.ZERO
	_main.size = size
	for index: int in 2:
		var pane: FigurePane = [_left, _right][index]
		pane.position = Vector2(from + half * index, 0.0)
		pane.size = Vector2(half, size.y)
		_captions[index].text = label_of([NEUTRAL, person()["expression"]][index])
		_captions[index].position = Vector2(from + half * index, 14.0)
		_captions[index].size = Vector2(half, 40.0)
		_captions[index].visible = compare
	_panel.visible = interface_shown
	_hint.visible = _hint_left > 0.0
	_place_labels()
	_update_buttons()
	_update_info()


func _process(delta: float) -> void:
	advance(delta)


## 自動交替。與畫面更新分開，才能以固定的時間測試。
func advance(delta: float) -> void:
	_frames.append(delta)
	while _frames.size() > 1 and _sum(_frames) > WINDOW:
		_frames.pop_front()
	if _hint_left > 0.0:
		_hint_left = maxf(0.0, _hint_left - delta)
		_hint.visible = _hint_left > 0.0
	if _press_started >= 0.0:
		_press_started += delta
		if _press_started >= LONG_PRESS:
			_press_started = -1.0
			show_interface(true)
	# 並排時兩種表情都在畫面上，不需要交替。
	if automatic and not compare:
		_elapsed += delta
		if _elapsed >= INTERVALS[interval_index]:
			switch_expression()
	_info_left -= delta
	if _info_left <= 0.0:
		_info_left = 0.5
		_update_info()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_started = -1.0 if interface_shown else 0.0
			if interface_shown and not compare:
				switch_expression()
		elif _press_started >= 0.0:
			_press_started = -1.0
			if not compare:
				switch_expression()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				switch_expression()
			KEY_H:
				show_interface(not interface_shown)
			KEY_ESCAPE:
				_go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _go_back() -> void:
	if interface_shown:
		get_tree().quit()
	else:
		show_interface(true)


func _texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://art/%s.webp" % name)
	return _textures[name]


# ---- 資訊 ----

func info_text() -> String:
	var window: Vector2i = get_window().size
	var pane: FigurePane = _left if compare else _main
	# 畫面單位換成實際像素。
	var pixels: float = pane.scale_of_figure() * window.y / size.y
	var worst: float = 0.0
	for frame: float in _frames:
		worst = maxf(worst, frame)
	var shown: String = "普通／" + label_of(person()["expression"]) if compare else label_of(expression)
	return "\n".join([
		"%s　%s" % [person()["name"], shown],
		"%s %s（%s）" % [person()["expression"], person()["version"], person()["batch"]] if compare or expression != NEUTRAL else "neutral（核准立繪）",
		"%s　立繪 1 像素 = %.2f 螢幕像素" % [FigurePane.VIEWS[framing][0], pixels],
		"螢幕 %d×%d　%s" % [window.x, window.y, _backgrounds[background_index]["label"]],
		"每秒 %d 張　最慢 %.1f 毫秒" % [Engine.get_frames_per_second(), worst * 1000.0],
		"貼圖 %.0f MiB　程式 %.0f MiB" % [Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0],
		"版本 %s" % _about["commit"],
	])


func _update_info() -> void:
	if interface_shown:
		_info.text = info_text()


func _update_buttons() -> void:
	for index: int in _person_buttons.size():
		_person_buttons[index].set_pressed_no_signal(index == person_index)
	for index: int in _framing_buttons.size():
		_framing_buttons[index].set_pressed_no_signal(index == framing)
	for index: int in _background_buttons.size():
		_background_buttons[index].set_pressed_no_signal(index == background_index)
	_switch_button.text = "切換成「%s」" % label_of(person()["expression"] if expression == NEUTRAL else NEUTRAL)
	_switch_button.disabled = compare
	_auto_button.text = "暫停" if automatic else "自動交替"
	_auto_button.set_pressed_no_signal(automatic)
	_auto_button.disabled = compare
	_interval_button.text = "每 %.1f 秒" % INTERVALS[interval_index]
	_compare_button.set_pressed_no_signal(compare)


# ---- 介面 ----

func _build_panel() -> void:
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var persons: GridContainer = _grid(column, 2)
	for index: int in people.size():
		_person_buttons.append(_button(persons, people[index]["name"], choose_person.bind(index), true))
	_switch_button = _button(column, "", switch_expression, false, 60.0)
	_switch_button.add_theme_stylebox_override("normal", _box(ACCENT))
	_switch_button.add_theme_color_override("font_color", Color("2a2030"))
	var timing: GridContainer = _grid(column, 2)
	_auto_button = _button(timing, "", func() -> void: set_automatic(not automatic), true)
	_interval_button = _button(timing, "", next_interval, false)
	var framings: GridContainer = _grid(column, 3)
	for value: FigurePane.Framing in FigurePane.VIEWS:
		_framing_buttons.append(_button(framings, FigurePane.VIEWS[value][0], choose_framing.bind(value), true))
	var scenes: GridContainer = _grid(column, 4)
	for index: int in _backgrounds.size():
		_background_buttons.append(_button(scenes, _backgrounds[index]["label"], choose_background.bind(index), true))
	var others: GridContainer = _grid(column, 2)
	_compare_button = _button(others, "左右並排", func() -> void: set_compare(not compare), true)
	_button(others, "隱藏介面", show_interface.bind(false), false)
	_style_label(_info, 15, HORIZONTAL_ALIGNMENT_LEFT)
	column.add_child(_info)


func _panel_right() -> float:
	return _panel.position.x + PANEL_WIDTH + 24.0


## 避開瀏海與圓角。安全範圍由螢幕像素換算成畫面單位。
func safe_margins() -> Vector4:
	var window: Vector2 = Vector2(get_window().size)
	if not OS.has_feature("mobile") or window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var safe: Rect2 = Rect2(DisplayServer.get_display_safe_area())
	var ratio: Vector2 = size / window
	return Vector4(maxf(0.0, safe.position.x) * ratio.x, maxf(0.0, safe.position.y) * ratio.y, maxf(0.0, window.x - safe.end.x) * ratio.x, maxf(0.0, window.y - safe.end.y) * ratio.y)


func _place_labels() -> void:
	var margins: Vector4 = safe_margins()
	_panel.position = Vector2(margins.x + 12.0, margins.y + 12.0)
	_panel.size = Vector2(PANEL_WIDTH, 0.0)
	for index: int in 2:
		var label: Label = [_notice, _hint][index]
		label.size = Vector2(420.0, 24.0)
		label.position = Vector2(size.x - margins.z - 432.0, size.y - margins.w - 30.0 - 26.0 * index)


func _grid(parent: Control, columns: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	return grid


func _button(parent: Control, text: String, action: Callable, toggles: bool, height: float = 48.0) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.toggle_mode = toggles
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _label(font_size: int, alignment: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	_style_label(label, font_size, alignment)
	return label


func _style_label(label: Label, font_size: int, alignment: HorizontalAlignment) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", PAPER)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override("outline_size", 5)
	label.horizontal_alignment = alignment
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _make_theme() -> Theme:
	var made: Theme = Theme.new()
	made.default_font = load("res://font.otf")
	made.default_font_size = 18
	for state: String in ["normal", "hover", "disabled"]:
		made.set_stylebox(state, "Button", _box(Color(1.0, 1.0, 1.0, 0.12 if state != "disabled" else 0.05)))
	for state: String in ["pressed", "hover_pressed"]:
		made.set_stylebox(state, "Button", _box(Color("6a55b8")))
	made.set_color("font_color", "Button", PAPER)
	made.set_color("font_pressed_color", "Button", PAPER)
	made.set_color("font_hover_color", "Button", PAPER)
	made.set_color("font_hover_pressed_color", "Button", PAPER)
	var panel: StyleBoxFlat = _box(INK)
	panel.set_content_margin_all(12.0)
	made.set_stylebox("panel", "PanelContainer", panel)
	return made


func _box(colour: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(8)
	box.set_content_margin_all(4.0)
	return box


static func _vector(values: Array) -> Vector2:
	return Vector2(values[0], values[1])


static func _sum(values: Array[float]) -> float:
	var total: float = 0.0
	for value: float in values:
		total += value
	return total
