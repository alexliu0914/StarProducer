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
	context.service.flush_exploration()
	if context.service.has_unsaved_exploration() and not even_if_unsaved:
		modal.confirm("今天的進度沒有自動存好", "還沒手動存檔的話，關閉遊戲後就會遺失。\n可以先留下來，到工作室手動存檔。", "仍要結束", _end_day.bind(true), "先留下來")
		return
	context.service.end_day()
	is_ending_day = true
	restart_at(Routes.OFFICE)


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
	_return_focus = get_viewport().gui_get_focus_owner()
	# 避免鍵盤或手把把焦點移到視窗後方，包含安全區以外的按鈕。
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED


func _on_modal_closed() -> void:
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_return_focus):
		_return_focus.grab_focus(true)
