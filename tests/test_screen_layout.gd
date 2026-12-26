extends TestCase
## 在各種螢幕、大字模式與瀏海下檢查每個畫面：觸控大小、重疊、截斷、臉部遮擋與背景比例。

## 規格要求的實體解析度。
const SCREENS: Array[Vector2] = [
	Vector2(1280, 720), Vector2(1920, 1080), Vector2(2340, 1080), Vector2(2400, 1080), Vector2(3088, 1440),
]
const BASE: Vector2 = Vector2(1280, 720)
## 斜切外框與圓角造成的容許誤差。
const TOLERANCE: float = 1.0

var _gallery: ScreenGallery
var _viewport: SubViewport
var _where: String


func tear_down() -> void:
	SafeFrame.simulated_insets = Vector4.ZERO
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()


## 與專案的 canvas_items、expand 設定相同：畫布等比例放大，較寬的一側延伸。
func _canvas(screen: Vector2, text_scale: float) -> Vector2:
	var factor: float = minf(screen.x / BASE.x, screen.y / BASE.y) * text_scale
	return (screen / factor).round()


func _check_all_screens(text_scale: float, insets: Vector4) -> void:
	SafeFrame.simulated_insets = insets
	_viewport = SubViewport.new()
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	var seen: Dictionary[Vector2, bool] = {}
	for screen: Vector2 in SCREENS:
		var canvas: Vector2 = _canvas(screen, text_scale)
		if seen.has(canvas):
			continue
		seen[canvas] = true
		_viewport.size = canvas
		for screen_name: String in ScreenGallery.NAMES:
			_gallery.show(screen_name)
			await tree.process_frame
			await tree.process_frame
			_where = "%s %d×%d" % [screen_name, screen.x, screen.y]
			_check_screen(canvas, insets)


func test_normal_text() -> void:
	await _check_all_screens(1.0, Vector4.ZERO)


func test_large_text() -> void:
	await _check_all_screens(UiTokens.LARGE_TEXT_SCALE, Vector4.ZERO)


## S23 Ultra 的前鏡頭在橫向時位於左側或右側中央。
func test_large_text_with_cutouts_on_both_sides() -> void:
	await _check_all_screens(UiTokens.LARGE_TEXT_SCALE, Vector4(56, 0, 56, 0))


## 每一句台詞在最擠的情況下都要放得下，包含選項與能力揭露。
func test_every_story_line_fits_with_large_text_and_cutouts() -> void:
	var insets: Vector4 = Vector4(56, 0, 56, 0)
	SafeFrame.simulated_insets = insets
	_viewport = SubViewport.new()
	_viewport.size = _canvas(BASE, UiTokens.LARGE_TEXT_SCALE)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	var lines: int = 0
	for id: String in ["mu", "yuan"]:
		for pick: int in 2:
			_gallery.shell.context.service.start_new_game(42)
			var session: GameSession = _gallery.shell.context.service.session
			_gallery.shell.open(Routes.OFFICE, {}, true)
			for action: String in [Story.MEET, Story.OBSERVE, Story.OBSERVE, Story.TALK, Story.TALK, Story.AUDITION, Story.INVITE, Story.TALK, "sign", Story.SIGNED, Story.TALK, "rival"]:
				if action == "sign":
					_gallery.sign_quietly(id)
					continue
				var artist: String = session.other_artist(id) if action == "rival" else id
				_gallery.shell.open(Routes.DIALOGUE, {"artist": artist, "action": Story.TALK if action == "rival" else action})
				while _gallery.shell.current_route() == Routes.DIALOGUE and (_gallery.shell.screen as DialogueScreen)._player.step:
					var screen: DialogueScreen = _gallery.shell.screen
					if screen._typing.is_running():
						screen.advance()
					await tree.process_frame
					_where = screen._player.step.id
					_check_screen(_viewport.size, insets)
					lines += 1
					if screen._player.is_waiting_for_choice():
						# 邀請簽約時選擇再考慮，才能繼續走完其他台詞。
						screen._choose(screen._player.step.options[1 if action == Story.INVITE else pick].id)
					else:
						screen.advance()
	check(lines > 150, "檢查了 %d 句" % lines)


## 新版相遇劇情有四個選項與玩家的台詞，在最擠的情況下也要放得下。
func test_four_choices_fit_with_large_text_and_cutouts() -> void:
	var insets: Vector4 = Vector4(56, 0, 56, 0)
	SafeFrame.simulated_insets = insets
	_viewport = SubViewport.new()
	_viewport.size = _canvas(BASE, UiTokens.LARGE_TEXT_SCALE)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	var context: UiContext = _gallery.shell.context
	var errors: PackedStringArray = []
	context.content.story = StoryWalker.load_draft("res://docs/drafts/p1-3e-meetings.json", context.service.catalog, errors)
	var checked: Dictionary[String, bool] = {}
	for id: String in ["mu", "yuan"]:
		for route: StoryWalker.Route in StoryWalker.routes(context.content.story, func() -> GameSession: return GameSession.new_game(context.service.catalog, 1), id, Story.MEET):
			context.service.start_new_game(42)
			_gallery.shell.open(Routes.DIALOGUE, {"artist": id, "action": Story.MEET}, true)
			var screen: DialogueScreen = _gallery.shell.screen
			var picks: Array[String] = route.picks.duplicate()
			while screen._player.step:
				if screen._typing.is_running():
					screen.advance()
				var speaker: String = screen._player.step.speaker
				check_eq(screen.get_node("%NameLabel").text == "你", speaker == Story.PLAYER, "%s 的名牌" % screen._player.step.id)
				if not checked.has(screen._player.step.id):
					checked[screen._player.step.id] = true
					await tree.process_frame
					_where = screen._player.step.id
					_check_screen(_viewport.size, insets)
				if screen._player.is_waiting_for_choice():
					screen._choose(picks.pop_front())
				else:
					screen.advance()
	check(checked.size() > 80, "檢查了 %d 句" % checked.size())


func test_extreme_values_still_fit() -> void:
	_viewport = SubViewport.new()
	_viewport.size = _canvas(Vector2(1280, 720), UiTokens.LARGE_TEXT_SCALE)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	_gallery.show("03-office")
	var state: GameState = _gallery.shell.context.state()
	state.week = 520
	state.cash = -1234567890
	(_gallery.shell.screen.get_node("%TopBar") as TopBar).show_state(state)
	_gallery.shell.screen.modal.confirm("這是一個特別長的標題用來檢查換行", "很長的說明文字會自動換行。".repeat(9), "確認這個動作", func() -> void: pass, "先不要，再想想")
	await tree.process_frame
	await tree.process_frame
	_where = "極端數值"
	_check_screen(_viewport.size, Vector4.ZERO)


func _check_screen(canvas: Vector2, insets: Vector4) -> void:
	var screen: GameScreen = _gallery.shell.screen
	var bounds: Rect2 = Rect2(insets.x, insets.y, canvas.x - insets.x - insets.z, canvas.y - insets.y - insets.w).grow(TOLERANCE)
	# 視窗開啟時，後方畫面不能操作，只檢查視窗本身。
	var root: Node = screen.modal if screen.modal.is_open() else screen
	var buttons: Array[Control] = []
	var labels: Array[Control] = []
	_collect(root, buttons, labels)
	check(not buttons.is_empty(), "%s：沒有可操作的按鈕" % _where)
	for button: Control in buttons:
		var rect: Rect2 = button.get_global_rect()
		check(bounds.encloses(rect), "%s：%s 超出安全區 %s" % [_where, button.name, rect])
		check(rect.size.x >= UiTokens.TOUCH and rect.size.y >= UiTokens.TOUCH, "%s：%s 觸控範圍太小 %s" % [_where, button.name, rect.size])
	for label: Control in labels:
		check(bounds.encloses(label.get_global_rect()), "%s：文字「%s」超出安全區 %s" % [_where, (label as Label).text.left(12), label.get_global_rect()])
		_check_text(label)
	_check_overlaps(buttons, buttons)
	_check_overlaps(buttons, labels)
	_check_overlaps(labels, labels)
	if not screen.modal.is_open():
		var papers: Array[Control] = []
		papers.assign(screen.find_children("*", "", true, false).filter(func(node: Node) -> bool:
			return (node is ContractPaper or node is PanelContainer) and (node as Control).is_visible_in_tree()))
		_check_faces(screen, buttons + labels + papers)
	_check_backgrounds(screen, canvas)
	_check_standing(screen)


## 整個畫面都可點的按鈕本來就在其他元件後方，不列入。
func _collect(node: Node, buttons: Array[Control], labels: Array[Control]) -> void:
	if node is Control and not (node as Control).is_visible_in_tree():
		return
	if node is Button and node.name != "AdvanceButton":
		buttons.append(node)
		_check_button_text(node)
		_check_labels_inside(node)
		return
	if node is Label and (node as Label).text:
		labels.append(node)
	for child: Node in node.get_children():
		_collect(child, buttons, labels)


func _check_button_text(button: Button) -> void:
	check(button.size.x >= button.get_minimum_size().x, "%s：按鈕「%s」文字放不下" % [_where, button.text])


## 票根與地圖標記由按鈕內的文字組成，同樣不可超出或截斷。
func _check_labels_inside(button: Button) -> void:
	for node: Node in button.find_children("*", "Label", true, false):
		var label: Label = node
		if label.is_visible_in_tree() and label.text:
			check(button.get_global_rect().grow(TOLERANCE).encloses(label.get_global_rect()), "%s：「%s」超出按鈕" % [_where, label.text])
			_check_text(label)


func _check_text(label: Label) -> void:
	if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		# 有省略號設定時，最小寬度不會反映文字長度，因此直接量測。
		var width: float = label.get_theme_font("font").get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		check(width <= label.size.x + TOLERANCE, "%s：文字「%s」需要 %d，只有 %d" % [_where, label.text, width, label.size.x])
	check(label.get_visible_line_count() == label.get_line_count(), "%s：文字「%s」有幾行沒顯示" % [_where, label.text.left(12)])
	check(label.size.x + TOLERANCE >= label.get_minimum_size().x, "%s：文字「%s」太寬" % [_where, label.text.left(12)])


func _check_overlaps(first: Array[Control], second: Array[Control]) -> void:
	for index: int in first.size():
		for other: Control in second.slice(index + 1) if first == second else second:
			var shared: Rect2 = first[index].get_global_rect().intersection(other.get_global_rect())
			check(shared.size.x <= TOLERANCE or shared.size.y <= TOLERANCE,
				"%s：%s 與 %s 重疊 %s" % [_where, first[index].name, other.name, shared])


func _check_faces(screen: GameScreen, controls: Array[Control]) -> void:
	for node: Node in screen.find_children("*", "", true, false):
		if not node is CharacterView:
			continue
		var character: CharacterView = node
		var face: Rect2 = character.get_global_transform() * character.face_rect()
		check(Rect2(Vector2.ZERO, character.size).encloses(face), "%s：臉部超出畫面 %s" % [_where, face])
		for control: Control in controls:
			check(not face.intersects(control.get_global_rect()), "%s：%s 遮住臉部" % [_where, control.name])


## 全身立繪的頭頂不可碰到資源列，雙腳也必須在畫面內。
func _check_standing(screen: GameScreen) -> void:
	if not screen is LocationScreen:
		return
	var character: CharacterView = screen.get_node("%Character")
	if character.character_id.is_empty():
		return
	var rect: Rect2 = character.figure_rect()
	var head: float = rect.position.y + rect.size.y * 0.07
	var bar: Rect2 = (screen.get_node("%TopBar") as Control).get_global_rect()
	check(head >= bar.end.y - TOLERANCE, "%s：頭頂 %d 碰到資源列 %d" % [_where, head, bar.end.y])
	check(character.anchor.y <= 0.93, "%s：腳底在 %.2f，太靠近下緣" % [_where, character.anchor.y])


func _check_backgrounds(screen: GameScreen, canvas: Vector2) -> void:
	for node: Node in screen.find_children("*", "", true, false):
		if node is ArtView:
			var view: ArtView = node
			check_eq(view.size, canvas, "%s：背景延伸到螢幕邊緣" % _where)
			var asset: ArtAsset = view.library.assets[view.asset_id]
			check(absf(view.image_rect().size.aspect() - asset.size.aspect()) < 0.001, "%s：背景被拉伸" % _where)
