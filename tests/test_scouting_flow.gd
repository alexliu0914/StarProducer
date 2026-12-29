extends TestCase
## 以畫面操作走完探索、試演與簽約，並確認存讀檔、返回、跳過與失敗處理。

const PLACES: Dictionary[String, String] = {"mu": "riverside", "yuan": "theatre"}
const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const EXPLORE: SaveStore.Slot = SaveStore.Slot.EXPLORE
const THREE: SaveStore.Slot = SaveStore.Slot.MANUAL_3

var _gallery: ScreenGallery
var _viewport: SubViewport


func _open(files: SaveFiles = null) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new(), files)
	await tree.process_frame
	return _gallery.shell


func tear_down() -> void:
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null


func _button(shell: AppShell, button_name: String) -> Button:
	return shell.screen.get_node("%" + button_name)


func _press(shell: AppShell, button_name: String) -> void:
	var button: Button = _button(shell, button_name)
	check(button.is_visible_in_tree() and not button.disabled, "%s 應可按" % button_name)
	button.pressed.emit()


func _session(shell: AppShell) -> GameSession:
	return shell.context.service.session


func _back(shell: AppShell) -> void:
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame


func _new_game(shell: AppShell) -> void:
	_press(shell, "StartButton")
	_press(shell, "NoticeConfirmButton")
	# 逐頁看完開場，與略過一樣進入工作室。
	for page: int in shell.context.world.prologue_pages.size():
		check_eq(shell.current_route(), Routes.PROLOGUE, "開場第 %d 頁" % (page + 1))
		_press(shell, "AdvanceButton")
	check_eq(shell.current_route(), Routes.OFFICE, "進入工作室")


## 由工作室前往地點。第一次會先遇見新人。
func _travel(shell: AppShell, artist_id: String) -> void:
	if shell.current_route() == Routes.OFFICE:
		_press(shell, "ExploreButton")
		check(_button(shell, "TravelButton").disabled, "還沒選地點不可前往")
	(shell.screen.get_node("%%Pins/Pin_%s" % PLACES[artist_id]) as Button).pressed.emit()
	_press(shell, "TravelButton")


## 回到地圖結束今日探索，再由工作室前往同一個地點。
func _next_day(shell: AppShell, artist_id: String) -> void:
	var day: int = _session(shell).state.prep_day
	if shell.current_route() == Routes.LOCATION:
		await _back(shell)
	_press(shell, "EndDayButton")
	_press(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), _session(shell).state.prep_day], [Routes.OFFICE, day + 1], "隔天從工作室開始")
	_travel(shell, artist_id)


## 逐句讀到對話結束。picks 依序為每個選項節點的選擇，用完後選第一個。
func _read(shell: AppShell, picks: Array = []) -> void:
	for guard: int in 200:
		if shell.current_route() != Routes.DIALOGUE:
			return
		if shell.screen.get_node("%Choices").visible:
			_choose(shell, picks.pop_front() if not picks.is_empty() else "")
		else:
			_press(shell, "AdvanceButton")
	check(false, "對話沒有結束")


## 有上限，內容出錯時測試會失敗而不是卡住。
func _advance_until(shell: AppShell, reached: Callable) -> void:
	for guard: int in 200:
		if reached.call():
			return
		_press(shell, "AdvanceButton")
	check(false, "走不到指定的地方")


func _choose(shell: AppShell, option: String) -> void:
	var choices: Node = shell.screen.get_node("%Choices")
	(shell.screen as DialogueScreen)._settle_until = 0
	(choices.get_node("Choice_" + option) if option else choices.get_child(0)).pressed.emit()


## 畫面上看得到的所有文字。
func _texts(node: Node) -> String:
	var text: String = ""
	if node is Label and (node as Label).is_visible_in_tree():
		text = (node as Label).text + "\n"
	elif node is Button and (node as Button).is_visible_in_tree():
		text = (node as Button).text + "\n"
	for child: Node in node.get_children():
		text += _texts(child)
	return text


func _stored(slot: SaveStore.Slot) -> GameSession:
	return _gallery.store.load_slot(slot, ContentLoader.load_catalog().catalog).session


func test_full_game_from_title_to_signed_studio() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open()
		var catalog: Catalog = shell.context.content.catalog
		var other: String = "yuan" if id == "mu" else "mu"
		var main: String = "sing" if id == "mu" else "act"
		_new_game(shell)
		var session: GameSession = _session(shell)
		check(_texts(shell.screen).contains("還沒有簽下任何人"), "尚未簽約的提示")

		var drawn: Array = _potentials(session)
		_travel(shell, id)
		check_eq(shell.current_route(), Routes.DIALOGUE, "第一次造訪先遇見")
		_read(shell)
		check_eq(shell.current_route(), Routes.LOCATION, "遇見後留在當地")
		check(not _button(shell, "NextButton").visible, "交談前不能安排試演")
		_press(shell, "ObserveButton")
		_read(shell)
		_press(shell, "ProfileButton")
		check(_texts(shell.screen).contains(shell.context.world.profiles[id].hint), "觀察後得到線索")
		await _back(shell)
		check_eq(_button(shell, "TalkButton").text, "隨口聊聊", "今天已經聊過")
		check(_texts(shell.screen).contains("改天再來"), "提示可以結束今天")
		await _next_day(shell, id)
		check_eq(_button(shell, "TalkButton").text, "上前交談", "隔天有新的內容")
		_press(shell, "TalkButton")
		_read(shell)
		check_eq(_button(shell, "NextButton").text, "安排試演", "交談後可以試演")
		_press(shell, "NextButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.PROFILE, "試演後看人物資料")
		check(_texts(shell.screen).contains(str(session.state.candidates[id].potential.start[main])), "揭露主能力")
		_press(shell, "SignButton")
		_read(shell, ["plan", "contract"])
		check_eq(shell.current_route(), Routes.TALKS, "聽完條件後坐上談判桌")
		var share: int = session.state.candidates[id].talks.offer()
		_press(shell, "AcceptButton")
		check_eq(shell.current_route(), Routes.CONTRACT, "接受條件後看正式合約")
		check(session.state.artist == null, "看合約還不算簽約")
		_press(shell, "SignButton")
		check(_texts(shell.screen.modal).contains(catalog.artists[other].name) and _texts(shell.screen.modal).contains(shell.context.world.rival), "說明另一位的去向")
		_press(shell, "NoticeConfirmButton")

		check(session.is_signed(id) and session.is_rival(other), "正式簽約")
		check_eq(session.state.artist.contract.company_share, share, "分成就是談妥的條件")
		check_eq(shell.current_route(), Routes.DIALOGUE, "簽約成功劇情")
		check(_stored(AUTO) != null and _stored(AUTO).is_signed(id), "已自動存檔")
		_read(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "回到工作室")
		var office: String = _texts(shell.screen)
		for expected: String in [catalog.artists[id].name, "疲勞 0", "60,000 元", "第 1 週", shell.context.world.rival, catalog.artists[other].name, "還沒有開放"]:
			check(office.contains(expected), "工作室應顯示「%s」" % expected)
		for ability: String in Abilities.IDS:
			check(office.contains("%s %d" % [Abilities.NAMES[ability], session.state.candidates[id].potential.start[ability]]), "工作室應顯示六項能力的 %s" % ability)
		check_eq(_potentials(session), drawn, "走過所有畫面後，兩人的先天條件都不變")
		check(_button(shell, "ScheduleButton").disabled and _button(shell, "ScheduleButton").text.contains("未開放"), "行程標示未開放")
		check_eq([session.state.week, session.state.cash], [1, catalog.starting_cash], "探索與簽約不花錢也不過週")
		tear_down()
		await tree.process_frame


func test_contract_shows_the_agreed_terms() -> void:
	var shell: AppShell = await _open()
	var catalog: Catalog = shell.context.content.catalog
	_gallery.show("11-contract-mu")
	await tree.process_frame
	var paper: String = _texts(shell.screen)
	for expected: String in ["公司 80%", "20%", "公司得 8,000", "江沐禾得 2,000", shell.context.world.company, "不分帳", "詞曲作者只寫她的名字", "劇情約定"]:
		check(paper.contains(expected), "合約應顯示「%s」" % expected)
	check(not paper.contains("付不出"), "付得出租金時沒有警告")
	catalog.rent = 9100
	_gallery.show("11e-contract-yuan-risk")
	await tree.process_frame
	paper = _texts(shell.screen)
	for expected: String in ["許知遠 75%", "打工排滿只收 7,500 元", "付不出 9,100 元租金"]:
		check(paper.contains(expected), "合約應顯示「%s」" % expected)
	_press(shell, "SignButton")
	for expected: String in ["公司 25%", "藝人 75%", "四週內不能更改", "江沐禾會加入對手「岸線娛樂」", "就算每週打工排滿", "付不出 9,100 元租金"]:
		check(_texts(shell.screen.modal).contains(expected), "確認視窗應說明「%s」" % expected)


func test_visiting_both_people_before_deciding() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	for id: String in ["mu", "yuan"]:
		_travel(shell, id)
		_read(shell, ["song", "wait"] if id == "mu" else ["differ", "keep"])
		await _next_day(shell, id)
		_press(shell, "TalkButton")
		_read(shell)
		_press(shell, "NextButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.PROFILE, "試演後")
		for expected: StringName in [Routes.LOCATION, Routes.CITY_MAP]:
			await _back(shell)
			check_eq(shell.current_route(), expected, "返回不會重播對話")
	await _back(shell)
	_press(shell, "ArtistButton")
	check_eq(shell.current_route(), Routes.CANDIDATES, "比較兩位新人")
	var notes: String = _texts(shell.screen)
	for id: String in ["mu", "yuan"]:
		check(notes.contains(str(_session(shell).known_ability(id, "sing" if id == "mu" else "act"))), "%s 揭露一項" % id)
	check_eq(notes.count("？"), 10, "兩位其餘五項能力仍未知")
	check_eq(notes.count("可以談簽約"), 2, "兩位都可以談簽約")
	(shell.screen.get_node("%Columns").get_child(1).get_node("Button") as Button).pressed.emit()
	_press(shell, "SignButton")
	_read(shell, ["plan", "later"])
	check_eq(shell.current_route(), Routes.PROFILE, "婉拒後回到原處")
	check(_session(shell).state.artist == null, "沒有簽約")
	check(_session(shell).can_sign("mu") and _session(shell).can_sign("yuan"), "仍可選任何一位")
	check_eq(_session(shell).state.story.choices["yuan_invite_ask"], "later", "記得婉拒過")


## 簽約前，任何畫面都不可透露還沒揭露的數值與潛力上限。
func test_unknown_abilities_never_appear_on_screen() -> void:
	var shell: AppShell = await _open()
	for screen_name: String in ["05-riverside", "05b-riverside-observed", "08-profile-mu-unknown", "08b-profile-mu-talked", "08e-candidates-partial", "09-audition-mu"]:
		_gallery.show(screen_name)
		_check_no_leak(shell, screen_name, [] as Array[String])
	for screen_name: String in ["08c-profile-mu-auditioned", "08f-candidates-ready", "09b-audition-mu-reveal", "11-contract-mu", "12-signed-mu", "13-office-mu"]:
		_gallery.show(screen_name)
		var signed: bool = _session(shell).is_signed("mu")
		_check_no_leak(shell, screen_name, Abilities.IDS if signed else (["sing"] as Array[String]))
	_gallery.show("08c-profile-mu-auditioned")
	check(_texts(shell.screen).contains(str(_session(shell).known_ability("mu", "sing"))), "試演揭露主能力")
	_gallery.show("08-profile-mu-unknown")
	var unknown: String = _texts(shell.screen)
	check(not unknown.contains("23") and not unknown.contains("歌手") and unknown.contains("外表"), "交談前只知道外表")


func _potentials(session: GameSession) -> Array:
	return session.state.candidates.values().map(func(candidate: CandidateState) -> Array:
		return [candidate.potential.generation, candidate.potential.aptitude, candidate.potential.start.duplicate(), candidate.potential.caps.duplicate()])


## 新人筆記的文字區可以捲動，但左右方向鍵仍直接在兩位新人之間移動。
func test_arrow_keys_move_between_the_two_candidates() -> void:
	var shell: AppShell = await _open()
	_gallery.show("08f-candidates-ready")
	await tree.process_frame
	var columns: Node = shell.screen.get_node("%Columns")
	for step: Array in [[KEY_RIGHT, 1], [KEY_LEFT, 0]]:
		_type(step[0])
		check(columns.get_child(step[1]).get_node("Button").has_focus(), "焦點移到第 %d 位" % (step[1] + 1))


## 畫面上不可有江沐禾未公開的能力、任何潛力上限或資質。known 為已經公開的能力。
func _check_no_leak(shell: AppShell, screen_name: String, known: Array[String]) -> void:
	var potential: Potential = _session(shell).state.candidates["mu"].potential
	var text: String = _texts(shell.screen)
	var shown: Array = known.map(func(ability: String) -> int: return potential.start[ability])
	for ability: String in Abilities.IDS:
		var hidden: Array[int] = [potential.caps[ability]]
		if not ability in known:
			hidden.append(potential.start[ability])
		for number: int in hidden:
			if not number in shown:
				check(RegEx.create_from_string("(?<![\\d,])%d(?!\\d)" % number).search(text) == null, "%s 不應出現 %s 的 %d" % [screen_name, ability, number])
	for aptitude: Abilities.Aptitude in shell.context.content.catalog.abilities.aptitudes:
		check(not text.contains(aptitude.name), "%s 不應出現資質" % screen_name)


## 沒讀過的台詞不能快轉。第二次遊玩時，快轉停在選擇與第一句沒讀過的台詞。
func test_only_lines_read_before_can_be_skipped() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "yuan")
	check(not _button(shell, "SkipButton").visible, "第一次看不能快轉")
	_read(shell, ["differ", "keep"])
	shell.open(Routes.TITLE, {}, true)
	_new_game(shell)
	_travel(shell, "yuan")
	_press(shell, "SkipButton")
	check_eq((shell.screen as DialogueScreen)._player.step.id, "yuan_first_ask", "停在選擇，不替玩家決定")
	check(not _button(shell, "SkipButton").visible, "選擇時不能快轉")
	(shell.screen as DialogueScreen)._finish_typing()
	_choose(shell, "differ")
	_press(shell, "SkipButton")
	(shell.screen as DialogueScreen)._finish_typing()
	_choose(shell, "breath")
	check(not _button(shell, "SkipButton").visible, "上次沒走過的分支不能快轉")
	_read(shell)
	check(_session(shell).knows("yuan", CandidateState.Mark.MET), "快轉不會遺失進度")
	check_eq(_session(shell).state.candidates["yuan"].relationship.events.size(), 2, "快轉不會重複或遺漏效果")


func test_skipping_stops_at_the_first_new_line() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07i-skip-read")
	# 上次讀過之後，劇情改版了第三句。
	var data: Dictionary = Stories.data(ContentLoader.STORY_PATH)
	var steps: Array = _nodes_of(data, "mu_first")
	steps[2]["text"] += "（改寫過）"
	_gallery.use_story(Story.from_data(data))
	shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET})
	var screen: DialogueScreen = shell.screen
	screen._finish_typing()
	_press(shell, "SkipButton")
	check_eq(screen._player.step.id, steps[2]["id"], "台詞改寫後視為沒讀過")
	for press: int in 3:
		_press(shell, "AdvanceButton")
	check_eq(screen._player.step.id, steps[2]["id"], "連點快轉不會跳過沒讀過的台詞")
	while Time.get_ticks_msec() < screen._settle_until:
		await tree.process_frame
	screen._finish_typing()
	_press(shell, "AdvanceButton")
	check_eq(screen._player.step.id, steps[3]["id"], "之後照常前進")


func _nodes_of(data: Dictionary, scene_id: String) -> Array:
	return data["scenes"].filter(func(scene: Dictionary) -> bool: return scene["id"] == scene_id)[0]["nodes"]


## 選項顯示之後條件改變：不接受，不留下紀錄，並重新列出現在可以選的。
func test_an_option_that_stopped_being_available_is_offered_again() -> void:
	var data: Dictionary = Stories.data(ContentLoader.STORY_PATH)
	for node: Dictionary in _nodes_of(data, "mu_first"):
		if node["id"] == "mu_first_ask":
			node["choices"][1]["when"] = [{"type": "fact", "artist": "mu", "fact": "cafe_job", "is": false}]
	var shell: AppShell = await _open()
	_gallery.show("05-riverside")
	shell.context.service.start_new_game(42)
	_gallery.use_story(Story.from_data(data))
	shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET}, true)
	var screen: DialogueScreen = shell.screen
	_advance_until(shell, func() -> bool: return screen.get_node("%Choices").visible)
	check_eq(screen.get_node("%Choices").get_child_count(), 4, "原本有四個選項")
	var gone: Button = screen.get_node("%Choices").get_child(1)
	var label: String = gone.text
	_session(shell).state.candidates["mu"].facts["cafe_job"] = true
	var lines: int = shell.context.history.lines.size()
	screen._settle_until = 0
	gone.pressed.emit()
	check_eq(screen._player.step.id, "mu_first_ask", "停在同一句")
	check(_session(shell).state.story.choices.is_empty(), "沒有記錄選擇")
	check_eq(shell.context.history.lines.size(), lines, "對話紀錄沒有增加")
	var offered: Array = screen.get_node("%Choices").get_children().map(func(button: Button) -> String: return button.text)
	check(screen.get_node("%Choices").visible and offered.size() == 3 and not label in offered, "重新列出三個選項：%s" % [offered])
	screen._settle_until = 0
	(screen.get_node("%Choices").get_child(0) as Button).pressed.emit()
	check_eq(_session(shell).state.story.choices.size(), 1, "其他選項照常可以選")
	check(shell.context.history.lines.any(func(line: DialogueHistory.Line) -> bool: return line.speaker == "你選擇"), "這次才寫入紀錄")


## 台詞還在出現時不能選擇。原本想看完整句的那一下，不會替玩家做決定。
func test_choices_open_only_after_the_whole_line() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07d-meet-mu")
	shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET})
	var screen: DialogueScreen = shell.screen
	_advance_until(shell, func() -> bool: return screen._player.step.id == "mu_first_ask")
	check(screen._typing.is_running() and not screen.get_node("%Choices").visible, "還在出現時沒有選項")
	check(screen.get_node("%AdvanceButton").has_focus(), "確認鍵只會顯示整句")
	_press(shell, "AdvanceButton")
	check(screen.get_node("%Choices").visible, "整句出現後才能選")
	check(_session(shell).state.story.choices.is_empty(), "沒有誤選")


## 「點一下看完整句，再點一下前進」是平常的節奏，第二下剛好落在選項上也不算選擇。
func test_double_taps_never_pick_an_option() -> void:
	var shell: AppShell = await _open()
	for speed: int in [1, 3]:
		_gallery.show("05-riverside")
		shell.context.service.start_new_game(42)
		shell.context.settings.text_speed = speed
		shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET}, true)
		var screen: DialogueScreen = shell.screen
		# 停在還要再點一下才會出現選項的地方。
		_advance_until(shell, func() -> bool: return screen._player.step.id == ("mu_first_ask" if speed == 1 else "mu_first_open4"))
		_press(shell, "AdvanceButton")
		await tree.process_frame
		check(screen.get_node("%Choices").visible, "選項已出現")
		var second: Button = screen.get_node("%Choices").get_child(1)
		_click(second.get_global_rect().get_center())
		_type(KEY_ENTER)
		check(_session(shell).state.story.choices.is_empty(), "速度 %d：連點不會選擇" % speed)
		while Time.get_ticks_msec() < screen._settle_until:
			await tree.process_frame
		_click(second.get_global_rect().get_center())
		check_eq(_session(shell).state.story.choices.get("mu_first_ask", ""), "song", "速度 %d：之後可以選" % speed)


## 只用方向鍵與確認鍵也能選到每個選項，看過紀錄之後也一樣。
func test_every_choice_is_reachable_by_keyboard() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07d-meet-mu")
	await tree.process_frame
	var screen: DialogueScreen = shell.screen
	var choices: Node = screen.get_node("%Choices")
	for round: int in 2:
		check(choices.get_child(0).has_focus(), "從第一個選項開始")
		for index: int in range(1, choices.get_child_count()):
			_type(KEY_DOWN)
			check(choices.get_child(index).has_focus(), "往下到第 %d 個" % (index + 1))
		screen.modal.show_history(shell.context.history)
		await tree.process_frame
		_press(shell, "HistoryCloseButton")
	for index: int in 3:
		_type(KEY_DOWN)
	while Time.get_ticks_msec() < screen._settle_until:
		await tree.process_frame
	_type(KEY_ENTER)
	check_eq(_session(shell).state.story.choices.get("mu_first_ask", ""), "money", "選中最後一個")


func test_the_tools_are_reachable_by_keyboard() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07i-skip-read")
	await tree.process_frame
	for step: Array in [[KEY_UP, "HistoryButton"], [KEY_LEFT, "SkipButton"], [KEY_RIGHT, "HistoryButton"]]:
		_type(step[0])
		check(_button(shell, step[1]).has_focus(), "可以到 %s" % step[1])


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_viewport.push_input(event)


## 視窗開啟時，焦點不會跑到後方，方向鍵可以捲動紀錄。
func test_keyboard_stays_inside_an_open_window() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07h-history")
	await tree.process_frame
	await tree.process_frame
	var screen: DialogueScreen = shell.screen
	var step: String = screen._player.step.id
	var scroll: ScrollText = screen.modal.find_child("HistoryScroll", true, false)
	for key: Key in [KEY_TAB, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_UP, KEY_UP]:
		_type(key)
		check(screen.modal.is_ancestor_of(_viewport.gui_get_focus_owner()), "焦點留在視窗內")
	check(scroll.scroll_vertical < int(scroll.get_v_scroll_bar().max_value - scroll.size.y), "可以往回捲")
	_gallery.show("04-city-map")
	shell.screen.ask_to_end_day()
	for key: Key in [KEY_LEFT, KEY_UP, KEY_TAB, KEY_RIGHT]:
		_type(key)
		check(shell.screen.modal.is_ancestor_of(_viewport.gui_get_focus_owner()), "地圖的標記不會取得焦點")
	check_eq(step, "mu_first_song_ask", "劇情沒有前進")


func _type(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)

## 回顧不改變任何遊戲狀態，返回鍵先關閉回顧。
func test_history_shows_past_lines_without_changing_the_game() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07d-meet-mu")
	_choose(shell, "song")
	var before: Dictionary = SaveCodec.encode(_session(shell), 0, "")
	var step: String = (shell.screen as DialogueScreen)._player.step.id
	_press(shell, "HistoryButton")
	var history: String = _texts(shell.screen.modal)
	for expected: String in ["對話紀錄", "江沐禾：嗯……你還在啊？", "你選擇：最後那首歌，是妳自己寫的嗎？", "江沐禾：……你怎麼知道？"]:
		check(history.contains(expected), "應包含「%s」" % expected)
	check(history.contains("最後一個和弦落下") and not history.contains("：最後一個和弦落下"), "旁白沒有說話者")
	await _back(shell)
	check(not shell.screen.modal.is_open() and shell.current_route() == Routes.DIALOGUE, "返回鍵只關閉回顧")
	check_eq((shell.screen as DialogueScreen)._player.step.id, step, "停在原本那一句")
	check_eq(SaveCodec.encode(_session(shell), 0, ""), before, "遊戲狀態完全不變")
	shell.open(Routes.TITLE, {}, true)
	_new_game(shell)
	check(shell.context.history.lines.is_empty(), "新遊戲不保留上一局的紀錄")


## 許知遠不在身邊時不顯示他的立繪，媽媽說話時有自己的名牌。
func test_guests_have_names_and_the_absent_are_not_shown() -> void:
	var shell: AppShell = await _open()
	_gallery.show("07g-mother-yuan")
	check(not shell.screen.get_node("%Character").visible, "他在後台")
	check(shell.context.history.lines.any(func(line: DialogueHistory.Line) -> bool: return line.speaker == "知遠的媽媽"), "紀錄中有說話者")
	var screen: DialogueScreen = shell.screen
	_choose(shell, "point")
	for guard: int in 60:
		if screen._player.step.id == "yuan_matinee_back":
			break
		if screen.get_node("%Choices").visible:
			_choose(shell, "")
		else:
			_press(shell, "AdvanceButton")
	check(screen.get_node("%Character").visible, "散場後他回來了")


func test_text_speed_can_be_changed() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03b-settings")
	var seen: Array[String] = []
	for press: int in 4:
		seen.append(_button(shell, "TextSpeedButton").text)
		_press(shell, "TextSpeedButton")
	check_eq(seen, ["文字速度：標準", "文字速度：快", "文字速度：立即", "文字速度：慢"] as Array[String], "依序切換")
	shell.context.settings.text_speed = 3
	shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET})
	check_eq(shell.screen.get_node("%LineLabel").visible_ratio, 1.0, "立即顯示整句")
	_press(shell, "AdvanceButton")
	check_eq((shell.screen as DialogueScreen)._player.step.id, "mu_first_open2", "點一下就前進")


## 一天之內可以走遍各處，只有玩家選擇結束今天才會換日。
func test_only_the_player_ends_the_day() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	check(_texts(shell.screen).contains("準備期 第 1 天") and not _texts(shell.screen).contains("第 1 週"), "準備期不顯示養成週次")
	for id: String in ["mu", "yuan", "mu", "yuan"]:
		_travel(shell, id)
		_read(shell)
		_press(shell, "TalkButton")
		_read(shell)
		await _back(shell)
	check_eq(_session(shell).state.prep_day, 1, "切換畫面與地點不會換日")
	_press(shell, "EndDayButton")
	var note: String = _texts(shell.screen.modal)
	check(note.contains("第 2 天") and note.contains("不會花錢"), "先說明：%s" % note)
	_press(shell, "NoticeCloseButton")
	check_eq(_session(shell).state.prep_day, 1, "可以取消")
	_press(shell, "EndDayButton")
	_press(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), _session(shell).state.prep_day], [Routes.OFFICE, 2], "進入第 2 天")
	check(_texts(shell.screen).contains("準備期 第 2 天"), "顯示日期")
	check_eq([_session(shell).state.cash, _session(shell).state.week], [60000, 1], "不花錢也不過週")
	check_eq(_stored(EXPLORE).state.prep_day, 2, "換日後已保存")
	_press(shell, "EndDayButton")
	_press(shell, "NoticeConfirmButton")
	check_eq(_stored(EXPLORE).state.prep_day, 3, "工作室也可以結束今天")


## 簽約後不能再結束準備期，也不會接著播放簽約前沒看完的段落。
func test_signing_ends_the_preparation_period() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	check(_button(shell, "EndDayButton").visible and not _button(shell, "ScheduleButton").visible, "準備期")
	_gallery.show("13-office-mu")
	check(not _button(shell, "EndDayButton").visible and _button(shell, "ScheduleButton").visible, "簽約後換成行程")


## 筆記不可列出還沒得知的事，也不可暗示還有多少。
func test_notes_do_not_reveal_unknown_facts() -> void:
	var shell: AppShell = await _open()
	for screen_name: String in ["08-profile-mu-unknown", "08c-profile-mu-auditioned", "08d-profile-yuan-auditioned", "08e-candidates-partial", "08f-candidates-ready"]:
		_gallery.show(screen_name)
		var shown: String = _texts(shell.screen)
		for id: String in PLACES:
			var texts: Dictionary[String, String] = _session(shell).catalog.people.persons[id].facts
			for fact: String in texts:
				if not _session(shell).state.candidates[id].facts.has(fact):
					check(not shown.contains(texts[fact]), "%s 不應出現「%s」" % [screen_name, texts[fact]])


## 該聊的都聊完之後，不會要玩家繼續空等。
func test_hints_stop_asking_to_wait_when_nothing_is_left() -> void:
	var shell: AppShell = await _open()
	_gallery.show("03-office")
	var session: GameSession = _session(shell)
	for id: String in PLACES:
		var journey: Playthrough = Playthrough.new(shell.context.content.story, session, id, Playthrough.by_score(1))
		journey.play(Story.MEET)
		for day: int in 12:
			session.end_day()
			journey.play(Story.TALK)
	shell.open(Routes.OFFICE, {}, true)
	check(_texts(shell.screen).contains("可以請他們試演看看"), "工作室")
	_travel(shell, "mu")
	check(not _texts(shell.screen).contains("改天再來"), "地點")


## 換日前後各存一次。換日前的內容不會因為沒有觸發存檔而遺失。
func test_ending_the_day_saves_first() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	_press(shell, "AdvanceButton")
	await _back(shell)
	var days: Array[int] = []
	shell.context.service.autosaved.connect(func(_result: SaveResult) -> void: days.append(_stored(EXPLORE).state.prep_day))
	_press(shell, "EndDayButton")
	_press(shell, "NoticeConfirmButton")
	check_eq(days, [1, 2] as Array[int], "換日前與換日後")
	check(_stored(EXPLORE).state.story.read.has("mu_first_open1"), "讀到一半的內容也在")


## 播放途中離開，之後可以再次進入，不會卡住或憑空完成。
func test_leaving_a_dialogue_midway() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	await _back(shell)
	check_eq(shell.current_route(), Routes.CITY_MAP, "相遇途中返回地圖")
	check(not _session(shell).knows("mu", CandidateState.Mark.MET), "還不算遇見")
	_travel(shell, "mu")
	_read(shell)
	await _next_day(shell, "mu")
	_press(shell, "TalkButton")
	await _back(shell)
	check_eq(shell.current_route(), Routes.LOCATION, "交談途中返回地點")
	check(not _button(shell, "NextButton").visible, "沒聊完不能試演")
	check_eq(_button(shell, "TalkButton").text, "上前交談", "當天仍可接著聊完")
	_press(shell, "TalkButton")
	_read(shell)
	check(_button(shell, "NextButton").visible, "聊完後可以試演")


## 由畫面操作：願意看合約，按下簽約後被拒絕，回到原本的地方。重新來過之後才能簽。
func test_a_refusal_is_explained_and_can_be_overcome() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open()
		_gallery.show("03-office")
		var session: GameSession = _session(shell)
		var journey: Playthrough = Playthrough.new(shell.context.content.story, session, id, Playthrough.by_score(-1)).run()
		shell.open(Routes.PROFILE, {"artist": id})
		_press(shell, "SignButton")
		_read(shell, ["contract"])
		check("%s_refuse_read1" % id in session.state.story.read, "看完合約後，由對方說明")
		check(session.state.artist == null and not session.state.candidates[id].talks.is_started(), "沒有開始談判")
		check_eq(shell.current_route(), Routes.PROFILE, "回到談簽約之前的地方")
		check(not _texts(shell.screen).contains("評價"), "不顯示分數")
		journey.start_over()
		shell.open(Routes.PROFILE, {"artist": id}, true)
		_press(shell, "SignButton")
		_read(shell, ["contract"])
		_press(shell, "AcceptButton")
		_press(shell, "SignButton")
		_press(shell, "NoticeConfirmButton")
		check(session.is_signed(id), "重新來過之後可以簽約")
		tear_down()
		await tree.process_frame


func test_signing_twice_is_impossible() -> void:
	var shell: AppShell = await _open()
	_gallery.show("11-contract-mu")
	var service: GameService = shell.context.service
	var saves: Array[int] = [0]
	service.autosaved.connect(func(_result: SaveResult) -> void: saves[0] += 1)
	shell.context.motion.instant = false
	_press(shell, "SignButton")
	var confirm: Button = _button(shell, "NoticeConfirmButton")
	var contract: ContractScreen = shell.screen
	for press: int in 5:
		confirm.pressed.emit()
		contract._sign()
	check_eq(saves[0], 1, "只簽約並存檔一次")
	check(service.session.is_signed("mu") and service.session.is_rival("yuan"), "結果正確")
	await ScreenGallery.settled(shell)
	check_eq(shell.current_route(), Routes.DIALOGUE, "進入簽約劇情")
	shell.context.motion.instant = true
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "返回鍵回到工作室，不會回到合約")
	shell.open(Routes.CONTRACT, {"artist": "yuan"})
	check(_button(shell, "SignButton").disabled, "已簽約後不能再簽另一位")


func test_places_and_people_change_after_signing() -> void:
	var shell: AppShell = await _open()
	_gallery.show("13-office-mu")
	_travel(shell, "mu")
	check_eq(shell.current_route(), Routes.LOCATION, "不再播放相遇")
	check(not shell.screen.get_node("%Actions").visible, "簽約的藝人不在原地")
	check_eq((shell.screen.get_node("%Character") as CharacterView).character_id, "", "沒有立繪")
	_press(shell, "NextButton")
	_travel(shell, "yuan")
	check_eq(shell.current_route(), Routes.LOCATION, "對手也不播放相遇")
	check(not _button(shell, "NextButton").visible and not _button(shell, "ObserveButton").visible, "不能再試演或簽約")
	_press(shell, "TalkButton")
	check(_texts(shell.screen).contains("第一次見面") or _texts(shell.screen).contains("久仰"), "從未見過的對手先自我介紹")
	_read(shell)
	_press(shell, "ProfileButton")
	check(_button(shell, "SignButton").disabled, "對手的資料不能簽約")
	_gallery.show("13-office-mu")
	_press(shell, "ArtistButton")
	check_eq(shell.current_route(), Routes.PROFILE, "旗下藝人的資料")
	_press(shell, "SignButton")
	check(_texts(shell.screen).contains("練習室"), "旗下藝人的台詞")
	_read(shell)
	check_eq(shell.current_route(), Routes.PROFILE, "聊完回到資料")


## 由人物資料重看試演後，返回一次就離開，不會堆疊相同的畫面。
func test_replaying_the_audition_does_not_pile_up_screens() -> void:
	var shell: AppShell = await _open()
	_gallery.show("13-office-mu")
	_gallery.show("05c-riverside-ready")
	_press(shell, "ProfileButton")
	for replay: int in 3:
		_press(shell, "AgainButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.PROFILE, "第 %d 次重看後回到資料" % (replay + 1))
	check_eq(_session(shell).known_ability("mu", "sing"), _session(shell).state.candidates["mu"].potential.start["sing"], "能力沒有增加")
	await _back(shell)
	check_eq(shell.current_route(), Routes.LOCATION, "返回一次就離開")


## 即使場景沒有任何可顯示的台詞，點一下也能離開。
func test_an_empty_scene_never_traps_the_player() -> void:
	var shell: AppShell = await _open()
	_gallery.show("05-riverside")
	var data: Dictionary = Stories.data(ContentLoader.STORY_PATH)
	for scene: Dictionary in data["scenes"]:
		if scene["artist"] == "mu" and scene["action"] == Story.OBSERVE:
			for node: Dictionary in scene["nodes"]:
				node["once"] = true
				_session(shell).state.story.read[node["id"]] = 1
	_gallery.use_story(Story.from_data(data))
	_press(shell, "ObserveButton")
	check_eq(shell.current_route(), Routes.DIALOGUE, "進入空的場景")
	_press(shell, "AdvanceButton")
	check_eq(shell.current_route(), Routes.LOCATION, "點一下離開")


## 失敗時說明原因並可重試，遊戲不受影響。
func test_failed_autosave_can_be_retried() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	_gallery.show("11-contract-mu")
	files.broken = true
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check_eq(shell.current_route(), Routes.DIALOGUE, "劇情照常進行")
	check_eq(_button(shell, "NoticeConfirmButton").text, "重試", "提醒並可重試")
	check(_texts(shell.screen.modal).contains("自動存檔失敗"), "說明失敗")
	check(_session(shell).is_signed("mu"), "簽約仍然有效")
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check(shell.screen.modal.is_open() and _texts(shell.screen.modal).contains("自動存檔失敗"), "再次失敗會再次提醒")
	files.broken = false
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check(_texts(shell.screen.modal).contains("存好了"), "重試成功")
	check(_stored(AUTO).is_signed("mu"), "進度已寫入")
	_press(shell, "NoticeCloseButton")
	_read(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "之後照常回到工作室")


## 換場途中發生的失敗，等新畫面出現後才提醒，不會隨著舊畫面消失。
func test_failure_during_a_transition_is_not_lost() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	_gallery.show("11-contract-mu")
	files.broken = true
	shell.context.motion.instant = false
	_press(shell, "SignButton")
	shell.screen.modal._settle_until = 0
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "換場途中先不提醒")
	await ScreenGallery.settled(shell)
	check_eq(shell.current_route(), Routes.DIALOGUE, "新畫面")
	check(shell.screen.modal.is_open() and _texts(shell.screen.modal).contains("自動存檔失敗"), "在新畫面提醒")


func test_declining_the_retry_lets_the_player_continue() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	_gallery.show("11b-contract-yuan")
	files.broken = true
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	_press(shell, "NoticeCloseButton")
	_read(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "可以繼續")
	check(not shell.screen.modal.is_open(), "不會一直重複提醒")
	files.broken = false
	_press(shell, "SaveButton")
	(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
	check(_stored(THREE).is_signed("yuan"), "仍可手動存檔")


## 每個階段存檔、回標題再讀回，都接續原本的進度。
## 讀取的進度會在之後取代自動欄位裡的另一份進度，確認視窗說明之後才讀取。
func _accept_autosave_warning(shell: AppShell) -> void:
	check(shell.screen.get_node("%NoticeBody").text.contains("「自動」欄位裡"), "說明自動欄位會被取代：%s" % shell.screen.get_node("%NoticeBody").text)
	_press(shell, "NoticeConfirmButton")


func test_saving_and_loading_at_every_stage() -> void:
	var shell: AppShell = await _open()
	var stages: Array[Array] = [[], [Story.MEET], [Story.MEET, Story.OBSERVE], [Story.MEET, Story.OBSERVE, Story.TALK],
		[Story.MEET, Story.TALK, Story.AUDITION], [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]]
	for stage: Array in stages + [["signed"]]:
		_gallery.show("03-office")
		if stage == ["signed"]:
			_gallery.sign_with("mu")
			shell.open(Routes.OFFICE, {}, true)
		else:
			_gallery.play("mu", stage)
		var expected: Dictionary = SaveCodec.encode(_session(shell), 0, "")
		_gallery.store.delete(THREE)
		_press(shell, "SaveButton")
		(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
		_press(shell, "NoticeCloseButton")
		shell.open(Routes.TITLE, {}, true)
		check(shell.context.state() == null, "回到標題後遊戲已結束")
		_press(shell, "LoadButton")
		(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
		if stage == ["signed"]:
			# 簽約後換頁就會保存，因此自動欄位已經是這一局，沒有別的進度會被取代。
			check(GameService.is_same_save(_stored(AUTO), _stored(THREE)) and not shell.screen.modal.is_open(), "不必提醒")
		else:
			# 自動欄位裡是預先放入的另一份進度，簽約之後就會取代它。
			_accept_autosave_warning(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "%s：讀檔後回到工作室" % [stage])
		check_eq(SaveCodec.encode(_session(shell), 0, ""), expected, "%s：進度完全相同" % [stage])
		_travel(shell, "mu")
		check_eq(shell.current_route(), Routes.DIALOGUE if stage.is_empty() else Routes.LOCATION, "%s：已遇見就不重播" % [stage])


## 讀取由第 1 版開始的已簽約進度，直接看到簽約後的工作室。
func test_progress_that_began_in_schema_1_opens_the_signed_studio() -> void:
	var shell: AppShell = await _open()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/schema_10_from_1_planning.json")
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	_press(shell, "LoadButton")
	(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
	_accept_autosave_warning(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "讀檔")
	var office: String = _texts(shell.screen)
	for expected: String in ["許知遠", "第 3 週", "62,000 元", "江沐禾"]:
		check(office.contains(expected), "工作室應顯示「%s」" % expected)
	_travel(shell, "yuan")
	check(not shell.screen.get_node("%Actions").visible, "不必重新簽約")


## 模擬對話途中程式被關閉：只留下磁碟上的檔案，重新開啟後接續。
func test_exploration_survives_a_sudden_exit() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	_read(shell)
	await _next_day(shell, "mu")
	_press(shell, "TalkButton")
	_advance_until(shell, func() -> bool: return shell.screen.get_node("%Choices").visible)
	_choose(shell, "rookie")
	var expected: GameSession = _session(shell)
	var formal: String = FileAccess.get_md5(_gallery.store.path(AUTO))
	shell.queue_free()
	await tree.process_frame

	shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	shell.context = UiContext.new(_gallery.store, SettingsStore.new(ScreenGallery.SETTINGS_PATH), ArtLibrary.new(), ReadLog.new(ScreenGallery.READ_LOG_PATH))
	_viewport.add_child(shell)
	shell.context.motion.instant = true
	_gallery.shell = shell
	_press(shell, "LoadButton")
	var ticket: SaveTicket = shell.screen.get_node("%%Tickets/Ticket%d" % EXPLORE)
	check(ticket.get_node("%DetailLabel").text.contains("見過 1 位"), "票根顯示探索進度")
	ticket.pressed.emit()
	_accept_autosave_warning(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "讀回探索")
	check_eq(_session(shell).state.story.choices, expected.state.story.choices, "選擇還在")
	check(_session(shell).knows("mu", CandidateState.Mark.MET), "相遇還在")
	check_eq(FileAccess.get_md5(_gallery.store.path(AUTO)), formal, "上一局的自動存檔不變")
	_travel(shell, "mu")
	check_eq(shell.current_route(), Routes.LOCATION, "不必重新相遇")


## 拜訪以日期計算，同一天來回不重複。拜訪也會在離開前補存。
func test_visits_are_counted_by_day() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	_read(shell)
	await _back(shell)
	_travel(shell, "mu")
	var mu: CandidateState = _session(shell).state.candidates["mu"]
	check_eq(mu.visits, [1] as Array[int], "同一天只算一次")
	await _next_day(shell, "mu")
	check_eq([mu.visits, _session(shell).state.candidates["yuan"].visits], [[1, 2] as Array[int], [] as Array[int]], "第二天")
	check(not shell.context.service.is_progress_saved(), "還沒寫入")
	shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check_eq(_stored(EXPLORE).state.candidates["mu"].visits, [1, 2] as Array[int], "切到背景時補存")


## 切到背景或關閉視窗時，把沒有觸發存檔的閱讀進度也寫入。
func test_leaving_the_app_saves_what_was_read() -> void:
	for event: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_CLOSE_REQUEST]:
		var shell: AppShell = await _open()
		_new_game(shell)
		shell.propagate_notification(event)
		check(_stored(EXPLORE) == null, "還沒探索時不寫入")
		_travel(shell, "yuan")
		_press(shell, "AdvanceButton")
		check(_stored(EXPLORE) == null, "只讀了旁白")
		shell.propagate_notification(event)
		check_eq(_stored(EXPLORE).state.story.read.size(), _session(shell).state.story.read.size(), "已讀紀錄寫入")
		_gallery.show("13-office-mu")
		# 簽約後的進度也要保存，但沒有變動時不重寫。
		shell.context.service.flush_progress()
		var formal: String = FileAccess.get_md5(_gallery.store.path(AUTO))
		shell.propagate_notification(event)
		check_eq(FileAccess.get_md5(_gallery.store.path(AUTO)), formal, "沒有變動時不因切換背景改寫自動存檔")
		_session(shell).set_slot(0, "shift")
		shell.propagate_notification(event)
		check_eq(_stored(AUTO).current_plan().slots, {0: "shift"} as Dictionary[int, String], "排到一半的行程寫入自動槽")
		tear_down()
		await tree.process_frame


## 探索時每個選擇都會存檔，因此同一個問題只提醒一次，恢復後才會再次提醒。
func test_exploration_save_failure_is_reported_once() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	_new_game(shell)
	files.broken = true
	_travel(shell, "mu")
	_read(shell)
	await tree.process_frame
	check(shell.screen.modal.is_open() and _texts(shell.screen.modal).contains("自動存檔失敗"), "第一次失敗會提醒")
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check(shell.screen.modal.is_open(), "重試仍失敗時再次說明")
	_press(shell, "NoticeCloseButton")
	await _back(shell)
	_press(shell, "EndDayButton")
	_press(shell, "NoticeConfirmButton")
	check_eq(_session(shell).state.prep_day, 1, "存不進去時先不換日")
	check(_texts(shell.screen.modal).contains("今天的進度沒有自動存好"), "說明原因")
	_press(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), _session(shell).state.prep_day], [Routes.OFFICE, 2], "玩家仍可決定結束")
	await tree.process_frame
	if shell.screen.modal.is_open():
		_press(shell, "NoticeCloseButton")
	_travel(shell, "mu")
	_press(shell, "TalkButton")
	_read(shell)
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "選擇先繼續後不再打斷")
	await _back(shell)
	await _back(shell)
	await _back(shell)
	check(_texts(shell.screen.modal).contains("探索進度沒有保存"), "離開前仍如實說明")
	_press(shell, "NoticeCloseButton")
	files.broken = false
	await _back(shell)
	check(_texts(shell.screen.modal).contains("已自動保存"), "恢復後離開前會補存")
	check(_stored(EXPLORE).knows("mu", CandidateState.Mark.TALKED), "進度已寫入")


## 換了一局，或失敗原因改變時要再提醒。
func test_exploration_save_failure_is_reported_again_for_another_game() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	files.broken = true
	for count: int in 2:
		_new_game(shell)
		_travel(shell, "mu")
		_read(shell)
		await tree.process_frame
		check(shell.screen.modal.is_open() and _texts(shell.screen.modal).contains("自動存檔失敗"), "第 %d 局都會提醒" % (count + 1))
		_press(shell, "NoticeCloseButton")
		if count == 0:
			shell.open(Routes.TITLE, {}, true)
	# 換成較新版本寫入的檔案，失敗原因由無法寫入變成不可覆寫。
	var file: FileAccess = FileAccess.open(_gallery.store.path(EXPLORE), FileAccess.WRITE)
	file.store_string("{\"schema\":%d," % (SaveMigrations.CURRENT_SCHEMA + 1))
	file.close()
	_press(shell, "ObserveButton")
	_read(shell)
	await tree.process_frame
	check(shell.screen.modal.is_open(), "原因改變時再次說明")


## 離開時寫入失敗，要在還能補救的地方說明，不能等到標題畫面才提醒。
func test_failed_save_on_leaving_is_explained_before_the_game_ends() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _open(files)
	_new_game(shell)
	_travel(shell, "mu")
	_press(shell, "AdvanceButton")
	files.broken = true
	await _back(shell)
	await _back(shell)
	await _back(shell)
	check(_texts(shell.screen.modal).contains("探索進度沒有保存"), "離開前說明：%s" % _texts(shell.screen.modal))
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	await tree.process_frame
	check_eq(shell.current_route(), Routes.TITLE, "回到標題")
	check(not shell.screen.modal.is_open(), "標題畫面不再跳出無法重試的提醒")


func test_deleting_the_exploration_save_warns_before_leaving() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	_read(shell)
	shell.open(Routes.SAVES)
	_press(shell, "DeleteTab")
	(shell.screen.get_node("%%Tickets/Ticket%d" % EXPLORE) as Button).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	shell.open(Routes.OFFICE, {}, true)
	await _back(shell)
	check(_texts(shell.screen.modal).contains("探索進度沒有保存"), "不可說已經保存：%s" % _texts(shell.screen.modal))


func test_loading_an_older_exploration_warns_about_the_current_one() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	shell.context.service.save_game(THREE)
	_travel(shell, "yuan")
	_read(shell)
	shell.open(Routes.SAVES)
	_press(shell, "LoadTab")
	(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
	check(_texts(shell.screen.modal).contains("還有另一份進度，繼續探索後會被取代"), "先提醒：%s" % _texts(shell.screen.modal))
	_press(shell, "NoticeCloseButton")
	(shell.screen.get_node("%%Tickets/Ticket%d" % EXPLORE) as Button).pressed.emit()
	check(not _texts(shell.screen.modal).contains("另一份進度"), "讀取探索欄位本身不必提醒")


func test_new_game_warns_about_both_automatic_saves() -> void:
	var shell: AppShell = await _open()
	_gallery.show("05-riverside")
	shell.open(Routes.TITLE, {}, true)
	_press(shell, "StartButton")
	var warning: String = _texts(shell.screen.modal)
	check(warning.contains("探索存檔裡有還沒簽約的進度") and warning.contains("自動存檔裡有第 2 週的進度"), "兩份都提醒：%s" % warning)
	_press(shell, "NoticeCloseButton")
	_gallery.store.delete(AUTO)
	_press(shell, "StartButton")
	check(not _texts(shell.screen.modal).contains("第 2 週"), "只提醒存在的那一份")
	_press(shell, "NoticeCloseButton")
	var file: FileAccess = FileAccess.open(_gallery.store.path(EXPLORE), FileAccess.WRITE)
	file.store_string("{\"schema\":%d," % (SaveMigrations.CURRENT_SCHEMA + 1))
	file.close()
	_press(shell, "StartButton")
	check(_texts(shell.screen.modal).contains("「探索」的欄位裡有目前讀不出來的檔案"), "指出讀不出來的欄位")
	_press(shell, "NoticeCloseButton")
	var unreadable: String = FileAccess.get_file_as_string(_gallery.store.path(EXPLORE))
	_gallery.show("13-office-mu")
	shell.context.service.save_game(AUTO)
	file = FileAccess.open(_gallery.store.path(EXPLORE), FileAccess.WRITE)
	file.store_string(unreadable)
	file.close()
	shell.open(Routes.TITLE, {}, true)
	_press(shell, "StartButton")
	warning = _texts(shell.screen.modal)
	check(warning.contains("「探索」的欄位裡有目前讀不出來的檔案") and warning.contains("自動存檔裡有第 1 週的進度"), "另一個欄位仍會被取代，也要提醒：%s" % warning)


func test_automatic_saves_cannot_be_written_by_hand() -> void:
	var shell: AppShell = await _open()
	_gallery.show("14-saves")
	for slot: SaveStore.Slot in [AUTO, EXPLORE]:
		check((shell.screen.get_node("%%Tickets/Ticket%d" % slot) as Button).disabled, "存檔時不可選")
	_press(shell, "LoadTab")
	check(not (shell.screen.get_node("%%Tickets/Ticket%d" % EXPLORE) as Button).disabled, "讀檔時可以選")


## 相遇途中按返回再重來：說過的話不再詢問，也不能改走另一條路線。
func test_leaving_the_meeting_does_not_reopen_the_choice() -> void:
	var shell: AppShell = await _open()
	var context: UiContext = shell.context
	var errors: PackedStringArray = []
	_gallery.use_story(StoryWalker.load_draft(Stories.MEETINGS, context.service.catalog, errors))
	_new_game(shell)
	_travel(shell, "mu")
	_advance_until(shell, func() -> bool: return shell.screen.get_node("%Choices").visible)
	check_eq(shell.screen.get_node("%Choices").get_child_count(), 4, "第一次有四個選項")
	_choose(shell, "song")
	await _back(shell)
	var events: int = _session(shell).state.candidates["mu"].relationship.events.size()
	_travel(shell, "mu")
	_advance_until(shell, func() -> bool: return (shell.screen as DialogueScreen)._player.step.id == "mu_first_ask")
	check(not shell.screen.get_node("%Choices").visible and shell.screen.get_node("%SkipButton").visible, "不再顯示選項，可以略過")
	_advance_until(shell, func() -> bool: return shell.screen.get_node("%Choices").visible)
	check_eq((shell.screen as DialogueScreen)._player.step.id, "mu_first_song_ask", "沿著原本的路線，停在還沒回答的問題")
	check_eq(_session(shell).state.candidates["mu"].relationship.events.size(), events, "沒有多拿效果")


## 關係數值不可顯示。只改變數值、其他完全相同時，每個畫面的文字都必須一樣。
func test_relationship_values_never_reach_the_screen() -> void:
	var shell: AppShell = await _open()
	var people: People = shell.context.service.catalog.people
	for screen_name: String in ScreenGallery.NAMES:
		# 存檔時間會隨執行時刻改變，與關係無關。
		if screen_name.begins_with("14"):
			continue
		# 會走完整條路線的畫面，信任不同時看到的劇情本來就不同，另外檢查。簽約後的印象會反映忠誠度，見 test_loyalty。
		if screen_name in ["07f-studio-mu", "07g-mother-yuan", "08g-notes-mu-full", "08h-notes-yuan-full"] or screen_name.begins_with("13") and screen_name.contains("-profile-"):
			continue
		# 先看過一次，兩次比較才會同樣出現快轉。
		_gallery.show(screen_name)
		var seen: Array[String] = []
		for value: int in [37, 83]:
			for person: People.Person in people.persons.values():
				for axis: String in People.AXES:
					person.initial[axis] = value
			_gallery.show(screen_name)
			# 天賦頁左側的印象也反映忠誠度，因此只比對天賦的內容。
			seen.append(_texts(shell.screen.get_node("%Traits") if screen_name.contains("-traits-") else shell.screen))
		check(seen[0] and seen[0] == seen[1], "%s 的文字受到關係數值影響" % screen_name)
	for id: String in PLACES:
		_gallery.show("08%s-notes-%s-full" % ["g" if id == "mu" else "h", id])
		var before: String = _texts(shell.screen)
		var start: Dictionary[String, int] = _session(shell).state.candidates[id].relationship.start
		for axis: String in start:
			start[axis] = 5
		shell.open(Routes.PROFILE, {"artist": id})
		shell.screen.show_tab(ProfileScreen.Tab.NOTES)
		check_eq(_texts(shell.screen), before, "%s 的筆記只看得知的事" % id)


func test_starting_over_forgets_the_previous_exploration() -> void:
	var shell: AppShell = await _open()
	_gallery.show("08f-candidates-ready")
	shell.open(Routes.TITLE, {}, true)
	_new_game(shell)
	for id: String in PLACES:
		check(_session(shell).state.candidates[id].marks.is_empty(), "%s 尚未遇見" % id)
	check(_session(shell).state.story.read.is_empty(), "劇情從頭開始")


## 已完成的畫面不再標示原型，未完成的功能仍清楚說明。
func test_prototype_labels_are_gone_but_unfinished_work_is_marked() -> void:
	var shell: AppShell = await _open()
	for screen_name: String in ScreenGallery.NAMES:
		_gallery.show(screen_name)
		check(not _texts(shell).contains("原型"), "%s 不應再出現「原型」" % screen_name)
	_gallery.show("13-office-mu")
	check(_texts(shell.screen).contains("行程未開放"), "行程標示未開放")


## 可隨時切換成寫入失敗的檔案層。
class SwitchableFiles extends SaveFiles:
	var broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if broken else super(path, bytes)
