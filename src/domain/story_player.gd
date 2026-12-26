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
	if _is_skipped(step):
		_remember_skip(step)
		_leave(step.next, step.exit)
		return
	var has_progress: bool = _session.read_step(step)
	if step.options.is_empty():
		_decide_following(step)
	if has_progress:
		_session.explored.emit()


## 會留下記憶的場景只發生一次，之後都照當時的樣子重演：讀過的照播，當時略過的仍然略過。
## 否則離開再重來時，條件或選擇的改變會讓玩家把每條路線的效果都拿一遍。
func _is_skipped(candidate: Story.Step) -> bool:
	var progress: StoryProgress = _session.state.story
	var was_read: bool = progress.read.has(candidate.id)
	if candidate.once and was_read:
		return true
	if scene.is_remembered and (was_read or progress.skipped.has(candidate.id)):
		return not was_read
	return not _session.meets(candidate.when)


## 顯示一句時，就決定後面接著要略過哪些。玩家在這裡離開再回來，不會因為情況改變而多看到另一種說法。
func _decide_following(shown: Story.Step) -> void:
	var following: Story.Step = _find(shown.next)
	while scene.is_remembered and following and not _session.state.story.read.has(following.id) and _is_skipped(following):
		_remember_skip(following)
		following = _find(following.next)


func _remember_skip(skipped: Story.Step) -> void:
	if scene.is_remembered and not _session.state.story.read.has(skipped.id):
		_session.skip_step(skipped)


## 場景結束或前往其他畫面時為 null。
func _find(id: String) -> Story.Step:
	for candidate: Story.Step in scene.steps:
		if candidate.id == id:
			return candidate
	return null
