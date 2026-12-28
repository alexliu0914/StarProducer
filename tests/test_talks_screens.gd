extends TestCase
## 談判桌與正式合約的操作：真實按鈕、連點、返回鍵、途中離開、存檔失敗，以及不洩漏上限。

const PLACES: Dictionary[String, String] = {"mu": "riverside", "yuan": "theatre"}

var _gallery: ScreenGallery
var _viewport: SubViewport


class UnwritableFiles extends SaveFiles:
	var broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if broken else super(path, bytes)


func _open(screen_name: String, files: SaveFiles = null) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new(), files)
	_gallery.show(screen_name)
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


func _text(shell: AppShell, label: String) -> String:
	return shell.screen.get_node("%" + label).text


func _talks(shell: AppShell, id: String) -> ContractTalks:
	return StateAccess.talks(shell.context.service.session.state, id)


func _back(shell: AppShell) -> void:
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame


## 讀到離開對話為止，選項一律選第一個。
func _read(shell: AppShell) -> void:
	for guard: int in 200:
		if shell.current_route() != Routes.DIALOGUE:
			return
		if shell.screen.get_node("%Choices").visible:
			(shell.screen as DialogueScreen)._settle_until = 0
			(shell.screen.get_node("%Choices").get_child(0) as Button).pressed.emit()
		else:
			_press(shell, "AdvanceButton")
	check(false, "對話沒有結束")


## 每按一次調整 5%，試算、比例與按鈕同步更新，但還沒提出之前不改變任何正式狀態。
func test_adjusting_only_changes_the_draft() -> void:
	var shell: AppShell = await _open("10d-talks-mu")
	var before: int = _talks(shell, "mu").moves.size()
	check(_button(shell, "CounterButton").disabled, "還沒調整不能反提案")
	check_eq([_text(shell, "AcceptButton"), _text(shell, "CountersLabel")], ["接受 70%", "反提案剩 3 次"], "目前的條件")
	for share: int in [75, 80, 85]:
		_press(shell, "MoreButton")
		check_eq([_text(shell, "CounterButton"), _text(shell, "AcceptButton")], ["提出 %d%%" % share, "接受 70%"], "提高時，接受的仍是對方目前的條件")
		check_eq(_text(shell, "SampleLabel"), "每 10,000 元　公司得 %s　江沐禾得 %s" % [UiTokens.money(share * 100), UiTokens.money(10000 - share * 100)], "試算")
		check_eq((shell.screen.get_node("%ShareBar") as ShareBar).company_share, share, "比例圖")
		check(_text(shell, "DraftLabel").contains("公司 %d%%" % share) and _text(shell, "DraftLabel").contains("目前公司 70%"), "同時看得到目前談到的條件")
	_press(shell, "MoreButton")
	check_eq((shell.screen as TalksScreen).draft, 85, "最高 85%")
	for step: int in 9:
		_press(shell, "LessButton")
	check_eq([_text(shell, "CounterButton"), (shell.screen as TalksScreen).draft], ["讓利到 50%", 50], "最低 50%")
	check_eq([_text(shell, "WarningLabel"), shell.screen.get_node("%WarningLabel").modulate.a], ["", 0.0], "新合約沒有付不出租金的問題")
	check_eq(_talks(shell, "mu").moves.size(), before, "沒有提出任何提案")


## 八種分成：談判桌、口語、正式合約、確認視窗與寫入的合約完全一致。
func test_every_share_reads_the_same_everywhere() -> void:
	var shell: AppShell = await _open("01-title")
	for share: int in range(50, 90, 5):
		for id: String in PLACES:
			var person: String = shell.context.content.catalog.artists[id].name
			var sample: String = "每 10,000 元　公司得 %s　%s得 %s" % [UiTokens.money(share * 100), person, UiTokens.money(10000 - share * 100)]
			_gallery.show("03-office")
			_gallery._open_table(id, share)
			await tree.process_frame
			check_eq([_text(shell, "AcceptButton"), _text(shell, "SampleLabel")], ["接受 %d%%" % share, sample], "談判桌")
			check(_text(shell, "StanceLabel").contains(SpokenText.SHARES[share]), "%d%% 的口語：%s" % [share, _text(shell, "StanceLabel")])
			_check_bar(shell, share)
			_press(shell, "AcceptButton")
			await tree.process_frame
			check_eq(_text(shell, "SampleLabel"), sample, "正式合約")
			_check_bar(shell, share)
			_press(shell, "SignButton")
			check(_text(shell, "NoticeBody").contains("公司 %d%%，藝人 %d%%" % [share, 100 - share]), "確認視窗")
			check(not _text(shell, "NoticeBody").contains("付不出"), "新合約沒有租金警告")
			_press(shell, "NoticeConfirmButton")
			var contract: Contract = StateAccess.artist(shell.context.service.session.state).contract
			check_eq([contract.company_share, contract.artist_share()], [share, 100 - share], "寫入的合約")


## 長度必須是準確的比例，兩個數字都看得到，而且都在比例圖的範圍內、不互相重疊。
func _check_bar(shell: AppShell, share: int) -> void:
	var bar: ShareBar = shell.screen.get_node("%ShareBar")
	var company: Label = bar.get_child(0)
	var artist: Label = bar.get_child(1)
	check(company.text.ends_with("%d%%" % share) and artist.text.ends_with("%d%%" % (100 - share)), "比例圖的文字：%s｜%s" % [company.text, artist.text])
	check(absf(bar.split() / bar.size.x - share / 100.0) < 0.001, "比例圖的長度：%d%% 畫成 %.3f" % [share, bar.split() / bar.size.x])
	check(company.position.x >= -1.0 and artist.position.x + artist.size.x <= bar.size.x + 1.0, "%d%% 時沒有超出比例圖" % share)
	check(company.position.x + company.size.x <= artist.position.x + 1.0, "%d%% 時兩個數字沒有重疊" % share)


## 每一種寬度都畫出準確的比例，調整時文字的位置不在兩種版面之間跳動。
func test_the_bar_is_exact_at_any_width() -> void:
	for width: float in [230.0, 245.0, 417.0, 520.0, 700.0]:
		var bar: ShareBar = ShareBar.new()
		tree.root.add_child(bar)
		bar.size = Vector2(width, 76)
		var styles: Dictionary[int, bool] = {}
		for share: int in range(25, 90, 5):
			bar.setup(share, "江沐禾")
			styles[(bar.get_child(0) as Label).horizontal_alignment] = true
			check_eq(bar.split(), width * share / 100.0, "寬 %d，公司 %d%%" % [width, share])
			var company: Label = bar.get_child(0)
			var artist: Label = bar.get_child(1)
			check(company.position.x + company.size.x <= artist.position.x + 1.0 and artist.position.x + artist.size.x <= width + 1.0, "寬 %d、%d%%：數字沒有重疊或超出" % [width, share])
			check(company.text.contains(str(share)) and artist.text.contains(str(100 - share)), "兩個數字都看得到")
		check_eq(styles.size(), 1, "寬 %d 時版面固定" % width)
		bar.queue_free()


## 對方提問時按返回鍵離開，要先回答才能接受或再提案，不會接到別的提案上，也不能藉此跳過。
func test_a_question_must_be_answered_first() -> void:
	for id: String in PLACES:
		for button: String in ["AcceptButton", "CounterButton", "EndButton"]:
			var shell: AppShell = await _open("10o-top-mu" if id == "mu" else "10p-top-yuan")
			var story: Story = shell.context.content.story
			var session: GameSession = shell.context.service.session
			var moves: int = _talks(shell, id).moves.size()
			await _back(shell)
			check_eq([shell.current_route(), story.is_waiting_for_answer(session, id)], [Routes.TALKS, true], "%s 還在等回答" % id)
			check(_text(shell, "StanceLabel").contains("還在等你回答"), "談判桌說明原因")
			_press(shell, "LessButton")
			_press(shell, button)
			check_eq([shell.current_route(), (shell.screen as DialogueScreen)._player.scene.id], [Routes.DIALOGUE, "%s_yes_top" % id], "%s 先回到問題" % button)
			check_eq([_talks(shell, id).moves.size(), StateAccess.artist(session.state)], [moves, null], "沒有提案或簽約")
			_read(shell)
			check_eq([shell.current_route(), story.is_waiting_for_answer(session, id)], [Routes.TALKS, false], "回答之後回到談判桌")
			_press(shell, "AcceptButton")
			check_eq(shell.current_route(), Routes.CONTRACT, "可以看正式合約")
			tear_down()
			await tree.process_frame


## 提問途中強制關閉再讀回，仍要先回答。
func test_reloading_does_not_skip_the_question() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open("10d-talks-mu" if id == "mu" else "10g-talks-yuan")
		var service: GameService = shell.context.service
		for move: ContractTalks.Move in _talks(shell, id).moves:
			move.offer = 80
		service.session.propose(id, 85, _talks(shell, id).moves.size())
		check_eq(service.load_game(SaveStore.Slot.EXPLORE).status, LoadResult.Status.LOADED, "讀回自動存檔")
		check_eq([_talks(shell, id).offer(), shell.context.content.story.is_waiting_for_answer(service.session, id)], [85, true], "%s 還在等回答" % id)
		shell.open(Routes.TALKS, {"artist": id}, true)
		_press(shell, "AcceptButton")
		check_eq(shell.current_route(), Routes.DIALOGUE, "先回到問題")
		tear_down()
		await tree.process_frame


## 沒回答完就改變了條件時，之後的回應依新的提案，不會接續舊的問題。
func test_an_old_question_never_answers_a_new_proposal() -> void:
	var shell: AppShell = await _open("10o-top-mu")
	var session: GameSession = shell.context.service.session
	await _back(shell)
	session.propose("mu", 60, _talks(shell, "mu").moves.size())
	check_eq(shell.context.content.story.scene_for(session, "mu", Story.REPLY).id, "mu_less", "回應讓利")
	check(not shell.context.content.story.is_waiting_for_answer(session, "mu"), "舊的問題不再等待")


## 舊存檔裡還在談的條件，仍以原本的範圍調整，25% 也仍會提醒付不出租金。
func test_old_talks_keep_their_range_and_warning() -> void:
	var shell: AppShell = await _open("10r-talks-old")
	check_eq(_text(shell, "AcceptButton"), "接受 25%", "目前的條件")
	check(_text(shell, "WarningLabel").contains("打工排滿只收 7,500 元") and shell.screen.get_node("%WarningLabel").modulate.a == 1.0, "25% 提醒付不出租金")
	_press(shell, "LessButton")
	check_eq((shell.screen as TalksScreen).draft, 25, "最低 25%")
	for step: int in 12:
		_press(shell, "MoreButton")
	check_eq([(shell.screen as TalksScreen).draft, _text(shell, "WarningLabel")], [60, ""], "最高 60%")


## 提出之前先確認。連點只提出一次，對方回應後回到談判桌。
func test_a_counter_offer_is_confirmed_and_sent_once() -> void:
	for soft: bool in [true, false]:
		var shell: AppShell = await _open("10d-talks-mu")
		shell.context.settings.soft_transitions = soft
		shell.context.motion.instant = false
		_press(shell, "MoreButton")
		_press(shell, "CounterButton")
		check(shell.screen.modal.is_open() and _text(shell, "NoticeBody").contains("之後剩 2 次"), "先確認")
		(shell.screen as TalksScreen).modal._settle_until = 0
		var screen: TalksScreen = shell.screen
		var turn: int = _talks(shell, "mu").moves.size()
		var confirm: Button = _button(shell, "NoticeConfirmButton")
		for tap: int in 4:
			if is_instance_valid(screen):
				confirm.pressed.emit()
				screen._propose(turn)
			await _back(shell)
		await ScreenGallery.settled(shell)
		check_eq(_talks(shell, "mu").moves.size(), turn + 1, "柔和 %s：只提出一次" % soft)
		check_eq(shell.current_route(), Routes.DIALOGUE, "由對方回應")
		shell.context.motion.instant = true
		_read(shell)
		check_eq([shell.current_route(), _text(shell, "AcceptButton"), _text(shell, "CountersLabel")], [Routes.TALKS, "接受 75%", "反提案剩 2 次"], "回到談判桌")
		tear_down()
		await tree.process_frame


## 詢問顧慮與說明方向都會回到談判桌。途中按返回鍵也一樣，之後接著聽完。
func test_topics_return_to_the_table() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open("10d-talks-mu" if id == "mu" else "10g-talks-yuan")
		for topic: String in ["ConcernButton", "DirectionButton"]:
			_press(shell, topic)
			check_eq(shell.current_route(), Routes.DIALOGUE, "播放對話")
			_press(shell, "AdvanceButton")
			var halfway: String = (shell.screen as DialogueScreen)._player.scene.id
			await _back(shell)
			check_eq(shell.current_route(), Routes.TALKS, "返回鍵回到談判桌")
			_press(shell, topic)
			check_eq((shell.screen as DialogueScreen)._player.scene.id, halfway, "接著沒聽完的那一段")
			_read(shell)
			check_eq(shell.current_route(), Routes.TALKS, "聽完回到談判桌")
		tear_down()
		await tree.process_frame


func test_accepting_shows_the_contract_and_can_be_cancelled() -> void:
	var shell: AppShell = await _open("10g-talks-yuan")
	_press(shell, "AcceptButton")
	check_eq(shell.current_route(), Routes.CONTRACT, "正式合約")
	await _back(shell)
	check_eq(shell.current_route(), Routes.TALKS, "返回鍵回到談判桌")
	_press(shell, "AcceptButton")
	_press(shell, "ThinkButton")
	check_eq([shell.current_route(), StateAccess.artist(shell.context.service.session.state)], [Routes.TALKS, null], "再想一下，沒有簽約")
	_press(shell, "AcceptButton")
	_press(shell, "SignButton")
	_press(shell, "NoticeCloseButton")
	check(StateAccess.artist(shell.context.service.session.state) == null, "取消確認，沒有簽約")
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	check_eq(StateAccess.artist(shell.context.service.session.state).contract.company_share, 65, "以談妥的條件簽約")


## 暫緩與結束都回到原處。結束後當天只會婉拒，隔天可以重新提起。
func test_pausing_and_ending() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open("10d-talks-mu" if id == "mu" else "10g-talks-yuan")
		var session: GameSession = shell.context.service.session
		shell.open(Routes.LOCATION, {"location": PLACES[id]}, true)
		shell.open(Routes.TALKS, {"artist": id})
		var offer: int = _talks(shell, id).offer()
		_press(shell, "PauseButton")
		_read(shell)
		check_eq([shell.current_route(), _text(shell, "NextButton")], [Routes.LOCATION, "接著談合約"], "回到原處，可以接著談")
		_press(shell, "NextButton")
		_read(shell)
		check_eq([shell.current_route(), _talks(shell, id).offer()], [Routes.TALKS, offer], "條件不變")
		_press(shell, "EndButton")
		check(_text(shell, "NoticeBody").contains("不變"), "先說明後果")
		_press(shell, "NoticeConfirmButton")
		_read(shell)
		check(not _talks(shell, id).is_open(), "結束談判")
		check_eq(shell.current_route(), Routes.LOCATION, "回到原處")
		_press(shell, "NextButton")
		_read(shell)
		check_eq(shell.current_route(), Routes.LOCATION, "當天不再談")
		session.end_day()
		_press(shell, "NextButton")
		_read(shell)
		check_eq([shell.current_route(), _talks(shell, id).offer()], [Routes.TALKS, offer], "隔天重新提起")
		tear_down()
		await tree.process_frame


## 破裂後離開談判桌，隔天重新接觸多一次機會。
func test_breaking_talks_and_coming_back() -> void:
	for id: String in PLACES:
		var shell: AppShell = await _open("10d-talks-mu" if id == "mu" else "10g-talks-yuan")
		var talks: ContractTalks = _talks(shell, id)
		talks.moves.append(ContractTalks.Move.new(talks.moves[-1].day, ContractTalks.Kind.STRAINED, talks.offer(), 85))
		# 上限定在目前的條件，再要求 85% 就會破裂。
		for axis: String in People.AXES:
			StateAccess.relationship(shell.context.service.session.state, id).start[axis] -= -30 if axis == People.WARINESS else 30
		shell.open(Routes.LOCATION, {"location": PLACES[id]}, true)
		shell.open(Routes.TALKS, {"artist": id})
		for step: int in 12:
			_press(shell, "MoreButton")
		_press(shell, "CounterButton")
		_press(shell, "NoticeConfirmButton")
		check_eq(_talks(shell, id).moves[-1].kind, ContractTalks.Kind.BROKE, "談判破裂")
		_read(shell)
		check_eq(shell.current_route(), Routes.LOCATION, "離開談判桌")
		check(_text(shell, "NarrationLabel").contains("明天可以重新談"), "說明什麼時候可以再談")
		shell.context.service.session.end_day()
		shell.context.service.session.visit(id)
		shell.open(Routes.LOCATION, {"location": PLACES[id]}, true)
		check_eq(_text(shell, "NextButton"), "重新談合約", "隔天的按鈕")
		check(not _text(shell, "NarrationLabel").contains("明天可以重新談"), "隔天不再顯示")
		_press(shell, "NextButton")
		_read(shell)
		check_eq([shell.current_route(), _text(shell, "CountersLabel")], [Routes.TALKS, "反提案剩 1 次"], "隔天多一次機會")
		tear_down()
		await tree.process_frame


## 破裂後對方連合約都不願意談時，不可承諾明天能重談。
func test_a_refusal_after_breaking_talks_promises_nothing() -> void:
	var shell: AppShell = await _open("10d-talks-mu")
	var session: GameSession = shell.context.service.session
	session.end_talks("mu")
	for axis: String in People.AXES:
		StateAccess.relationship(session.state, "mu").start[axis] = -100 if axis != People.WARINESS else 300
	check(session.is_refused("mu"), "暫時不願意簽約")
	shell.open(Routes.LOCATION, {"location": PLACES["mu"]}, true)
	check(_text(shell, "NarrationLabel").contains("改天再來"), "說明今天談不下去")
	check(not _text(shell, "NarrationLabel").contains("明天可以重新談"), "不承諾明天")


## 正式合約開著時對方改變心意，按下簽約會聽到拒絕的理由，不會簽成，也不會沒有反應。
func test_signing_after_a_change_of_heart_explains_the_refusal() -> void:
	var shell: AppShell = await _open("11-contract-mu")
	var session: GameSession = shell.context.service.session
	for axis: String in People.AXES:
		StateAccess.relationship(session.state, "mu").start[axis] = -100 if axis != People.WARINESS else 300
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	check_eq([shell.current_route(), session.is_signed("mu")], [Routes.DIALOGUE, false], "播放拒絕的劇情")
	check(session.is_refused("mu"), "暫時不願意簽約")


## 任何時候強制關閉，重新讀取後都接著同一個進度。
func test_closing_the_app_midway_keeps_the_progress() -> void:
	for stage: String in ["條件聽到一半", "條件最後一句", "談判桌", "回應聽到一半", "正式合約"]:
		var shell: AppShell = await _open("05c-riverside-ready")
		_press(shell, "NextButton")
		for guard: int in 60:
			if shell.current_route() == Routes.TALKS or (stage == "條件聽到一半" and _talks(shell, "mu").is_started()) \
					or (stage == "條件最後一句" and "mu_terms_end" in shell.context.service.session.state.story.read):
				break
			if shell.screen.get_node("%Choices").visible:
				(shell.screen as DialogueScreen)._settle_until = 0
				(shell.screen.get_node("%Choices").get_child(0) as Button).pressed.emit()
			else:
				_press(shell, "AdvanceButton")
		if stage == "回應聽到一半":
			_press(shell, "MoreButton")
			_press(shell, "CounterButton")
			_press(shell, "NoticeConfirmButton")
			_press(shell, "AdvanceButton")
		elif stage == "正式合約":
			_press(shell, "AcceptButton")
		var expected: ContractTalks = _talks(shell, "mu").copy()
		var left: int = shell.context.service.session.counters_left("mu")
		check_eq(shell.context.service.load_game(SaveStore.Slot.EXPLORE).status, LoadResult.Status.LOADED, "%s：讀取自動存檔" % stage)
		check(_talks(shell, "mu").continues(expected) and expected.continues(_talks(shell, "mu")), "%s：每一步都還在" % stage)
		check_eq(shell.context.service.session.counters_left("mu"), left, "%s：次數不變" % stage)
		shell.open(Routes.LOCATION, {"location": "riverside"}, true)
		check_eq(_text(shell, "NextButton"), "談談簽約" if stage.begins_with("條件") else "接著談合約", "%s：按鈕" % stage)
		_press(shell, "NextButton")
		_read(shell)
		check(not "mu_terms_again_open2" in shell.context.service.session.state.story.read, "%s：不會說成重新開價" % stage)
		check_eq(shell.current_route(), Routes.TALKS, "%s：回到談判桌" % stage)
		_press(shell, "AcceptButton")
		_press(shell, "SignButton")
		_press(shell, "NoticeConfirmButton")
		check(shell.context.service.session.is_signed("mu"), "%s：可以簽約" % stage)
		tear_down()
		await tree.process_frame


## 存檔失敗不影響談判，也不會重複簽約。之後可以重試。
func test_a_failed_save_never_signs_twice() -> void:
	var files: UnwritableFiles = UnwritableFiles.new()
	var shell: AppShell = await _open("10g-talks-yuan", files)
	files.broken = true
	_press(shell, "AcceptButton")
	_press(shell, "SignButton")
	_press(shell, "NoticeConfirmButton")
	var session: GameSession = shell.context.service.session
	check(session.is_signed("yuan"), "已簽約")
	await tree.process_frame
	check(shell.screen.modal.is_open(), "提醒沒有存好")
	files.broken = false
	_press(shell, "NoticeConfirmButton")
	var stored: GameSession = _gallery.store.load_slot(SaveStore.Slot.AUTO, shell.context.content.catalog).session
	check(stored != null and stored.is_signed("yuan") and StateAccess.artist(stored.state).contract.company_share == 65, "重試後存好同一份合約")
	check_eq(StateAccess.cash(session.state), 60000, "沒有扣款")


## 畫面不提示上限、評價，也不說明對方還能讓多少。上限不同而其他相同時，畫面完全一樣。
func test_the_ceiling_never_reaches_the_screen() -> void:
	var seen: Dictionary[int, String] = {}
	for score: int in [70, 80, 90]:
		var shell: AppShell = await _open("10d-talks-mu")
		var state: RelationshipState = StateAccess.relationship(shell.context.service.session.state, "mu")
		state.events.clear()
		for axis: String in People.AXES:
			state.start[axis] = 100 - score if axis == People.WARINESS else score
		shell.open(Routes.TALKS, {"artist": "mu"}, true)
		await tree.process_frame
		var text: String = ""
		for node: Node in shell.screen.find_children("*", "", true, false):
			if (node is Label or node is Button) and (node as Control).is_visible_in_tree():
				text += node.text + "\n"
		seen[score] = text
		tear_down()
		await tree.process_frame
	check_eq(seen[70], seen[80], "上限 70% 與 75%")
	check_eq(seen[70], seen[90], "上限 70% 與 80%")
	for word: String in ["評價", "上限", "最高", "信任", "好感"]:
		check(not seen[70].contains(word), "不應出現「%s」" % word)


## 談判桌與對話之間，人物與背景都不動，只有文字與合約淡入淡出。
func test_the_person_stays_still_between_table_and_dialogue() -> void:
	var shell: AppShell = await _open("10d-talks-mu")
	shell.context.motion.instant = false
	_press(shell, "PauseButton")
	var host: Node = shell.get_node("%ScreenHost")
	var frames: int = 0
	var limit: int = Time.get_ticks_msec() + 5000
	while shell.transition.is_blocking() and host.get_child_count() == 2 and Time.get_ticks_msec() < limit:
		await tree.process_frame
		if host.get_child_count() == 2:
			frames += 1
			check_eq((host.get_child(0).get_node("Character") as CanvasItem).modulate.a, 1.0, "原本的人物一直都在")
	check(frames > 2, "有 %d 格動畫" % frames)
	await ScreenGallery.settled(shell)
	check_eq((shell.screen.get_node("Character") as CanvasItem).modulate.a, 1.0, "結束後由新畫面接手")


## 方向鍵沿著畫面上的同一排移動。連按到最高或最低時，不會變成接受對方的條件。
func test_keyboard_moves_along_each_row_and_stops_at_the_limits() -> void:
	var shell: AppShell = await _open("10e-talks-raise")
	for row: Array in [["LessButton", "MoreButton"], ["ConcernButton", "DirectionButton", "EndButton"], ["PauseButton", "CounterButton", "AcceptButton"]]:
		_button(shell, row[0]).grab_focus()
		for index: int in range(1, row.size()):
			_type(KEY_RIGHT)
			check(_button(shell, row[index]).has_focus(), "往右到 %s" % row[index])
		for index: int in range(row.size() - 2, -1, -1):
			_type(KEY_LEFT)
			check(_button(shell, row[index]).has_focus(), "往左到 %s" % row[index])
	for sample: Array in [["MoreButton", 85], ["LessButton", 50]]:
		_button(shell, sample[0]).grab_focus()
		for press: int in 10:
			_type(KEY_ENTER)
		check_eq([shell.current_route(), (shell.screen as TalksScreen).draft, _button(shell, sample[0]).has_focus()], [Routes.TALKS, sample[1], true], "%s 多按幾下也停在最後" % sample[0])
		check_eq([_button(shell, sample[0]).modulate.a, _button(shell, sample[0]).get_theme_stylebox("normal") == _button(shell, sample[0]).get_theme_stylebox("disabled")], [1.0, true], "%s 到底時變淡，但焦點框不變" % sample[0])
	_press(shell, "MoreButton")
	check(_button(shell, "LessButton").get_theme_stylebox("normal") != _button(shell, "LessButton").get_theme_stylebox("disabled"), "離開最低後恢復")


func _type(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


## 調整比例時，按鈕不會在手指下移動。
func test_buttons_stay_in_place_while_adjusting() -> void:
	var shell: AppShell = await _open("10d-talks-mu")
	var places: Dictionary = {}
	for step: int in 12:
		_press(shell, "MoreButton")
	for step: int in 8:
		await tree.process_frame
		places[["LessButton", "MoreButton", "CounterButton", "AcceptButton"].map(func(button: String) -> Rect2: return _button(shell, button).get_global_rect())] = true
		_press(shell, "LessButton")
	await tree.process_frame
	places[["LessButton", "MoreButton", "CounterButton", "AcceptButton"].map(func(button: String) -> Rect2: return _button(shell, button).get_global_rect())] = true
	check_eq(places.size(), 1, "50% 到 85% 的位置都相同")


func test_status_texts_follow_the_talks() -> void:
	var shell: AppShell = await _open("10d-talks-mu")
	var session: GameSession = shell.context.service.session
	check_eq(CandidatesScreen.stage_text(session, "mu"), "合約談到公司 70%", "談判中")
	session.end_talks("mu")
	check_eq(CandidatesScreen.stage_text(session, "mu"), "合約沒有談成，隔天可以重談", "結束後")
	session.end_day()
	check_eq(CandidatesScreen.stage_text(session, "mu"), "合約沒有談成，可以重新談", "隔天")
	session.open_talks("mu")
	for axis: String in People.AXES:
		StateAccess.relationship(session.state, "mu").start[axis] = -100 if axis != People.WARINESS else 300
	check(session.is_refused("mu"), "暫時不願意簽約")
	check_eq(CandidatesScreen.stage_text(session, "mu"), "試演完成，可以談簽約", "不顯示已經不算數的分成")
	_gallery.show("13c-profile-signed")
	check(_text(shell, "FactsLabel").contains("合約　公司 70%，藝人 30%"), "人物資料看得到合約")
