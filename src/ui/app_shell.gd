class_name AppShell
extends Control
## 遊戲外殼：持有共用服務、目前畫面與返回紀錄，並播放換場效果。

var context: UiContext
var screen: GameScreen

## 還沒告知玩家的自動存檔失敗。
var _save_problem: SaveResult = null
## 探索時每個選擇都會存檔。同一局的同一個問題提醒過後，成功前不再重複打斷。
var _warned_session: GameSession = null
var _warned_status: SaveResult.Status

## 由舊到新的畫面，最後一筆為目前畫面。每筆含 route 與 params。
var _history: Array[Dictionary] = []
## 換場途中不接受新的換頁，也不接受任何操作。
var _changing: bool = false

@onready var curtain: Curtain = %Curtain
@onready var _host: Control = %ScreenHost


func _ready() -> void:
	if context == null:
		context = UiContext.new()
	_history = [{"route": Routes.TITLE, "params": {}}]
	_show_current()
	screen.modal.apply_settings()
	if context.service:
		context.service.autosaved.connect(_on_autosaved)


## 幕只能擋住觸控。鍵盤與手把在這裡攔下，否則連按確認鍵會操作到幕後的新畫面，例如覆蓋存檔。
func _input(event: InputEvent) -> void:
	if _changing and not event is InputEventMouse and not event is InputEventScreenTouch and not event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


## 手機切到背景或關閉視窗時，把還沒寫入的探索進度存下來。
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and context and context.service:
		context.service.flush_exploration()


func current_route() -> StringName:
	return _history[-1]["route"]


func open(route: StringName, params: Dictionary = {}, reset: bool = false) -> void:
	if _changing:
		return
	if reset:
		_history.clear()
	_history.append({"route": route, "params": params})
	_change_screen()


## 取代目前畫面，返回時會略過它。前一個畫面就是目標時直接回去，不重複堆疊。
func replace(route: StringName, params: Dictionary = {}) -> void:
	if _changing:
		return
	_history.pop_back()
	if not _history.is_empty() and _history[-1]["route"] == route and _history[-1]["params"] == params:
		_change_screen()
	else:
		open(route, params)


## 沒有上一個畫面時回到標題。
func back() -> void:
	if _changing:
		return
	_history.pop_back()
	if _history.is_empty():
		_history.append({"route": Routes.TITLE, "params": {}})
	_change_screen()


func _change_screen() -> void:
	_changing = true
	screen.accepts_back = false
	await curtain.play(_show_current)
	_changing = false
	screen.accepts_back = true
	_report_save_problem()


func _show_current() -> void:
	if screen:
		_host.remove_child(screen)
		screen.queue_free()
	screen = (load(Routes.SCENES[current_route()]) as PackedScene).instantiate()
	screen.context = context
	screen.accepts_back = not _changing
	screen.params = _history[-1]["params"]
	screen.navigate.connect(open)
	screen.replaced.connect(replace)
	screen.back_requested.connect(back)
	_host.add_child(screen)


## 自動存檔失敗不會中斷遊戲，但必須讓玩家知道並能重試。換場途中先記下，到新畫面再提醒。
func _on_autosaved(result: SaveResult) -> void:
	var playing: GameSession = context.service.session
	if result.status == SaveResult.Status.SAVED:
		_warned_session = null
		_save_problem = null
		return
	if context.service.is_exploring() and _warned_session == playing and _warned_status == result.status:
		return
	_warned_session = playing
	_warned_status = result.status
	_save_problem = result
	_report_save_problem.call_deferred()


func _report_save_problem() -> void:
	if _save_problem == null or _changing or screen.modal.is_open():
		return
	# 那一局已經結束，重試也存不到任何東西。
	if context.service.session == null or context.service.session != _warned_session:
		_save_problem = null
		return
	var reason: String = SavesScreen.SAVE_PROBLEMS[_save_problem.status]
	_save_problem = null
	screen.modal.confirm("自動存檔失敗", reason + "\n遊戲可以繼續，也能回工作室手動存檔。\n現在關閉會遺失剛才的進度。", "重試", _retry_autosave, "先繼續")


func _retry_autosave() -> void:
	_warned_session = null
	if context.service.autosave().status == SaveResult.Status.SAVED:
		screen.modal.notice("存好了", "進度已自動保存。")
