class_name AppShell
extends Control
## 遊戲外殼：持有共用服務、目前畫面與返回紀錄，並播放換場效果。

var context: UiContext
var screen: GameScreen
## 結束程式。測試時替換，才不會真的關閉。
var quit: Callable

## 還沒告知玩家的自動存檔失敗。
var _save_problem: SaveResult = null
## 探索時每個選擇、排程時每次換頁都可能存檔。同一局在同一個階段的同一個問題提醒過後，成功前不再重複打斷。
var _warned_session: GameSession = null
var _warned_status: SaveResult.Status
## 提醒當時的週次與階段。結算或進入下一週後仍然失敗時，要再提醒一次。
var _warned_stage: Array = []

## 由舊到新的畫面，最後一筆為目前畫面。每筆含 route 與 params。
var _history: Array[Dictionary] = []
## 換場途中不接受新的換頁，也不接受任何操作。
var _changing: bool = false
## 換場途中要求關閉視窗，等新畫面出現後再問。
var _wants_to_close: bool = false

@onready var transition: ScreenTransition = %Transition
@onready var _host: Control = %ScreenHost


func _ready() -> void:
	# 關閉視窗前要先看進度有沒有保存，因此不由引擎直接結束。
	get_tree().auto_accept_quit = false
	if not quit.is_valid():
		quit = get_tree().quit
	if context == null:
		context = UiContext.new()
	_history = [{"route": Routes.TITLE, "params": {}}]
	_make_screen()
	screen.modal.apply_settings()
	if context.service:
		context.service.autosaved.connect(_on_autosaved)


## 轉場層只能擋住觸控。鍵盤與手把在這裡攔下，否則連按確認鍵會操作到剛出現的新畫面，例如覆蓋存檔。
func _input(event: InputEvent) -> void:
	if _changing and not event is InputEventMouse and not event is InputEventScreenTouch and not event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


## 手機切到背景或關閉視窗時，把還沒寫入的進度存下來。必須在通知中寫完，之後可能不會再有下一個畫格。
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and context and context.service:
		context.service.flush_progress()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_close_window()


## 桌面版關閉視窗。補存之後仍然會失去進度時先攔下，由玩家決定。手機進入背景無法攔截，只能補存。
func _close_window() -> void:
	var service: GameService = context.service if context else null
	if service == null or not service.would_lose_progress():
		quit.call()
	elif _changing:
		_wants_to_close = true
	else:
		screen.modal.confirm("進度還沒保存", "%s\n現在關閉，剛才的進度就會遺失。" % SaveWords.problem(service.last_autosave), "仍要關閉", quit, "留下來", true)


func current_route() -> StringName:
	return _history[-1]["route"]


func open(route: StringName, params: Dictionary = {}, reset: bool = false) -> void:
	if _changing:
		return
	var kind: Motion.Kind = Motion.between(current_route(), route)
	if reset:
		_history.clear()
	_history.append({"route": route, "params": params})
	_change_screen(kind)


## 取代目前畫面，返回時會略過它。前一個畫面就是目標時直接回去，不重複堆疊。
func replace(route: StringName, params: Dictionary = {}) -> void:
	if _changing:
		return
	var kind: Motion.Kind = Motion.between(current_route(), route)
	_history.pop_back()
	if _history.is_empty() or _history[-1]["route"] != route or _history[-1]["params"] != params:
		_history.append({"route": route, "params": params})
	_change_screen(kind)


## 沒有上一個畫面時回到標題。
func back() -> void:
	if _changing:
		return
	_history.pop_back()
	if _history.is_empty():
		_history.append({"route": Routes.TITLE, "params": {}})
	_change_screen(Motion.Kind.BACK)


func _change_screen(kind: Motion.Kind) -> void:
	# 簽約後的劇情與排程草稿沒有自己的存檔時機，因此離開任何畫面都是保存點。探索在每次進展時就會寫入。
	if context.service and not context.service.is_exploring():
		context.service.flush_progress()
	_changing = true
	var old: GameScreen = screen
	old.accepts_back = false
	if old.is_ending_day:
		kind = Motion.Kind.END_DAY
	await transition.play(old, _make_screen, _discard.bind(old), kind, context.motion.seconds(kind), context.motion.guard_msec())
	_changing = false
	screen.accepts_back = true
	if _wants_to_close:
		_wants_to_close = false
		_close_window()
	_report_save_problem()


func _make_screen() -> GameScreen:
	screen = (load(Routes.SCENES[current_route()]) as PackedScene).instantiate()
	screen.context = context
	screen.accepts_back = not _changing
	screen.params = _history[-1]["params"]
	screen.navigate.connect(open)
	screen.replaced.connect(replace)
	screen.back_requested.connect(back)
	_host.add_child(screen)
	return screen


func _discard(old: GameScreen) -> void:
	_host.remove_child(old)
	old.queue_free()


## 自動存檔失敗不會中斷遊戲，但必須讓玩家知道並能重試。換場途中先記下，到新畫面再提醒。
func _on_autosaved(result: SaveResult) -> void:
	var playing: GameSession = context.service.session
	if result.status == SaveResult.Status.SAVED:
		_warned_session = null
		_save_problem = null
		return
	var stage: Array = [playing.state.week, playing.state.phase] if playing else []
	if _warned_session == playing and _warned_status == result.status and _warned_stage == stage:
		return
	_warned_session = playing
	_warned_status = result.status
	_warned_stage = stage
	_save_problem = result
	_report_save_problem.call_deferred()


func _report_save_problem() -> void:
	if _save_problem == null or _changing or screen.modal.is_open():
		return
	# 週報與結束提示，以及由它們打開的畫面，自己固定顯示「還沒保存」，不再另外跳視窗。
	if _history.any(func(entry: Dictionary) -> bool: return entry["route"] in [Routes.REPORT, Routes.ENDING]):
		_save_problem = null
		return
	# 那一局已經結束，重試也存不到任何東西。
	if context.service.session == null or context.service.session != _warned_session:
		_save_problem = null
		return
	var problem: SaveResult = _save_problem
	_save_problem = null
	var advice: String = "\n遊戲可以繼續%s。\n現在關閉會遺失剛才的進度。" % ("，也能回工作室手動存檔" if SaveWords.can_save_elsewhere(problem) else "")
	# 再試也不會改變的問題，不請玩家重試。
	if not SaveWords.can_retry(problem):
		screen.modal.notice("自動存檔失敗", SaveWords.problem(problem) + advice)
		return
	screen.modal.confirm("自動存檔失敗", SaveWords.problem(problem) + advice, "重試", _retry_autosave, "先繼續")


func _retry_autosave() -> void:
	_warned_session = null
	if context.service.autosave().status == SaveResult.Status.SAVED:
		screen.modal.notice("存好了", "進度已自動保存。")
