class_name DialogueScreen
extends GameScreen
## 播放一段劇情。點一下先顯示完整句子，再點一下前進。流程與狀態都由 StoryPlayer 決定。
##
## 參數 artist 與 action 指定場景。then 為相遇後要前往的地點。

## 選項的間距。四個選項在大字模式下要收緊才放得下，觸控高度不變。
const CHOICE_GAP: int = 10
const TIGHT_CHOICE_GAP: int = 2
## 談合約時人物站的位置，與談判桌相同，因此兩邊切換時人物不動。
const TALKS_ANCHOR: Vector2 = Vector2(0.8, 0.3)
const TALKS_ACTIONS: Array[String] = [Story.INVITE, Story.REFUSE, Story.TERMS, Story.CONCERN, Story.DIRECTION, Story.REPLY, Story.PAUSE, Story.END_TALKS]
## 快轉停下或選項剛出現後，忽略點擊的時間。
const SETTLE_MSEC: int = 350

var artist_id: String

var _player: StoryPlayer
var _typing: Tween
var _values: Dictionary = {}
## 快轉停下或選項剛出現時，在這個時刻之前的點擊視為連點，不推進也不選擇。
var _settle_until: int = 0
## 目前這一句在這次顯示之前就讀過，可以快轉。
var _was_read: bool = false


func _setup() -> void:
	artist_id = params["artist"]
	if params["action"] in TALKS_ACTIONS:
		(%Character as CharacterView).anchor = TALKS_ANCHOR
	var session: GameSession = context.service.session
	%AdvanceButton.pressed.connect(advance)
	%SkipButton.pressed.connect(_skip)
	%HistoryButton.pressed.connect(func() -> void: modal.show_history(context.history))
	%AdvanceButton.grab_focus(true)
	# 一般台詞時，按上可以到「紀錄」，再按左到「快轉」。
	%AdvanceButton.focus_neighbor_top = %AdvanceButton.get_path_to(%HistoryButton)
	%HistoryButton.focus_neighbor_left = %HistoryButton.get_path_to(%SkipButton)
	%SkipButton.focus_neighbor_right = %SkipButton.get_path_to(%HistoryButton)
	modal.closed.connect(_focus_choices)
	_values = {
		"age": session.catalog.artists[artist_id].age,
		"rival": context.world.rival,
		"other": session.catalog.artists[session.other_artist(artist_id)].name,
	}
	_player = StoryPlayer.new(session, context.content.story.scene_for(session, artist_id, params["action"]).id)
	# 換場途中不能再換頁，因此沒有任何台詞的場景等玩家點一下才離開。
	if _player.step:
		_show_step()


func advance() -> void:
	if Time.get_ticks_msec() < _settle_until:
		return
	if _typing and _typing.is_running():
		_finish_typing()
	elif not _player.is_waiting_for_choice() and (_player.advance() or _player.step == null):
		_show_step()


## 快轉讀過的台詞，停在第一句沒讀過的，或需要選擇的地方。
func _skip() -> void:
	while _was_read and _player.advance():
		_note_step()
	_settle_until = Time.get_ticks_msec() + SETTLE_MSEC
	_present_step()


func _finish_typing() -> void:
	if _typing:
		_typing.kill()
	%LineLabel.visible_ratio = 1.0
	_open_choices()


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
		Story.GUEST:
			return step.guest_name
	return context.service.session.catalog.artists[artist_id].name


func _present_step() -> void:
	var step: Story.Step = _player.step
	if step == null:
		_leave()
		return
	var session: GameSession = context.service.session
	(%Character as CharacterView).show_character(artist_id, step.expression)
	%Character.visible = not step.is_offstage
	%NameTag.modulate.a = 0.0 if step.speaker == Story.NARRATOR else 1.0
	%NameLabel.text = _speaker_name(step)
	_show_place(_background_of(_player.place()))
	_show_reveal(step)
	_offer()
	_say(_text_of(step))


## 開場時直接顯示，之後換到另一個地點才淡化。同一地點的下一句沒有任何轉場。
func _show_place(background: String) -> void:
	var view: ArtView = %Background
	if view.asset_id:
		view.crossfade_to(background, context.motion.seconds(Motion.Kind.PLACE))
	else:
		view.asset_id = background


## 場景指定的地點，沒有指定時為新人平常所在的地方。簽約後在工作室。
func _background_of(place: String) -> String:
	if place and place != Story.STUDIO:
		return context.world.locations[place].background
	if place == Story.STUDIO or context.service.session.is_signed(artist_id):
		return context.world.prologue_background
	return context.world.location_of(artist_id).background


## 代換台詞中的數值與日期。
func _text_of(step: Story.Step) -> String:
	var session: GameSession = context.service.session
	for ability: String in Abilities.IDS:
		var value: int = session.known_ability(artist_id, ability)
		_values[ability] = StatMeter.HIDDEN_TEXT if value == GameSession.UNKNOWN else str(value)
	return SpokenText.fill(step.text, session, artist_id).format(_values)


func _say(text: String) -> void:
	var label: Label = %LineLabel
	label.text = text
	if _typing:
		_typing.kill()
	var speed: float = SettingsStore.TEXT_SPEEDS[context.settings.text_speed][1]
	if speed == 0.0:
		_finish_typing()
		return
	_typing = create_tween()
	_typing.tween_property(label, "visible_ratio", 1.0, text.length() / speed).from(0.0)
	_typing.finished.connect(_open_choices)


## 揭露能力的節點，把數值以音量表顯示在畫面左側。
func _show_reveal(step: Story.Step) -> void:
	for child: Node in %Reveal.get_children():
		%Reveal.remove_child(child)
		child.queue_free()
	for effect: Story.Effect in step.effects:
		if effect.type == Story.EffectType.REVEAL:
			var meter: StatMeter = StatMeter.new()
			meter.setup(Abilities.NAMES[effect.ability], context.service.session.known_ability(artist_id, effect.ability),
				context.world.location_of(artist_id).accent)
			%Reveal.add_child(meter)
	%Reveal.visible = %Reveal.get_child_count() > 0


## 準備選項。整句顯示完才開放，避免想看完整句時誤選。
func _offer() -> void:
	for child: Node in %Choices.get_children():
		%Choices.remove_child(child)
		child.queue_free()
	var options: Array[Story.Option] = _player.options()
	for option: Story.Option in options:
		var button: Button = Button.new()
		button.name = "Choice_%s" % option.id
		button.theme_type_variation = "ChoiceButton"
		button.custom_minimum_size = Vector2(0, UiTokens.TOUCH)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = option.label
		button.pressed.connect(_pick.bind(option.id))
		%Choices.add_child(button)
	%Choices.add_theme_constant_override("separation", CHOICE_GAP if options.size() < 4 else TIGHT_CHOICE_GAP)
	%Choices.hide()
	%AdvanceButton.focus_mode = Control.FOCUS_ALL
	# 沒讀過的台詞不能快轉，因此直接不顯示。
	%SkipButton.visible = _was_read and not _player.is_waiting_for_choice()
	# 只改透明度，保留位置，台詞才不會跟著跳動。
	%ContinueLabel.modulate.a = 1.0
	if not %SkipButton.has_focus():
		%AdvanceButton.grab_focus(true)


## 重看已決定的選擇時不再詢問，選項區保持隱藏。
func _open_choices() -> void:
	if not _player.is_waiting_for_choice():
		return
	_settle_until = Time.get_ticks_msec() + SETTLE_MSEC
	%Choices.show()
	# 全螢幕的按鈕會被當成每個方向最近的鄰居，方向鍵就到不了其他選項。
	%AdvanceButton.focus_mode = Control.FOCUS_NONE
	%ContinueLabel.modulate.a = 0.0
	_focus_choices()


## 視窗開啟時不搶焦點，關閉後再取得。
func _focus_choices() -> void:
	if %Choices.visible and not modal.is_open():
		(%Choices.get_child(0) as Button).grab_focus(true)


func _pick(option_id: String) -> void:
	if Time.get_ticks_msec() >= _settle_until:
		_choose(option_id)


func _choose(option_id: String) -> void:
	var label: String = ""
	for option: Story.Option in _player.options():
		if option.id == option_id:
			label = option.label
	_settle_until = 0
	if _player.choose(option_id):
		context.history.add("你選擇", label)
		_show_step()
	else:
		# 選項顯示之後條件改變了。停在同一句，重新列出現在可以選的。
		_offer()
		_open_choices()


func _leave() -> void:
	# 換場期間保留最後一句台詞，並停止接受操作。
	%AdvanceButton.disabled = true
	%SkipButton.disabled = true
	match _player.exit:
		"profile":
			replace_with(Routes.PROFILE, {"artist": artist_id})
		"contract":
			_sit_down()
		"table":
			if params["action"] == Story.TERMS:
				context.service.session.hear_terms(artist_id)
			_return_to_table()
		"office":
			restart_at(Routes.OFFICE)
		_:
			if params.has("then"):
				replace_with(Routes.LOCATION, params["then"])
			else:
				_on_back()


## 坐下來談合約。能不能談由規則決定，不願意時由對方親口說明。
func _sit_down() -> void:
	var session: GameSession = context.service.session
	if session.open_talks(artist_id) == GameSession.Outcome.OK:
		_return_to_table()
	else:
		replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": Story.REFUSE})


## 還沒聽過這次的條件時先聽完。談判中說錯話而不願意簽了，也由對方說明。
func _return_to_table() -> void:
	var session: GameSession = context.service.session
	var talks: ContractTalks = session.state.candidates[artist_id].talks
	if session.is_refused(artist_id):
		replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": Story.REFUSE})
	elif talks.moves[-1].kind == ContractTalks.Kind.OPENED:
		replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": Story.TERMS})
	else:
		replace_with(Routes.TALKS, {"artist": artist_id})


## 簽約成功的劇情沒有上一個畫面，結束或返回都直接回到工作室。談判途中的對話則回到談判桌。
func _on_back() -> void:
	var talks: ContractTalks = context.service.session.state.candidates[artist_id].talks
	if params["action"] == Story.SIGNED:
		restart_at(Routes.OFFICE)
	elif params["action"] in [Story.CONCERN, Story.DIRECTION, Story.REPLY] and talks.is_open():
		_return_to_table()
	else:
		back_requested.emit()
