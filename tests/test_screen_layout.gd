extends LayoutCase
## 一般大小的文字、每一句台詞與極端數值。


func test_normal_text() -> void:
	await _check_all_screens(1.0, Vector4.ZERO)


## 每一句台詞在最擠的情況下都要放得下：所有選項、快轉、能力揭露與最長的日期用語同時出現。
func test_every_story_line_fits_with_large_text_and_cutouts() -> void:
	var insets: Vector4 = Vector4(56, 0, 56, 0)
	SafeFrame.simulated_insets = insets
	_viewport = SubViewport.new()
	_viewport.size = _canvas(BASE, UiTokens.LARGE_TEXT_SCALE)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	var context: UiContext = _gallery.shell.context
	context.settings.text_speed = SettingsStore.TEXT_SPEEDS.size() - 1
	var scenes: Dictionary[String, Story.Scene] = context.content.story.scenes
	context.service.start_new_game(42)
	var state: GameState = context.service.session.state
	state.prep_day = 5
	for scene: Story.Scene in scenes.values():
		for step: Story.Step in scene.steps:
			state.story.read[step.id] = 1
			for option: Story.Option in step.options:
				option.when.clear()
	var lines: int = 0
	for artist_id: String in ["mu", "yuan"]:
		_gallery.shell.open(Routes.DIALOGUE, {"artist": artist_id, "action": Story.MEET}, true)
		var screen: DialogueScreen = _gallery.shell.screen
		for scene: Story.Scene in scenes.values().filter(func(each: Story.Scene) -> bool: return each.artist == artist_id):
			screen._player.scene = scene
			for step: Story.Step in scene.steps:
				screen._player.step = step
				screen._was_read = true
				screen._present_step()
				await tree.process_frame
				_where = step.id
				_check_screen(_viewport.size, insets)
				check_eq(screen.get_node("%Choices").visible, not step.options.is_empty(), "%s 的選項" % step.id)
				check_eq(screen.get_node("%NameLabel").text, {Story.NARRATOR: "", Story.PLAYER: "你", Story.GUEST: step.guest_name}.get(step.speaker, _artist_name(context, artist_id)), "%s 的名牌" % step.id)
				check(not screen.get_node("%LineLabel").text.contains("{"), "%s 的代換文字" % step.id)
				lines += 1
	check_eq(lines, scenes.values().reduce(func(total: int, scene: Story.Scene) -> int: return total + scene.steps.size(), 0), "每一句都檢查過")


func test_extreme_values_still_fit() -> void:
	_viewport = SubViewport.new()
	_viewport.size = _canvas(Vector2(1280, 720), UiTokens.LARGE_TEXT_SCALE)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	_gallery.show("03-office")
	var state: GameState = _gallery.shell.context.state()
	state.week = 520
	StateAccess.set_cash(state, -1234567890)
	(_gallery.shell.screen.get_node("%TopBar") as TopBar).show_state(state)
	_gallery.shell.screen.modal.confirm("這是一個特別長的標題用來檢查換行", "很長的說明文字會自動換行。".repeat(9), "確認這個動作", func() -> void: pass, "先不要，再想想")
	await tree.process_frame
	await tree.process_frame
	_where = "極端數值"
	_check_screen(_viewport.size, Vector4.ZERO)
