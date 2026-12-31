class_name ModalHost
extends ColorRect
## 每個畫面共用的彈出視窗：提示、確認與設定。一次只開一個，返回鍵先關閉它。

signal opened
signal closed

const MIN_BUTTON: Vector2 = Vector2(0, UiTokens.TOUCH)
const HISTORY_SIZE: Vector2 = Vector2(860, 380)
## 標題、按鈕與外框占用的高度，加上與畫面邊緣的距離。
const HISTORY_CHROME: float = 290.0

var settings: SettingsStore
var motion: Motion

var _notice: PanelContainer
var _title: Label
var _body: Label
var _confirm: Button
var _dismiss: Button
var _settings_panel: PanelContainer
var _large_text: Button
var _fullscreen: Button
var _text_speed: Button
var _transitions: Button
var _history_panel: PanelContainer
var _history_lines: VBoxContainer
var _history_scroll: ScrollText
var _current: Control = null
var _on_confirm: Callable
## 按下取消按鈕之後執行。返回鍵只關閉視窗，不執行。
var _on_dismiss: Callable
var _center: CenterContainer = CenterContainer.new()
var _fade: Tween
## 剛開啟時，在這個時刻之前的確認視為連點的第二下，不執行。
var _settle_until: int = 0
## 目前這一次按下是不是在上面的時刻之前開始的。
var _is_early_press: bool = false


func _init() -> void:
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	name = "Overlay"
	color = Color(UiTokens.INK, 0.72)
	hide()
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_notice(_center)
	_build_settings(_center)
	_build_history(_center)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fullscreen.visible = not OS.has_feature("mobile")


func is_open() -> bool:
	return _current != null


## 已經關閉，但還在擋住連點。
func is_settling() -> bool:
	return _current == null and visible


func _input(event: InputEvent) -> void:
	if is_settling() and not event is InputEventMouse and not event is InputEventScreenTouch and not event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func notice(title: String, body: String, dismiss: String = "知道了") -> void:
	_fill(title, body, dismiss)
	_confirm.hide()
	_dismiss.theme_type_variation = "PrimaryButton"
	_open(_notice, _dismiss)


## on_confirm 在視窗關閉後執行，因此可以再開下一個視窗。
func confirm(title: String, body: String, accept: String, on_confirm: Callable, dismiss: String = "取消", dangerous: bool = false, on_dismiss: Callable = Callable()) -> void:
	_fill(title, body, dismiss)
	_on_dismiss = on_dismiss
	_on_confirm = on_confirm
	_confirm.text = accept
	_confirm.theme_type_variation = "DangerButton" if dangerous else "PrimaryButton"
	_confirm.show()
	_dismiss.theme_type_variation = "PanelButton"
	_open(_notice, _dismiss if dangerous else _confirm)


func show_settings() -> void:
	_refresh_settings()
	_open(_settings_panel, _large_text)


## 回顧最近的台詞，從最新的一句開始看。
func show_history(history: DialogueHistory) -> void:
	for child: Node in _history_lines.get_children():
		_history_lines.remove_child(child)
		child.queue_free()
	for line: DialogueHistory.Line in history.lines:
		var label: Label = _label(_history_lines, "", "PanelLabel")
		label.text = "%s：%s" % [line.speaker, line.text] if line.speaker else line.text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(HISTORY_SIZE.x - 40.0, 0)
	_history_scroll.custom_minimum_size.y = minf(HISTORY_SIZE.y, size.y - HISTORY_CHROME)
	_open(_history_panel, _history_panel.find_child("HistoryCloseButton", true, false))
	# 內容排版後才知道總高度。
	await get_tree().process_frame
	if is_instance_valid(_history_scroll):
		_history_scroll.scroll_vertical = int(_history_scroll.get_v_scroll_bar().max_value)


## 立即關閉，畫面上再淡出。保護時間內仍擋住觸控、按鍵與返回鍵，連點的第二下才不會落在後面的畫面。
func close() -> void:
	_current = null
	_center.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_fade_to(0.0)
	closed.emit()


func _fade_to(alpha: float) -> void:
	if _fade:
		_fade.kill()
	var seconds: float = motion.seconds(Motion.Kind.WINDOW)
	var blocked: float = motion.guard_msec() / 1000.0 - seconds if alpha <= 0.0 else 0.0
	if seconds <= 0.0:
		modulate.a = alpha
	if seconds <= 0.0 and blocked <= 0.0:
		visible = alpha > 0.0
		return
	_fade = create_tween()
	if seconds > 0.0:
		_fade.tween_property(self, "modulate:a", alpha, seconds)
	if alpha <= 0.0:
		_fade.tween_interval(maxf(blocked, 0.0))
		_fade.tween_callback(hide)


## 讓所屬畫面能以 %名稱 取得視窗內的元件。
func expose_names(screen: Control) -> void:
	for node: Node in [self, _notice, _title, _body, _confirm, _dismiss, _settings_panel, _large_text, _fullscreen, _text_speed, _transitions,
			_settings_panel.find_child("SettingsCloseButton", true, false), _history_panel, _history_lines,
			_history_panel.find_child("HistoryCloseButton", true, false)]:
		node.owner = screen
		node.unique_name_in_owner = true


func _fill(title: String, body: String, dismiss: String) -> void:
	_title.text = title
	_body.text = body
	_dismiss.text = dismiss
	_on_dismiss = Callable()


func _open(panel: Control, first_focus: Control) -> void:
	_current = panel
	_notice.visible = panel == _notice
	_settings_panel.visible = panel == _settings_panel
	_history_panel.visible = panel == _history_panel
	if not visible:
		modulate.a = 0.0
	show()
	_center.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_settle_until = Time.get_ticks_msec() + motion.guard_msec()
	_fade_to(1.0)
	opened.emit()
	first_focus.grab_focus(true)


## 只有一個按鈕的通知是在說明結果，取消之後另有動作的確認也必須先看到，剛出現時的連點不可直接關掉。
## 其他的取消與返回鍵仍立即生效。
func _dismiss_notice() -> void:
	var is_guarded: bool = not _confirm.visible or _on_dismiss.is_valid()
	if not is_open() or is_guarded and _is_too_early():
		return
	var action: Callable = _on_dismiss
	close()
	if action.is_valid():
		action.call()


## 在保護時間內按下的，放開時即使保護已經結束，仍然是連點。
func _is_too_early() -> bool:
	var is_early: bool = _is_early_press
	_is_early_press = false
	return is_early or Time.get_ticks_msec() < _settle_until


func _accept() -> void:
	# 視窗已經關閉、或同一次確認已經執行過時不再執行，連點才不會做兩次。
	if not is_open() or not _on_confirm.is_valid() or _is_too_early():
		return
	var action: Callable = _on_confirm
	_on_confirm = Callable()
	close()
	action.call()


func _build_notice(parent: Control) -> void:
	_notice = _panel(parent, "NoticePanel")
	var rows: VBoxContainer = _notice.get_child(0)
	_title = _label(rows, "NoticeTitle", "PanelTitle")
	_body = _label(rows, "NoticeBody", "PanelLabel")
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(600, 0)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	rows.add_child(buttons)
	_dismiss = _button(buttons, "NoticeCloseButton", _dismiss_notice)
	_confirm = _button(buttons, "NoticeConfirmButton", _accept)


func _build_settings(parent: Control) -> void:
	_settings_panel = _panel(parent, "SettingsPanel")
	var rows: VBoxContainer = _settings_panel.get_child(0)
	_label(rows, "SettingsTitle", "PanelTitle").text = "設定"
	# 兩欄，大字模式才放得下。
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	rows.add_child(grid)
	_large_text = _button(grid, "LargeTextButton", _toggle_large_text)
	_text_speed = _button(grid, "TextSpeedButton", _cycle_text_speed)
	_transitions = _button(grid, "TransitionsButton", _toggle_transitions)
	_fullscreen = _button(grid, "FullscreenButton", _toggle_fullscreen)
	for toggle: Button in [_large_text, _text_speed, _transitions, _fullscreen]:
		toggle.theme_type_variation = "PanelButton"
	var done: Button = _button(rows, "SettingsCloseButton", close)
	done.theme_type_variation = "PrimaryButton"
	done.text = "完成"


func _build_history(parent: Control) -> void:
	_history_panel = _panel(parent, "HistoryPanel")
	var rows: VBoxContainer = _history_panel.get_child(0)
	_label(rows, "HistoryTitle", "PanelTitle").text = "對話紀錄"
	_history_scroll = ScrollText.new()
	_history_scroll.name = "HistoryScroll"
	_history_scroll.custom_minimum_size = HISTORY_SIZE
	rows.add_child(_history_scroll)
	_history_lines = VBoxContainer.new()
	_history_lines.name = "HistoryLines"
	_history_lines.add_theme_constant_override("separation", 14)
	_history_scroll.add_child(_history_lines)
	var done: Button = _button(rows, "HistoryCloseButton", close)
	done.theme_type_variation = "PrimaryButton"
	done.text = "回到對話"


func _panel(parent: Control, panel_name: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.custom_minimum_size = Vector2(680, 0)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 20)
	panel.add_child(rows)
	parent.add_child(panel)
	return panel


func _label(parent: Control, label_name: String, variation: String) -> Label:
	var label: Label = Label.new()
	if label_name:
		label.name = label_name
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _button(parent: Control, button_name: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.custom_minimum_size = MIN_BUTTON
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.button_down.connect(func() -> void: _is_early_press = Time.get_ticks_msec() < _settle_until)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle_large_text() -> void:
	settings.large_text = not settings.large_text
	_commit_settings()


func _cycle_text_speed() -> void:
	settings.text_speed = (settings.text_speed + 1) % SettingsStore.TEXT_SPEEDS.size()
	_commit_settings()


func _toggle_transitions() -> void:
	settings.soft_transitions = not settings.soft_transitions
	_commit_settings()


func _toggle_fullscreen() -> void:
	settings.fullscreen = not settings.fullscreen
	_commit_settings()


func _commit_settings() -> void:
	apply_settings()
	var error: Error = settings.save_settings()
	if error != OK:
		push_warning("設定無法寫入：%s" % error_string(error))


func apply_settings() -> void:
	_refresh_settings()
	get_window().content_scale_factor = UiTokens.LARGE_TEXT_SCALE if settings.large_text else 1.0
	if OS.has_feature("mobile"):
		return
	# 只在狀態不同時切換，避免把已最大化的視窗縮回去。
	var window: Window = get_window()
	if settings.fullscreen != (window.mode == Window.MODE_FULLSCREEN):
		window.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED


func _refresh_settings() -> void:
	_large_text.text = "大字模式：%s" % ("開" if settings.large_text else "關")
	_text_speed.text = "文字速度：%s" % SettingsStore.TEXT_SPEEDS[settings.text_speed][0]
	_transitions.text = "轉場效果：%s" % ("柔和" if settings.soft_transitions else "關閉")
	_fullscreen.text = "全螢幕：%s" % ("開" if settings.fullscreen else "關")
