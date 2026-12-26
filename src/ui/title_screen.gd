class_name TitleScreen
extends Control
## 標題畫面。只負責顯示與導覽，不含遊戲規則。

const LARGE_TEXT_SCALE: float = 1.15
const EDGE_MARGIN: int = 24

var settings: SettingsStore = SettingsStore.new()

var _open_panel: Control = null
var _return_focus: Control = null

@onready var _safe_area: MarginContainer = %SafeArea
@onready var _overlay: Control = %Overlay
@onready var _notice_panel: Control = %NoticePanel
@onready var _notice_title: Label = %NoticeTitle
@onready var _notice_body: Label = %NoticeBody
@onready var _notice_close: Button = %NoticeCloseButton
@onready var _settings_panel: Control = %SettingsPanel
@onready var _large_text_button: Button = %LargeTextButton
@onready var _fullscreen_button: Button = %FullscreenButton
@onready var _start_button: Button = %StartButton
@onready var _settings_button: Button = %SettingsButton


func _ready() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version")
	%VersionLabel.text = "版本 %s（P0 開發版）" % version
	_start_button.pressed.connect(_on_start_pressed)
	_settings_button.pressed.connect(_show_panel.bind(_settings_panel, _large_text_button))
	%QuitButton.pressed.connect(_quit)
	_notice_close.pressed.connect(_close_panel)
	%SettingsCloseButton.pressed.connect(_close_panel)
	_large_text_button.pressed.connect(_toggle_large_text)
	_fullscreen_button.pressed.connect(_toggle_fullscreen)
	get_viewport().size_changed.connect(_update_safe_area)

	settings.load_settings()
	_fullscreen_button.visible = not OS.has_feature("mobile")
	_apply_settings()
	_update_safe_area()
	_start_button.grab_focus()

	var catalog: ContentLoader = ContentLoader.load_catalog()
	if catalog.errors.is_empty():
		print("StarProducer %s 啟動完成" % version)
	else:
		push_error("內容資料驗證失敗：%s" % "；".join(catalog.errors))
		_start_button.disabled = true
		_show_notice("資料異常", "遊戲資料未通過檢查，請重新安裝。")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _open_panel != null:
		get_viewport().set_input_as_handled()
		_go_back()


## 返回鍵先關面板，沒有面板時才離開。
func _go_back() -> void:
	if _open_panel != null:
		_close_panel()
	else:
		_quit()


func _quit() -> void:
	get_tree().quit()


func _on_start_pressed() -> void:
	_show_notice("開發中", "首月玩法將在下一階段開放。\n目前版本用來確認專案能在各裝置啟動。")


func _show_notice(title: String, body: String) -> void:
	_notice_title.text = title
	_notice_body.text = body
	_show_panel(_notice_panel, _notice_close)


func _show_panel(panel: Control, first_focus: Control) -> void:
	_return_focus = get_viewport().gui_get_focus_owner()
	_open_panel = panel
	_notice_panel.visible = panel == _notice_panel
	_settings_panel.visible = panel == _settings_panel
	_overlay.show()
	# 避免鍵盤或手把把焦點移到面板後方的選單。
	_safe_area.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	first_focus.grab_focus()


func _close_panel() -> void:
	_open_panel = null
	_overlay.hide()
	_safe_area.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if _return_focus != null:
		_return_focus.grab_focus()


func _toggle_large_text() -> void:
	settings.large_text = not settings.large_text
	_commit_settings()


func _toggle_fullscreen() -> void:
	settings.fullscreen = not settings.fullscreen
	_commit_settings()


func _commit_settings() -> void:
	_apply_settings()
	var error: Error = settings.save_settings()
	if error != OK:
		push_warning("設定無法寫入：%s" % error_string(error))


func _apply_settings() -> void:
	_large_text_button.text = "大字模式：%s" % _on_off(settings.large_text)
	_fullscreen_button.text = "全螢幕：%s" % _on_off(settings.fullscreen)
	get_window().content_scale_factor = LARGE_TEXT_SCALE if settings.large_text else 1.0
	if _fullscreen_button.visible:
		_apply_fullscreen()


## 只在狀態不同時切換，避免把已最大化的視窗縮回去。
func _apply_fullscreen() -> void:
	var window: Window = get_window()
	if settings.fullscreen != (window.mode == Window.MODE_FULLSCREEN):
		window.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED


func _on_off(enabled: bool) -> String:
	return "開" if enabled else "關"


## 避開瀏海與圓角。安全區以實體像素回報，需換算成畫布單位。
func _update_safe_area() -> void:
	var insets: Dictionary[String, float] = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.has_feature("mobile"):
		var window_size: Vector2 = get_window().size
		var safe: Rect2 = DisplayServer.get_display_safe_area()
		var to_canvas: float = get_viewport_rect().size.x / window_size.x
		insets["left"] = safe.position.x * to_canvas
		insets["top"] = safe.position.y * to_canvas
		insets["right"] = (window_size.x - safe.end.x) * to_canvas
		insets["bottom"] = (window_size.y - safe.end.y) * to_canvas
	for side: String in insets:
		_safe_area.add_theme_constant_override("margin_" + side, EDGE_MARGIN + ceili(maxf(insets[side], 0.0)))
