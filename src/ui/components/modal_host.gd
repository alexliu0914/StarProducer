class_name ModalHost
extends ColorRect
## 每個畫面共用的彈出視窗：提示、確認與設定。一次只開一個，返回鍵先關閉它。

signal opened
signal closed

const MIN_BUTTON: Vector2 = Vector2(0, UiTokens.TOUCH)

var settings: SettingsStore

var _notice: PanelContainer
var _title: Label
var _body: Label
var _confirm: Button
var _dismiss: Button
var _settings_panel: PanelContainer
var _large_text: Button
var _fullscreen: Button
var _current: Control = null
var _on_confirm: Callable


func _init() -> void:
	name = "Overlay"
	color = Color(UiTokens.INK, 0.72)
	hide()
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_notice(center)
	_build_settings(center)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fullscreen.visible = not OS.has_feature("mobile")


func is_open() -> bool:
	return _current != null


func notice(title: String, body: String, dismiss: String = "知道了") -> void:
	_fill(title, body, dismiss)
	_confirm.hide()
	_dismiss.theme_type_variation = "PrimaryButton"
	_open(_notice, _dismiss)


## on_confirm 在視窗關閉後執行，因此可以再開下一個視窗。
func confirm(title: String, body: String, accept: String, on_confirm: Callable, dismiss: String = "取消", dangerous: bool = false) -> void:
	_fill(title, body, dismiss)
	_on_confirm = on_confirm
	_confirm.text = accept
	_confirm.theme_type_variation = "DangerButton" if dangerous else "PrimaryButton"
	_confirm.show()
	_dismiss.theme_type_variation = "PanelButton"
	_open(_notice, _dismiss if dangerous else _confirm)


func show_settings() -> void:
	_refresh_settings()
	_open(_settings_panel, _large_text)


func close() -> void:
	_current = null
	hide()
	closed.emit()


## 讓所屬畫面能以 %名稱 取得視窗內的元件。
func expose_names(screen: Control) -> void:
	for node: Node in [self, _notice, _title, _body, _confirm, _dismiss, _settings_panel, _large_text, _fullscreen,
			_settings_panel.find_child("SettingsCloseButton", true, false)]:
		node.owner = screen
		node.unique_name_in_owner = true


func _fill(title: String, body: String, dismiss: String) -> void:
	_title.text = title
	_body.text = body
	_dismiss.text = dismiss


func _open(panel: Control, first_focus: Control) -> void:
	_current = panel
	_notice.visible = panel == _notice
	_settings_panel.visible = panel == _settings_panel
	show()
	opened.emit()
	first_focus.grab_focus(true)


func _accept() -> void:
	var action: Callable = _on_confirm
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
	_dismiss = _button(buttons, "NoticeCloseButton", close)
	_confirm = _button(buttons, "NoticeConfirmButton", _accept)


func _build_settings(parent: Control) -> void:
	_settings_panel = _panel(parent, "SettingsPanel")
	var rows: VBoxContainer = _settings_panel.get_child(0)
	_label(rows, "SettingsTitle", "PanelTitle").text = "設定"
	_large_text = _button(rows, "LargeTextButton", _toggle_large_text)
	_fullscreen = _button(rows, "FullscreenButton", _toggle_fullscreen)
	for toggle: Button in [_large_text, _fullscreen]:
		toggle.theme_type_variation = "PanelButton"
	var done: Button = _button(rows, "SettingsCloseButton", close)
	done.theme_type_variation = "PrimaryButton"
	done.text = "完成"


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
	label.name = label_name
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _button(parent: Control, button_name: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.custom_minimum_size = MIN_BUTTON
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle_large_text() -> void:
	settings.large_text = not settings.large_text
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
	_fullscreen.text = "全螢幕：%s" % ("開" if settings.fullscreen else "關")
