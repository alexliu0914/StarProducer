class_name AppShell
extends Control
## 遊戲外殼：持有共用服務、目前畫面與返回紀錄，並播放換場效果。

var context: UiContext
var screen: GameScreen

## 由舊到新的畫面，最後一筆為目前畫面。每筆含 route 與 params。
var _history: Array[Dictionary] = []

@onready var curtain: Curtain = %Curtain
@onready var _host: Control = %ScreenHost


func _ready() -> void:
	if context == null:
		context = UiContext.new()
	_history = [{"route": Routes.TITLE, "params": {}}]
	_show_current()
	screen.modal.apply_settings()


func current_route() -> StringName:
	return _history[-1]["route"]


func open(route: StringName, params: Dictionary = {}, reset: bool = false) -> void:
	if reset:
		_history.clear()
	_history.append({"route": route, "params": params})
	_change_screen()


## 沒有上一個畫面時回到標題。
func back() -> void:
	_history.pop_back()
	if _history.is_empty():
		_history.append({"route": Routes.TITLE, "params": {}})
	_change_screen()


func _change_screen() -> void:
	screen.accepts_back = false
	curtain.play(_show_current)


func _show_current() -> void:
	if screen:
		_host.remove_child(screen)
		screen.queue_free()
	screen = (load(Routes.SCENES[current_route()]) as PackedScene).instantiate()
	screen.context = context
	screen.params = _history[-1]["params"]
	screen.navigate.connect(open)
	screen.back_requested.connect(back)
	_host.add_child(screen)
	# 標題畫面的版本文字已經註明是原型。
	%PrototypeTag.visible = current_route() != Routes.TITLE
