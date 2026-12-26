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


func _choose(shell: AppShell, option: String) -> void:
	var choices: Node = shell.screen.get_node("%Choices")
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

		_travel(shell, id)
		check_eq(shell.current_route(), Routes.DIALOGUE, "第一次造訪先遇見")
		_read(shell)
		check_eq(shell.current_route(), Routes.LOCATION, "遇見後留在當地")
		check(not _button(shell, "NextButton").visible, "交談前不能安排試演")
		_press(shell, "ObserveButton")
		_read(shell)
		check(_texts(shell.screen).contains(shell.context.world.profiles[id].hint), "觀察後得到線索")
		_press(shell, "TalkButton")
		_read(shell)
		check_eq(_button(shell, "NextButton").text, "安排試演", "交談後可以試演")
		_press(shell, "NextButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.PROFILE, "試演後看人物資料")
		check(_texts(shell.screen).contains(str(catalog.artists[id].abilities[main])), "揭露主能力")
		_press(shell, "SignButton")
		_read(shell, ["contract"])
		check_eq(shell.current_route(), Routes.CONTRACT, "合約")
		check(session.state.artist == null, "看合約還不算簽約")
		_press(shell, "SignButton")
		check(_texts(shell.screen.modal).contains(catalog.artists[other].name) and _texts(shell.screen.modal).contains(shell.context.world.rival), "說明另一位的去向")
		_press(shell, "NoticeConfirmButton")

		check(session.is_signed(id) and session.is_rival(other), "正式簽約")
		check_eq(shell.current_route(), Routes.DIALOGUE, "簽約成功劇情")
		check(_stored(AUTO) != null and _stored(AUTO).is_signed(id), "已自動存檔")
		_read(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "回到工作室")
		var office: String = _texts(shell.screen)
		for expected: String in [catalog.artists[id].name, "歌藝 %d" % catalog.artists[id].abilities["sing"], "演技 %d" % catalog.artists[id].abilities["act"],
				"疲勞 0", "60,000 元", "第 1 週", shell.context.world.rival, catalog.artists[other].name, "還沒有開放"]:
			check(office.contains(expected), "工作室應顯示「%s」" % expected)
		check(_button(shell, "ScheduleButton").disabled and _button(shell, "ScheduleButton").text.contains("未開放"), "行程標示未開放")
		check_eq([session.state.week, session.state.cash], [1, catalog.starting_cash], "探索與簽約不花錢也不過週")
		tear_down()
		await tree.process_frame


func test_contract_terms_come_from_the_catalog() -> void:
	var shell: AppShell = await _open()
	var catalog: Catalog = shell.context.content.catalog
	catalog.share_percent = 35
	catalog.rent = 9100
	_gallery.show("11-contract-mu")
	var paper: String = _texts(shell.screen)
	for expected: String in ["35%", "65%", "9,100 元", "課程費用", "首月只能簽下一位"]:
		check(paper.contains(expected), "合約應顯示「%s」" % expected)
	_press(shell, "SignButton")
	check(_texts(shell.screen.modal).contains("許知遠會加入對手「岸線娛樂」"), "確認視窗說明另一位的去向")


func test_visiting_both_people_before_deciding() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	for id: String in ["mu", "yuan"]:
		_travel(shell, id)
		_read(shell)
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
	check_eq(notes.count("320"), 2, "兩位各揭露一項")
	check_eq(notes.count("？"), 2, "另一項能力仍未知")
	check_eq(notes.count("可以簽約"), 2, "兩位都可以簽約")
	(shell.screen.get_node("%Columns").get_child(1).get_node("Button") as Button).pressed.emit()
	_press(shell, "SignButton")
	_read(shell, ["later"])
	check_eq(shell.current_route(), Routes.PROFILE, "婉拒後回到原處")
	check(_session(shell).state.artist == null, "沒有簽約")
	check(_session(shell).can_sign("mu") and _session(shell).can_sign("yuan"), "仍可選任何一位")
	check_eq(_session(shell).state.story.choices["yuan_invite_ask"], "later", "記得婉拒過")


## 簽約前，任何畫面都不可透露還沒揭露的數值與潛力上限。
func test_unknown_abilities_never_appear_on_screen() -> void:
	var shell: AppShell = await _open()
	for screen_name: String in ["05-riverside", "05b-riverside-observed", "08-profile-mu-unknown", "08b-profile-mu-talked", "08e-candidates-partial", "09-audition-mu"]:
		_gallery.show(screen_name)
		for number: String in ["320", "180", "900", "500"]:
			check(not _texts(shell.screen).contains(number), "%s 不應出現 %s" % [screen_name, number])
	for screen_name: String in ["08c-profile-mu-auditioned", "08f-candidates-ready", "09b-audition-mu-reveal", "11-contract-mu", "12-signed-mu", "13-office-mu"]:
		_gallery.show(screen_name)
		for number: String in ["900", "500"]:
			check(not _texts(shell.screen).contains(number), "%s 不應出現上限 %s" % [screen_name, number])
	_gallery.show("08c-profile-mu-auditioned")
	check(_texts(shell.screen).contains("320") and not _texts(shell.screen).contains("180"), "試演只揭露主能力")
	_gallery.show("08-profile-mu-unknown")
	var unknown: String = _texts(shell.screen)
	check(not unknown.contains("23") and not unknown.contains("歌手") and unknown.contains("外表"), "交談前只知道外表")


func test_skipping_reaches_the_same_result() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "yuan")
	_press(shell, "SkipButton")
	check_eq(shell.current_route(), Routes.LOCATION, "略過相遇")
	for step: Array in [["TalkButton", ["yuan_talk_ask", "yuan_dream_ask"]], ["NextButton", ["yuan_audition_ask"]]]:
		_press(shell, step[0])
		for question: String in step[1]:
			_press(shell, "SkipButton")
			check_eq((shell.screen as DialogueScreen)._player.step.id, question, "停在選項，不替玩家決定")
			check(not _button(shell, "SkipButton").visible, "選擇時不能略過")
			_choose(shell, "")
		_press(shell, "SkipButton")
	check_eq(shell.current_route(), Routes.PROFILE, "略過到試演結束")
	check(_session(shell).can_sign("yuan"), "略過不會遺失簽約資格")
	check_eq(_session(shell).known_ability("yuan", "act"), 320, "略過不會遺失揭露")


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
	_press(shell, "TalkButton")
	await _back(shell)
	check_eq(shell.current_route(), Routes.LOCATION, "交談途中返回地點")
	check(not _button(shell, "NextButton").visible, "沒聊完不能試演")
	_press(shell, "TalkButton")
	_read(shell)
	check(_button(shell, "NextButton").visible, "聊完後可以試演")


func test_signing_twice_is_impossible() -> void:
	var shell: AppShell = await _open()
	_gallery.show("11-contract-mu")
	var service: GameService = shell.context.service
	var saves: Array[int] = [0]
	service.autosaved.connect(func(_result: SaveResult) -> void: saves[0] += 1)
	shell.curtain.instant = false
	_press(shell, "SignButton")
	var confirm: Button = _button(shell, "NoticeConfirmButton")
	var contract: ContractScreen = shell.screen
	for press: int in 5:
		confirm.pressed.emit()
		contract._sign()
	check_eq(saves[0], 1, "只簽約並存檔一次")
	check(service.session.is_signed("mu") and service.session.is_rival("yuan"), "結果正確")
	await tree.create_timer(Curtain.DURATION * 2 + 0.3).timeout
	check_eq(shell.current_route(), Routes.DIALOGUE, "進入簽約劇情")
	shell.curtain.instant = true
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
	check_eq(_session(shell).known_ability("mu", "sing"), 320, "能力沒有增加")
	await _back(shell)
	check_eq(shell.current_route(), Routes.LOCATION, "返回一次就離開")


## 即使場景沒有任何可顯示的台詞，點一下也能離開。
func test_an_empty_scene_never_traps_the_player() -> void:
	var shell: AppShell = await _open()
	_gallery.show("05-riverside")
	for scene: Story.Scene in shell.context.content.story.scenes.values():
		if scene.id == "mu_observe":
			for step: Story.Step in scene.steps:
				step.once = true
				_session(shell).state.story.read[step.id] = true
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
	shell.curtain.instant = false
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "換場途中先不提醒")
	await tree.create_timer(Curtain.DURATION * 2 + 0.3).timeout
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
		check_eq(shell.current_route(), Routes.OFFICE, "%s：讀檔後回到工作室" % [stage])
		check_eq(SaveCodec.encode(_session(shell), 0, ""), expected, "%s：進度完全相同" % [stage])
		_travel(shell, "mu")
		check_eq(shell.current_route(), Routes.DIALOGUE if stage.is_empty() else Routes.LOCATION, "%s：已遇見就不重播" % [stage])


## 讀取第 1 版的已簽約存檔，直接看到簽約後的工作室。
func test_schema_1_save_opens_the_signed_studio() -> void:
	var shell: AppShell = await _open()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/schema_1_planning.json")
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	_press(shell, "LoadButton")
	(shell.screen.get_node("%%Tickets/Ticket%d" % THREE) as Button).pressed.emit()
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
	_press(shell, "TalkButton")
	_press(shell, "SkipButton")
	_choose(shell, "crowd")
	var expected: GameSession = _session(shell)
	var formal: String = FileAccess.get_md5(_gallery.store.path(AUTO))
	shell.queue_free()
	await tree.process_frame

	shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	shell.context = UiContext.new(_gallery.store, SettingsStore.new(ScreenGallery.SETTINGS_PATH), ArtLibrary.new())
	_viewport.add_child(shell)
	shell.curtain.instant = true
	_gallery.shell = shell
	_press(shell, "LoadButton")
	var ticket: SaveTicket = shell.screen.get_node("%%Tickets/Ticket%d" % EXPLORE)
	check(ticket.get_node("%DetailLabel").text.contains("見過 1 位"), "票根顯示探索進度")
	ticket.pressed.emit()
	check_eq(shell.current_route(), Routes.OFFICE, "讀回探索")
	check_eq(_session(shell).state.story.choices, expected.state.story.choices, "選擇還在")
	check(_session(shell).knows("mu", CandidateState.Mark.MET), "相遇還在")
	check_eq(FileAccess.get_md5(_gallery.store.path(AUTO)), formal, "上一局的自動存檔不變")
	_travel(shell, "mu")
	check_eq(shell.current_route(), Routes.LOCATION, "不必重新相遇")


## 由地圖前往才算拜訪，看完對話回到地點不算。拜訪次數也會在離開前補存。
func test_travelling_from_the_map_counts_as_a_visit() -> void:
	var shell: AppShell = await _open()
	_new_game(shell)
	_travel(shell, "mu")
	_read(shell)
	_press(shell, "TalkButton")
	_read(shell)
	var mu: CandidateState = _session(shell).state.candidates["mu"]
	check_eq(mu.revisits, 0, "第一次見面")
	await _back(shell)
	_travel(shell, "mu")
	check_eq([mu.revisits, _session(shell).state.candidates["yuan"].revisits], [1, 0], "再次拜訪")
	check(not shell.context.service.is_exploration_saved(), "還沒寫入")
	shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check_eq(_stored(EXPLORE).state.candidates["mu"].revisits, 1, "切到背景時補存")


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
		var formal: String = FileAccess.get_md5(_gallery.store.path(AUTO))
		shell.propagate_notification(event)
		check_eq(FileAccess.get_md5(_gallery.store.path(AUTO)), formal, "簽約後不因切換背景改寫自動存檔")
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
	_press(shell, "TalkButton")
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
	context.content.story = StoryWalker.load_draft("res://docs/drafts/p1-3e-meetings.json", context.service.catalog, errors)
	_new_game(shell)
	_travel(shell, "mu")
	_press(shell, "SkipButton")
	check_eq(shell.screen.get_node("%Choices").get_child_count(), 4, "第一次有四個選項")
	_choose(shell, "song")
	await _back(shell)
	var events: int = _session(shell).state.candidates["mu"].relationship.events.size()
	_travel(shell, "mu")
	while (shell.screen as DialogueScreen)._player.step.id != "mu_first_ask":
		shell.screen.advance()
	check(not shell.screen.get_node("%Choices").visible and shell.screen.get_node("%SkipButton").visible, "不再顯示選項，可以略過")
	_press(shell, "SkipButton")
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
		var seen: Array[String] = []
		for value: int in [37, 83]:
			for person: People.Person in people.persons.values():
				for axis: String in People.AXES:
					person.initial[axis] = value
			_gallery.show(screen_name)
			seen.append(_texts(shell.screen))
		check(seen[0] and seen[0] == seen[1], "%s 的文字受到關係數值影響" % screen_name)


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
	_gallery.show("03-office")
	check(_texts(shell.screen).contains("行程未開放"), "行程標示未開放")


## 可隨時切換成寫入失敗的檔案層。
class SwitchableFiles extends SaveFiles:
	var broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if broken else super(path, bytes)
