class_name DialogueScreen
extends GameScreen
## 播放一段劇情。點一下先顯示完整句子，再點一下前進。流程與狀態都由 StoryPlayer 決定。
##
## 參數 artist 與 action 指定場景。then 為相遇後要前往的地點。

## 選項的間距。四個選項在大字模式下要收緊才放得下，觸控高度不變。
const CHOICE_GAP: int = 10
const TIGHT_CHOICE_GAP: int = 2

var artist_id: String

var _player: StoryPlayer
var _typing: Tween
var _values: Dictionary = {}
## 目前這一句在這次顯示之前就讀過，可以快轉。
var _was_read: bool = false


func _setup() -> void:
	artist_id = params["artist"]
	var session: GameSession = context.service.session
	var story: Story = context.content.story
	%AdvanceButton.pressed.connect(advance)
	%SkipButton.pressed.connect(_skip)
	%HistoryButton.pressed.connect(func() -> void: modal.show_history(context.history))
	%AdvanceButton.grab_focus(true)
	_values = {
		"age": session.catalog.artists[artist_id].age,
		"rival": context.world.rival,
		"other": session.catalog.artists[session.other_artist(artist_id)].name,
		"last": DayWords.ago(session.days_since_visit(artist_id)),
	}
	_player = StoryPlayer.new(story, session, story.scene_for(session, artist_id, params["action"]))
	# 換場途中不能再換頁，因此沒有任何台詞的場景等玩家點一下才離開。
	if _player.step:
		_show_step()


func advance() -> void:
	if _typing and _typing.is_running():
		_typing.kill()
		%LineLabel.visible_ratio = 1.0
	elif not _player.is_waiting_for_choice():
		_player.advance()
		_show_step()


## 快轉讀過的台詞，停在第一句沒讀過的，或需要選擇的地方。
func _skip() -> void:
	while _player.step and _was_read and not _player.is_waiting_for_choice():
		_player.advance()
		_note_step()
	_present_step()
	if _player.step:
		_finish_typing()


func _finish_typing() -> void:
	if _typing:
		_typing.kill()
	%LineLabel.visible_ratio = 1.0


## 換場、切到背景或關閉時，把已讀紀錄寫入。
func _notification(what: int) -> void:
	if what in [NOTIFICATION_EXIT_TREE, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and context:
		context.read_log.save()


func _show_step() -> void:
	_note_step()
	_present_step()


## 記下這一句已顯示過。快轉經過的每一句也會記錄。
func _note_step() -> void:
	var step: Story.Step = _player.step
	if step:
		_was_read = context.read_log.has(step)
		context.read_log.add(step)
		context.history.add(_speaker_name(step), _text_of(step))


func _speaker_name(step: Story.Step) -> String:
	match step.speaker:
		Story.NARRATOR:
			return ""
		Story.PLAYER:
			return "你"
	return context.service.session.catalog.artists[artist_id].name


func _present_step() -> void:
	var step: Story.Step = _player.step
	if step == null:
		_leave()
		return
	var session: GameSession = context.service.session
	(%Character as CharacterView).show_character(artist_id, step.expression)
	%NameTag.modulate.a = 0.0 if step.speaker == Story.NARRATOR else 1.0
	%NameLabel.text = _speaker_name(step)
	(%Background as ArtView).asset_id = _background_of(_player.scene)
	_say(_text_of(step))
	_show_reveal(step)
	_offer(step)


## 場景指定的地點，沒有指定時為新人平常所在的地方。簽約後在工作室。
func _background_of(scene: Story.Scene) -> String:
	if scene.place and scene.place != Story.STUDIO:
		return context.world.locations[scene.place].background
	if scene.place == Story.STUDIO or context.service.session.is_signed(artist_id):
		return context.world.prologue_background
	return context.world.location_of(artist_id).background


## 代換台詞中的數值與日期。
func _text_of(step: Story.Step) -> String:
	var session: GameSession = context.service.session
	for ability: String in Catalog.ABILITIES:
		var value: int = session.known_ability(artist_id, ability)
		_values[ability] = StatMeter.HIDDEN_TEXT if value == GameSession.UNKNOWN else str(value)
	return DayWords.fill(step.text, session).format(_values)


func _say(text: String) -> void:
	var label: Label = %LineLabel
	label.text = text
	if _typing:
		_typing.kill()
	var speed: float = SettingsStore.TEXT_SPEEDS[context.settings.text_speed][1]
	if speed == 0.0:
		label.visible_ratio = 1.0
		return
	_typing = create_tween()
	_typing.tween_property(label, "visible_ratio", 1.0, text.length() / speed).from(0.0)


## 揭露能力的節點，把數值以音量表顯示在畫面左側。
func _show_reveal(step: Story.Step) -> void:
	for child: Node in %Reveal.get_children():
		%Reveal.remove_child(child)
		child.queue_free()
	for effect: Story.Effect in step.effects:
		if effect.type == Story.EffectType.REVEAL:
			var meter: StatMeter = StatMeter.new()
			meter.setup(StatMeter.ABILITY_NAMES[effect.ability], context.service.session.known_ability(artist_id, effect.ability),
				context.world.location_of(artist_id).accent)
			%Reveal.add_child(meter)
	%Reveal.visible = %Reveal.get_child_count() > 0


func _offer(step: Story.Step) -> void:
	for child: Node in %Choices.get_children():
		%Choices.remove_child(child)
		child.queue_free()
	# 重看已決定的選擇時不再詢問，整個選項區會隱藏。
	var choosing: bool = _player.is_waiting_for_choice()
	var options: Array[Story.Option] = _player.options()
	for option: Story.Option in options:
		var button: Button = Button.new()
		button.name = "Choice_%s" % option.id
		button.theme_type_variation = "ChoiceButton"
		button.custom_minimum_size = Vector2(0, UiTokens.TOUCH)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = option.label
		button.pressed.connect(_choose.bind(option.id))
		%Choices.add_child(button)
	%Choices.add_theme_constant_override("separation", CHOICE_GAP if options.size() < 4 else TIGHT_CHOICE_GAP)
	%Choices.visible = choosing
	# 沒讀過的台詞不能快轉，因此直接不顯示。
	%SkipButton.visible = _was_read and not choosing
	# 只改透明度，保留位置，台詞才不會跟著跳動。
	%ContinueLabel.modulate.a = 0.0 if choosing else 1.0
	if choosing:
		(%Choices.get_child(0) as Button).grab_focus(true)
	elif not %SkipButton.has_focus():
		%AdvanceButton.grab_focus(true)


func _choose(option_id: String) -> void:
	for option: Story.Option in _player.options():
		if option.id == option_id:
			context.history.add("你選擇", option.label)
	_player.choose(option_id)
	_show_step()


func _leave() -> void:
	# 換場期間保留最後一句台詞，並停止接受操作。
	%AdvanceButton.disabled = true
	%SkipButton.disabled = true
	match _player.exit:
		"profile":
			replace_with(Routes.PROFILE, {"artist": artist_id})
		"contract":
			replace_with(Routes.CONTRACT, {"artist": artist_id})
		"office":
			restart_at(Routes.OFFICE)
		_:
			if params.has("then"):
				replace_with(Routes.LOCATION, params["then"])
			else:
				_on_back()


## 簽約成功的劇情沒有上一個畫面，結束或返回都直接回到工作室。
func _on_back() -> void:
	if params["action"] == Story.SIGNED:
		restart_at(Routes.OFFICE)
	else:
		back_requested.emit()
