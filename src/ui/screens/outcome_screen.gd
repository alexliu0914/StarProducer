class_name OutcomeScreen
extends GameScreen
## 週報與結束提示的共同部分：人物、切換重點與明細，以及「還沒保存」的處理。
##
## 重點與明細都在同一個畫面裡切換，人物的位置、大小與表情不動，也沒有轉場。
## 重試與另存只寫檔案，不會再結算一次。

## 高度不到這個值時，例如大字模式，縮小字級與間距。
const FULL_HEIGHT: float = 700.0
## 內容由畫面寬度的這個比例開始，避開人物的臉。
const CONTENT_FROM: float = 0.36

var _session: GameSession
var _outlook: WeekOutlook
var _accent: Color
## 切換內容之後，在這個時刻之前的操作視為連點的第二下。
var _ready_at: int = 0
## 由重點點開明細的那一顆按鈕，回來時焦點停在那裡。
var _opened_from: Control


func _setup() -> void:
	_session = context.service.session
	_outlook = _session.settled_outlook()
	var artist_id: String = _session.active_artist_id()
	_accent = context.world.location_of(artist_id).accent
	(%Character as CharacterView).show_character(artist_id, "smile")
	setup_top_bar(%TopBar, false)
	var panel: UnsavedPanel = %UnsavedPanel
	panel.setup(self)
	panel.retried.connect(_when_ready.bind(_retry))
	panel.saving_elsewhere.connect(_when_ready.bind(_save_elsewhere))
	panel.leaving.connect(_when_ready.bind(ask_to_leave))
	%UnsavedButton.add_theme_color_override("font_color", UiTokens.CORAL)
	%UnsavedButton.pressed.connect(_when_ready.bind(show_page.bind(panel)))
	%HighlightButton.pressed.connect(_when_ready.bind(_show_highlight))
	get_viewport().size_changed.connect(_arrange)
	context.service.autosaved.connect(_on_saved)


## 只有一個內容看得到。目前的內容不是重點時，才有「回到重點」。
func show_page(page: Control) -> void:
	if is_at_highlight():
		_opened_from = get_viewport().gui_get_focus_owner()
	_ready_at = Time.get_ticks_msec() + context.motion.guard_msec()
	for other: Control in %Pages.get_children():
		other.visible = other == page
	%HighlightButton.visible = page != %Highlight
	if page == %UnsavedPanel:
		(%UnsavedPanel as UnsavedPanel).show_problem(context.service.last_autosave)
	refresh_unsaved()


## 剛按下的按鈕可能已經隱藏，因此切換之後把焦點放到新內容最主要的按鈕。鍵盤與手把才不會失去位置。
func _refocus() -> void:
	if modal.is_open():
		return
	var wanted: Array[Control] = [%HighlightButton]
	if is_at_highlight():
		wanted.assign([_opened_from, _main_button()])
	elif %UnsavedPanel.visible:
		wanted.assign([(%UnsavedPanel as UnsavedPanel).main_button()])
	for button: Control in wanted:
		if is_instance_valid(button) and button.is_visible_in_tree():
			button.grab_focus(true)
			return


## 這個畫面最主要的按鈕。
func _main_button() -> Button:
	return null


func _show_highlight() -> void:
	show_page(%Highlight)


## 也會因為進入背景或離開前的補存而改變，因此每次存檔都重新判斷。
func _on_saved(_result: SaveResult) -> void:
	if %UnsavedPanel.visible and context.service.is_progress_kept():
		_show_highlight()
	refresh_unsaved()


func is_at_highlight() -> bool:
	return %Highlight.visible


## 任何一個欄位有相同的一份才算保存，不看按鈕按過沒有。
func refresh_unsaved() -> void:
	%UnsavedButton.visible = not context.service.is_progress_kept() and not %UnsavedPanel.visible


func _arrange() -> void:
	var margin: float = safe_area.get_theme_constant("margin_left")
	%Side.custom_minimum_size.x = maxf(get_viewport_rect().size.x * CONTENT_FROM - margin, 0.0)


func _is_roomy() -> bool:
	return get_viewport_rect().size.y >= FULL_HEIGHT


func _when_ready(command: Callable) -> void:
	if Time.get_ticks_msec() >= _ready_at:
		command.call()


func _retry() -> void:
	context.service.autosave()
	if not context.service.is_progress_kept():
		show_page(%UnsavedPanel)


func _save_elsewhere() -> void:
	go_to(Routes.SAVES, {"saving": true, "only_saving": true})


func _add_label(parent: Node, text: String, variation: String, color: Color = UiTokens.PAPER) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
