class_name DialogueScreen
extends GameScreen
## 人物對話。點一下先顯示完整句子，再點一下進到下一句。

const CHARACTERS_PER_SECOND: float = 32.0

var location: PrototypeStory.Location

## 還沒播放的步驟。選項的回應會插到最前面。
var _steps: Array = []
var _typing: Tween


func _setup() -> void:
	location = context.story.locations[params["location"]]
	(%Background as ArtView).asset_id = location.background
	%NameLabel.text = context.content.catalog.artists[location.artist_id].name
	%AdvanceButton.pressed.connect(advance)
	%SkipButton.pressed.connect(_skip)
	%AdvanceButton.grab_focus(true)
	_steps = location.dialogue.duplicate()
	_next()


func advance() -> void:
	if _typing and _typing.is_running():
		_typing.kill()
		%LineLabel.visible_ratio = 1.0
	elif not %Choices.visible:
		_next()


func _next() -> void:
	if _steps.is_empty():
		_finish()
		return
	var step: Dictionary = _steps.pop_front()
	if step.has("choices"):
		var labels: Array[String] = []
		for choice: Dictionary in step["choices"]:
			labels.append(choice["label"])
		_offer(labels, func(index: int) -> void:
			_steps = step["choices"][index]["lines"] + _steps
			_next())
		return
	(%Character as CharacterView).show_character(location.artist_id, step["expression"])
	_say(step["text"])


func _say(text: String) -> void:
	var label: Label = %LineLabel
	label.text = text
	_typing = create_tween()
	_typing.tween_property(label, "visible_ratio", 1.0, text.length() / CHARACTERS_PER_SECOND).from(0.0)


func _offer(labels: Array[String], on_pick: Callable) -> void:
	for child: Node in %Choices.get_children():
		%Choices.remove_child(child)
		child.queue_free()
	for index: int in labels.size():
		var button: Button = Button.new()
		button.name = "Choice%d" % index
		button.theme_type_variation = "ChoiceButton"
		button.custom_minimum_size = Vector2(0, UiTokens.TOUCH)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = labels[index]
		button.pressed.connect(func() -> void:
			%Choices.hide()
			_hint_continue(true)
			%AdvanceButton.grab_focus(true)
			on_pick.call(index))
		%Choices.add_child(button)
	%Choices.show()
	_hint_continue(false)
	%SkipButton.visible = not _steps.is_empty()
	(%Choices.get_child(0) as Button).grab_focus(true)


## 只改透明度，保留位置，台詞才不會跟著跳動。
func _hint_continue(shown: bool) -> void:
	%ContinueLabel.modulate.a = 1.0 if shown else 0.0


func _finish() -> void:
	context.prototype.talked[location.id] = true
	_offer(["查看人物資料", "先聊到這裡"], func(index: int) -> void:
		if index == 0:
			go_to(Routes.PROFILE, params)
		else:
			go_back())


## 略過到最後一句，保留結尾的選擇。
func _skip() -> void:
	var last: Dictionary = location.dialogue[-1]
	_steps = []
	%Choices.hide()
	(%Character as CharacterView).show_character(location.artist_id, last["expression"])
	%LineLabel.text = last["text"]
	if _typing:
		_typing.kill()
	%LineLabel.visible_ratio = 1.0
	_finish()
