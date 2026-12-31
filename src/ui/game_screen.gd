class_name GameScreen
extends Control
## 所有畫面的基底：取得共用服務、彈出視窗、返回鍵與換頁要求。
##
## 子畫面覆寫 _setup 建立內容，場景內必須有名為 %SafeArea 的 SafeFrame。

## reset 為真時清空返回紀錄。
signal navigate(route: StringName, params: Dictionary, reset: bool)
## 以新畫面取代目前畫面，返回鍵不會再回到這裡。
signal replaced(route: StringName, params: Dictionary)
signal back_requested

var context: UiContext
var params: Dictionary = {}
var modal: ModalHost = ModalHost.new()
## 換場途中由外殼關閉，避免同一次返回鍵被處理兩次。
var accepts_back: bool = true
## 這次離開是因為結束今天，外殼會改用淡暗再亮起的轉場。
var is_ending_day: bool = false

var _return_focus: Control = null
## 在同一個畫面切換內容之後，在這個時刻之前的操作視為連點的第二下。
var _ready_at: int = 0
## 目前這一次按下是不是在保護時間內開始的。放開時保護可能已經結束，仍然是連點。
var _is_early_press: bool = false

@onready var safe_area: SafeFrame = %SafeArea


func _ready() -> void:
	if context == null:
		context = UiContext.new()
	_share_art(self)
	modal.settings = context.settings
	modal.motion = context.motion
	add_child(modal)
	modal.expose_names(self)
	modal.opened.connect(_on_modal_opened)
	modal.closed.connect(_on_modal_closed)
	_setup()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if modal.is_open():
			go_back()
		elif accepts_back:
			# 通知傳遞途中不能增減節點，因此等傳遞結束再換頁。
			# 能不能返回要在按下時就決定，否則換場恰好在這一格結束時，途中按的返回鍵會生效。
			go_back.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


## 記下每一顆按鈕按下的時刻。內容都建立之後呼叫，並以 _when_ready 執行按鈕的操作。
func _watch_presses() -> void:
	for button: Button in find_children("*", "Button", true, false):
		if not modal.is_ancestor_of(button):
			button.button_down.connect(_note_press)


func _note_press() -> void:
	_is_early_press = Time.get_ticks_msec() < _ready_at


func _when_ready(command: Callable) -> void:
	var is_early: bool = _is_early_press
	_is_early_press = false
	if not is_early and Time.get_ticks_msec() >= _ready_at:
		command.call()


## 建立畫面內容。context 與 params 已可使用。
func _setup() -> void:
	pass


## 沒有彈出視窗時的返回行為。預設回到上一個畫面。
func _on_back() -> void:
	back_requested.emit()


## 返回鍵先關閉彈出視窗。
func go_back() -> void:
	if not accepts_back or modal.is_settling():
		return
	if modal.is_open():
		modal.close()
	else:
		_on_back()


func go_to(route: StringName, next_params: Dictionary = {}) -> void:
	navigate.emit(route, next_params, false)


## 換到新畫面，並從返回紀錄移除目前畫面。
func replace_with(route: StringName, next_params: Dictionary = {}) -> void:
	replaced.emit(route, next_params)


## 前往地點。還沒見過那裡的新人時，先播放相遇。
func visit(location: World.Location) -> void:
	var there: Dictionary = {"location": location.id}
	var session: GameSession = context.service.session
	session.visit(location.artist_id)
	if session.state.phase == GameState.Phase.SCOUTING and not session.knows(location.artist_id, CandidateState.Mark.MET):
		go_to(Routes.DIALOGUE, {"artist": location.artist_id, "action": Story.MEET, "then": there})
	else:
		go_to(Routes.LOCATION, there)


## 先說明再換日，由玩家決定。換日後回到工作室。
func ask_to_end_day() -> void:
	modal.confirm("結束今日探索？", "明天是準備期第 %d 天。\n不會花錢，也不算正式的養成週數。" % (context.state().prep_day + 1), "結束今天", _end_day, "再待一會")


## 今天的進度存不進去時先停下來，由玩家決定。
func _end_day(even_if_unsaved: bool = false) -> void:
	context.service.flush_progress()
	if context.service.has_unsaved_progress() and not even_if_unsaved:
		modal.confirm("今天的進度沒有自動存好", "還沒手動存檔的話，關閉遊戲後就會遺失。\n可以先留下來，到工作室手動存檔。", "仍要結束", _end_day.bind(true), "先留下來")
		return
	context.service.end_day()
	is_ending_day = true
	restart_at(Routes.OFFICE)


## 回到標題之前先補存，並照實說明會不會失去進度。
func ask_to_leave() -> void:
	var service: GameService = context.service
	service.flush_progress()
	var note: String = "還沒存檔的進度會消失。"
	# 確定會失去一週的結果時，預設留下來。
	var is_losing_week: bool = false
	if service.is_progress_saved():
		note = "探索進度已自動保存。\n可以從「讀取存檔」的「探索」繼續。" if service.is_exploring() else "進度已自動保存。\n可以從「讀取存檔」的「自動」繼續。"
	elif service.is_progress_kept():
		note = "目前的進度已經存在其他欄位，不會遺失。"
	elif service.is_in_backup():
		note = "這份進度還在原本欄位的備份裡。\n建議先存到其他欄位。"
	elif service.is_exploring() and not context.state().story.read.is_empty():
		note = "探索進度沒有保存，現在離開就會消失。\n可以先留下來，再手動存檔。"
	elif context.state().phase in [GameState.Phase.REPORT, GameState.Phase.FINISHED]:
		note = "這一週的結果還沒保存，現在離開就會遺失。"
		is_losing_week = true
	modal.confirm("回到標題？", note, "回到標題", restart_at.bind(Routes.TITLE), "留下來", is_losing_week)


## 換到新畫面並清空返回紀錄。
func restart_at(route: StringName, next_params: Dictionary = {}) -> void:
	navigate.emit(route, next_params, true)


func setup_top_bar(bar: TopBar, can_go_back: bool = true) -> void:
	bar.setup(context.art, can_go_back)
	bar.show_state(context.state())
	bar.back_pressed.connect(go_back)
	bar.settings_pressed.connect(modal.show_settings)


func _share_art(node: Node) -> void:
	if node is ArtView:
		(node as ArtView).library = context.art
	elif node is CharacterView:
		(node as CharacterView).library = context.art
	for child: Node in node.get_children():
		_share_art(child)


func _on_modal_opened() -> void:
	# 視窗開著時又換成另一個，焦點會在視窗裡或已經隱藏，仍要回到原本畫面上的按鈕。
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused and not modal.is_ancestor_of(focused):
		_return_focus = focused
	# 避免鍵盤或手把把焦點移到視窗後方，包含安全區以外的按鈕。
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED


func _on_modal_closed() -> void:
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus(true)
	_return_focus = null
