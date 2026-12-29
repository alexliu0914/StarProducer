class_name StoryPlayer
extends RefCounted
## 逐步播放一個場景。位置與規則都由 GameSession 持有，這裡只負責把玩家的一個動作走完，並記住顯示到哪裡。
##
## 對外的節點、場景與選項都是副本，每次取得都是新的一份，修改它們不影響正式劇情。
## 開始另一個場景或關閉這一局之後，這個播放器停在原處，不再能改變任何遊戲。

## 目前顯示的節點。場景結束後為 null。不能由外部指定。
var step: Story.Step:
	get:
		return _session.step_copy(_step_id)
	set(_value):
		push_warning("StoryPlayer.step 只能讀取")
## 目前的場景，包含全部節點，只需要 ID 或地點時使用 scene_id 與 place。不能由外部指定。
var scene: Story.Scene:
	get:
		return _session.scene_copy(_scene_id)
	set(_value):
		push_warning("StoryPlayer.scene 只能讀取")
## 結束後要去的畫面，見 Story.EXITS。
var exit: String

var _session: GameSession
var _playback: int
## 目前顯示的節點，場景結束後為空字串。
var _step_id: String
var _scene_id: String
var _place: String
## 這次動作是否有值得保存的進展。
var _has_progress: bool = false


## 只接受場景 ID，內容由這一局的正式劇情取得。
func _init(session: GameSession, first_scene_id: String) -> void:
	_session = session
	_playback = session.start_scene(first_scene_id)
	_arrive()
	_publish()


func scene_id() -> String:
	return _scene_id


## 目前場景發生的地點，見 Story.Scene.place。
func place() -> String:
	return _place


## 重看已經決定的關係選擇時不再詢問，直接沿著當時的路線走。
func is_waiting_for_choice() -> bool:
	return _is_active() and _session.is_waiting_for_choice(_step_id)


## 目前可以選的選項，不含條件不符的。
func options() -> Array[Story.Option]:
	return _session.options_at(_step_id) if _is_active() else [] as Array[Story.Option]


## 等待選擇的節點必須用 choose。回傳是否離開了目前的節點。
func advance() -> bool:
	var has_moved: bool = _go_on()
	_publish()
	return has_moved


## 回傳是否接受。選項的條件可能在顯示之後改變，不接受時停在原處，可以重新取得 options。
func choose(option_id: String) -> bool:
	if not _is_active() or not _session.choose(_step_id, option_id):
		return false
	_has_progress = true
	_arrive()
	_publish()
	return true


## 快轉到下一個選項或場景結束。途中每個節點照常記錄，因此不會遺失狀態。
func skip() -> void:
	while _go_on():
		pass
	_publish()


func _is_active() -> bool:
	return _step_id != "" and _session.is_playing(_playback)


func _go_on() -> bool:
	if not _is_active() or not _session.leave_step(_step_id):
		return false
	_arrive()
	return true


## 略過條件不符的節點，停在下一個要顯示的節點，或場景結束。
func _arrive() -> void:
	while _session.skip_step(_session.current_step_id()):
		pass
	_step_id = _session.current_step_id()
	_has_progress = _session.read_step(_step_id) or _has_progress
	_scene_id = _session.current_scene_id()
	_place = _session.current_place()
	exit = _session.scene_exit()


## 玩家的一個動作可能經過好幾個節點，全部記錄完才通知一次。
func _publish() -> void:
	if _has_progress:
		_has_progress = false
		_session.explored.emit()
