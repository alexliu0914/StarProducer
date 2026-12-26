class_name StoryPlayer
extends RefCounted
## 逐步播放一個場景。決定下一個節點，並透過 GameSession 記錄已讀、選項與效果。

## 目前顯示的節點。場景結束後為 null。
var step: Story.Step
## 結束後要去的畫面，見 Story.EXITS。
var exit: String
var scene: Story.Scene

var _story: Story
var _session: GameSession


func _init(story: Story, session: GameSession, first: Story.Scene) -> void:
	_story = story
	_session = session
	_begin(first)


## 重看已經決定的關係選擇時不再詢問，直接沿著當時的路線走。
func is_waiting_for_choice() -> bool:
	return step != null and not step.options.is_empty() and _session.decided_option(step) == null


## 等待選擇的節點必須用 choose。
func advance() -> void:
	if step == null or is_waiting_for_choice():
		return
	var decided: Story.Option = _session.decided_option(step)
	if decided:
		_leave(decided.next, decided.exit)
	else:
		_leave(step.next, step.exit)


func choose(option_id: String) -> void:
	if not is_waiting_for_choice():
		return
	for option: Story.Option in step.options:
		if option.id == option_id:
			_session.choose(step, option)
			_leave(option.next, option.exit)
			return


## 快轉到下一個選項或場景結束。途中每個節點照常記錄，因此不會遺失狀態。
func skip() -> void:
	while step and not is_waiting_for_choice():
		advance()


func _begin(next_scene: Story.Scene) -> void:
	scene = next_scene
	_enter(0)


func _leave(next: String, next_exit: String) -> void:
	if next_exit:
		exit = next_exit
		step = null
		return
	if next != Story.END:
		for index: int in scene.steps.size():
			if scene.steps[index].id == next:
				_enter(index)
				return
	step = null
	if scene.next_scene:
		_begin(_story.scenes[scene.next_scene])


## 進入節點。需要略過時，直接前往它的下一個節點。
func _enter(index: int) -> void:
	step = scene.steps[index]
	if _is_skipped(index):
		_leave(step.next, step.exit)
		return
	_session.read_step(step)


## 會留下記憶的場景只發生一次，之後都照當時的樣子重演：讀過的照播，當時略過的仍然略過。
## 否則離開再重來時，條件或選擇的改變會讓玩家把每條路線的效果都拿一遍。
func _is_skipped(index: int) -> bool:
	var read: Dictionary[String, bool] = _session.state.story.read
	var was_read: bool = read.has(step.id)
	if step.once and was_read:
		return true
	if scene.is_remembered:
		if was_read:
			return false
		# 劇情只能往後走，後面讀過而這裡沒讀過，代表當時略過了它。
		if scene.steps.slice(index + 1).any(func(later: Story.Step) -> bool: return read.has(later.id)):
			return true
	return not _session.meets(step.when)
