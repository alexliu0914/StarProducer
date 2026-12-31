extends TestCase
## 轉場：時間、淡化順序、關閉動畫、連點與返回鍵、釋放資源，以及設定的保存。

const SETTINGS: String = "user://test_transitions.json"

var _gallery: ScreenGallery
var _viewport: SubViewport
var _deadline: int


func _open(screen_name: String) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	_gallery.show(screen_name)
	_gallery.shell.context.motion.instant = false
	await tree.process_frame
	_deadline = Time.get_ticks_msec() + 20000
	return _gallery.shell


func tear_down() -> void:
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_viewport.push_input(event)


func _type(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


func _center(shell: AppShell, button: String) -> Vector2:
	return (shell.screen.get_node("%" + button) as Control).get_global_rect().get_center()


func _host(shell: AppShell) -> Node:
	return shell.get_node("%ScreenHost")


## 畫面上看得到的文字與按鈕中，最不透明的一層。
func _strongest(screen: Node) -> float:
	var result: float = 0.0
	for child: Node in screen.get_children():
		if child is CanvasItem and child.name != "Background" and not child is Scrim and not child is CharacterView and (child as CanvasItem).visible:
			result = maxf(result, (child as CanvasItem).modulate.a)
	return result


func test_every_switch_uses_the_agreed_time() -> void:
	for sample: Array in [
		[Routes.TITLE, Routes.PROLOGUE, 350], [Routes.PROLOGUE, Routes.OFFICE, 350], [Routes.OFFICE, Routes.CITY_MAP, 220],
		[Routes.CITY_MAP, Routes.LOCATION, 250], [Routes.CITY_MAP, Routes.DIALOGUE, 250], [Routes.LOCATION, Routes.DIALOGUE, 150],
		[Routes.LOCATION, Routes.PROFILE, 150], [Routes.OFFICE, Routes.CANDIDATES, 150], [Routes.DIALOGUE, Routes.LOCATION, 150],
		[Routes.OFFICE, Routes.SCHEDULE, 150], [Routes.SCHEDULE, Routes.OFFICE, 150],
		[Routes.SAVES, Routes.REPORT, 150], [Routes.REPORT, Routes.ENDING, 150], [Routes.REPORT, Routes.OFFICE, 220], [Routes.SAVES, Routes.ENDING, 150],
	]:
		check_eq(Motion.MSEC[Motion.between(sample[0], sample[1])], sample[2], "%s 到 %s" % [sample[0], sample[1]])
	check_eq([Motion.MSEC[Motion.Kind.BACK], Motion.MSEC[Motion.Kind.WINDOW], Motion.MSEC[Motion.Kind.END_DAY]], [150, 120, 450], "返回、彈窗與結束今天")
	for kind: Motion.Kind in Motion.Kind.values():
		check(Motion.MSEC.has(kind) and Motion.MSEC[kind] <= 450, "每一種都有設定")
	var settings: SettingsStore = SettingsStore.new(SETTINGS)
	var motion: Motion = Motion.new(settings)
	check_eq(motion.seconds(Motion.Kind.EXPLORE), 0.22, "柔和")
	settings.soft_transitions = false
	check_eq([motion.seconds(Motion.Kind.EXPLORE), motion.guard_msec()], [0.0, Motion.GUARD_MSEC], "關閉時沒有動畫，仍有保護時間")


## 逐格檢查：背景永遠完整、兩個畫面的文字不同時出現、沒有移動旋轉或縮放，結束後只剩一個畫面。
func test_crossfade_keeps_the_background_and_never_mixes_text() -> void:
	# 第三項代表背景是否相同。
	for sample: Array in [["03-office", Routes.CITY_MAP, false], ["05-riverside", Routes.DIALOGUE, false], ["03-office", Routes.CANDIDATES, false], ["07d-meet-mu", Routes.DIALOGUE, true]]:
		var shell: AppShell = await _open(sample[0])
		var params: Dictionary = {"artist": "mu", "action": Story.OBSERVE} if sample[1] == Routes.DIALOGUE else {}
		var frames: int = 0
		var blended: bool = false
		shell.open(sample[1], params)
		var host: Node = _host(shell)
		check_eq(host.get_child_count(), 2, "%s：動畫期間新舊各一個" % sample[0])
		while _in_time(shell.transition.is_blocking()):
			frames += 1
			var solid: bool = false
			var text: Array[float] = []
			for screen: Control in host.get_children():
				solid = solid or (screen.get_node("Background") as CanvasItem).modulate.a >= 1.0
				text.append(_strongest(screen))
				check(screen.position == Vector2.ZERO and screen.scale == Vector2.ONE and screen.rotation == 0.0, "沒有移動、縮放或旋轉")
			check(solid, "%s：背景沒有變暗或露出底色" % sample[0])
			var fresh: float = (shell.screen.get_node("Background") as CanvasItem).modulate.a
			blended = blended or (host.get_child_count() == 2 and fresh > 0.0 and fresh < 1.0)
			check(text.size() < 2 or minf(text[0], text[1]) <= 0.001, "%s：新舊文字不交疊 %s" % [sample[0], text])
			check_eq(shell.transition._dark, 0.0, "沒有黑屏")
			await tree.process_frame
		check(frames > 3, "%s：有 %d 格動畫" % [sample[0], frames])
		check_eq(blended, not sample[2], "%s：背景不同才淡化" % sample[0])
		check_eq(host.get_child_count(), 1, "舊畫面已釋放")
		check_eq(_strongest(shell.screen), 1.0, "新畫面完全顯示")
		check_eq((shell.screen.get_node("Background") as CanvasItem).modulate.a, 1.0, "新背景完全顯示")
		tear_down()
		await tree.process_frame


## 人物在途中互補。下緣暗角合成後的深度不低於兩端較淺的一邊，因此不會忽然變亮。
func test_people_and_shade_never_blink() -> void:
	for sample: Array in [["05-riverside", {"artist": "mu", "action": Story.OBSERVE}, Routes.DIALOGUE], ["07-dialogue-mu", {"location": "riverside"}, Routes.LOCATION], ["13c-profile-signed", {"artist": "mu", "action": Story.TALK}, Routes.DIALOGUE]]:
		var shell: AppShell = await _open(sample[0])
		shell.open(sample[2], sample[1])
		var host: Node = _host(shell)
		var ends: float = 1.0
		for screen: Node in host.get_children():
			ends = minf(ends, (screen.get_node("BottomScrim") as Scrim).strength)
		while _in_time(shell.transition.is_blocking() and host.get_child_count() == 2):
			await tree.process_frame
			var people: float = 0.0
			var bright: float = 1.0
			for screen: Node in host.get_children():
				people += (screen.get_node("Character") as CanvasItem).modulate.a
				var shade: Scrim = screen.get_node("BottomScrim")
				bright *= 1.0 - shade.strength * shade.modulate.a
			check(people > 0.95 and people < 1.05, "%s：人物合計 %.2f" % [sample[0], people])
			check(1.0 - bright >= ends - 0.02, "%s：下緣遮蔽 %.2f，兩端至少 %.2f" % [sample[0], 1.0 - bright, ends])
		check_eq((shell.screen.get_node("Background") as CanvasItem).z_index, 0, "背景恢復原本的層次")
		tear_down()
		await tree.process_frame


## 談判桌與正式合約有同一張紙，換場途中紙張中央一直是紙，不會閃一下。
func test_the_contract_paper_never_blinks() -> void:
	for sample: Array in [["10d-talks-mu", Routes.CONTRACT, {"artist": "mu", "share": 45}], ["11b-contract-yuan", Routes.TALKS, {"artist": "yuan"}]]:
		var shell: AppShell = await _open(sample[0])
		var center: Vector2 = (shell.screen.get_node("%Paper") as Control).get_global_rect().get_center()
		shell.open(sample[1], sample[2])
		check_eq(shell.current_route(), sample[1], "%s 換到新畫面" % sample[0])
		var host: Node = _host(shell)
		var frames: int = 0
		while _in_time(shell.transition.is_blocking() and host.get_child_count() == 2):
			await tree.process_frame
			if host.get_child_count() < 2:
				break
			frames += 1
			var through: float = 1.0
			for screen: Node in host.get_children():
				for paper: Node in screen.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is ContractPaper):
					if (paper as Control).get_global_rect().has_point(center):
						through *= 1.0 - _opacity(paper, screen)
			check(through < 0.05, "%s：紙張只剩 %.2f" % [sample[0], 1.0 - through])
		check(frames > 2, "%s：檢查過換場途中" % sample[0])
		tear_down()
		await tree.process_frame


## 節點到畫面之間各層透明度的乘積。
func _opacity(node: Node, screen: Node) -> float:
	var result: float = 1.0
	while node != screen:
		result *= (node as CanvasItem).modulate.a if node is CanvasItem else 1.0
		node = node.get_parent()
	return result


## 手機載入較慢時，停頓不可吃掉動畫，也不可讓保護時間提早結束。
func test_slow_loading_neither_skips_the_animation_nor_the_guard() -> void:
	for sample: Array in [["人物資料", true], ["結束今天", true], ["關閉動畫", false]]:
		var shell: AppShell = await _open("05-riverside")
		shell.context.settings.soft_transitions = sample[1]
		_host(shell).child_entered_tree.connect(func(_screen: Node) -> void: OS.delay_msec(260))
		if sample[0] == "結束今天":
			shell.screen.is_ending_day = true
			shell.open(Routes.OFFICE, {}, true)
		else:
			shell.open(Routes.PROFILE, {"artist": "mu"})
		if not sample[1]:
			await tree.process_frame
			check(shell.transition.is_blocking(), "載入完成後仍有保護時間")
			shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await tree.process_frame
			check_eq(shell.current_route(), Routes.PROFILE, "載入期間的返回鍵沒有落在新畫面")
		var first: float = 0.0
		while _in_time(sample[1] and shell.transition.is_blocking() and first == 0.0):
			await tree.process_frame
			if sample[0] == "人物資料":
				first = (shell.screen.get_node("Character") as CanvasItem).modulate.a
			elif shell.current_route() == Routes.OFFICE and _host(shell).get_child_count() == 1 and shell.screen is OfficeScreen:
				first = 1.0 - shell.transition._dark
		check(first < 0.5, "%s：動畫的第一格是 %.2f" % [sample[0], first])
		await ScreenGallery.settled(shell)
		if sample[1]:
			var guarded: int = Time.get_ticks_msec() - shell.transition._loaded_at
			check(guarded >= Motion.GUARD_MSEC, "%s：載入完成後保護了 %d 毫秒" % [sample[0], guarded])
		tear_down()
		await tree.process_frame


## 關閉視窗後的連點、確認鍵與返回鍵，都不會落在後面的畫面。
func test_closing_a_window_is_guarded_too() -> void:
	for soft: bool in [true, false]:
		var shell: AppShell = await _open("07d-meet-mu")
		shell.context.settings.soft_transitions = soft
		var screen: DialogueScreen = shell.screen
		screen._settle_until = 0
		screen.modal.show_history(shell.context.history)
		await _wait_msec(300)
		var at: Vector2 = _center(shell, "HistoryCloseButton")
		_click(at)
		check(not screen.modal.is_open(), "關閉")
		while _in_time(screen.modal.is_settling()):
			_click(at)
			_type(KEY_ENTER)
			shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await tree.process_frame
		check_eq([shell.current_route(), screen._player.step.id], [Routes.DIALOGUE, "mu_first_ask"], "柔和 %s：沒有替玩家選擇、前進或離開" % soft)
		_type(KEY_ENTER)
		check(screen._player.step.id != "mu_first_ask", "柔和 %s：之後恢復操作" % soft)
		tear_down()
		await tree.process_frame


func test_the_next_line_has_no_transition() -> void:
	var shell: AppShell = await _open("07d-meet-mu")
	var screen: DialogueScreen = shell.screen
	(screen.get_node("%Choices").get_child(0) as Button).pressed.emit()
	screen._settle_until = 0
	screen._pick("song")
	for line: int in 3:
		var before: String = screen.get_node("%LineLabel").text
		screen._finish_typing()
		screen._settle_until = 0
		screen.advance()
		check(screen.get_node("%LineLabel").text != before, "立即換到下一句")
		check(not shell.transition.is_blocking() and shell.screen == screen, "沒有換場")
		check((screen.get_node("%Background") as ArtView)._previous == null and _strongest(screen) == 1.0, "沒有淡化")


## 對話途中換到工作室時，只有背景淡化，結束後不留下前一張圖。
func test_changing_place_inside_a_dialogue_blends_the_background() -> void:
	var shell: AppShell = await _open("05-riverside")
	var view: ArtView = shell.screen.get_node("%Background")
	view.crossfade_to("bg_office", 0.1)
	check(view._previous != null and view.asset_id == "bg_office", "開始淡化")
	view.crossfade_to("bg_theatre", 0.1)
	check_eq(view._previous_id, "bg_office", "連續更換時只保留最近一張")
	await _wait_msec(300)
	check(view._previous == null and view._blend and not view._blend.is_running(), "結束後釋放")
	view.crossfade_to("bg_office", 0.0)
	check(view._previous == null, "關閉動畫時直接更換")


## 關閉動畫時立即換好，但仍擋住連點、確認鍵與返回鍵。
func test_without_animation_input_is_still_guarded() -> void:
	var shell: AppShell = await _open("03-office")
	shell.context.settings.soft_transitions = false
	var at: Vector2 = _center(shell, "ExploreButton")
	_click(at)
	check_eq([shell.current_route(), _host(shell).get_child_count()], [Routes.CITY_MAP, 1], "按下就換好")
	check_eq(_strongest(shell.screen), 1.0, "直接完整顯示")
	check(shell.transition.is_blocking(), "短暫不接受操作")
	shell.screen.select(shell.context.world.locations["riverside"])
	_click(_center(shell, "TravelButton"))
	_click(_center(shell, "TravelButton"))
	_type(KEY_ENTER)
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame
	check_eq(shell.current_route(), Routes.CITY_MAP, "連點、確認鍵與返回鍵都沒有穿透")
	await ScreenGallery.settled(shell)
	check(shell.context.service.session.state.story.read.is_empty(), "沒有誤入對話")
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame
	check_eq(shell.current_route(), Routes.OFFICE, "保護時間結束後恢復")


func test_rapid_input_changes_the_screen_once() -> void:
	for soft: bool in [true, false]:
		var shell: AppShell = await _open("03-office")
		shell.context.settings.soft_transitions = soft
		var at: Vector2 = _center(shell, "ExploreButton")
		while true:
			_click(at)
			_type(KEY_ENTER)
			shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await tree.process_frame
			if not _in_time(shell.transition.is_blocking()):
				break
		check_eq(shell.current_route(), Routes.CITY_MAP, "柔和 %s：只換一次" % soft)
		check_eq(shell._history.size(), 2, "柔和 %s：返回紀錄沒有重複" % soft)
		tear_down()
		await tree.process_frame


## 換場途中按下的返回鍵，即使換場在同一格結束也不算數。
func test_back_pressed_during_a_change_never_counts_later() -> void:
	var shell: AppShell = await _open("03-office")
	shell.context.motion.instant = true
	shell.open(Routes.CITY_MAP)
	shell.screen.accepts_back = false
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	shell.screen.accepts_back = true
	await tree.process_frame
	await tree.process_frame
	check_eq(shell.current_route(), Routes.CITY_MAP, "途中按的返回鍵沒有效果")
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame
	await tree.process_frame
	check_eq(shell.current_route(), Routes.OFFICE, "之後再按就會返回")


## 結束今天會淡暗再亮起。期間怎麼按都只過一天。
func test_ending_the_day_dims_once_and_advances_once() -> void:
	for soft: bool in [true, false]:
		var shell: AppShell = await _open("03-office")
		shell.context.settings.soft_transitions = soft
		shell.screen.ask_to_end_day()
		await tree.process_frame
		var at: Vector2 = _center(shell, "NoticeConfirmButton")
		_click(at)
		_type(KEY_ENTER)
		check(shell.screen.modal.is_open(), "柔和 %s：剛開啟時的連點不算確認" % soft)
		while Time.get_ticks_msec() < shell.screen.modal._settle_until:
			await tree.process_frame
		_click(at)
		var darkest: float = 0.0
		while _in_time(shell.transition.is_blocking()):
			darkest = maxf(darkest, shell.transition._dark)
			check(_host(shell).get_child_count() <= 1, "不需要同時保留兩個畫面")
			_click(at)
			_type(KEY_ENTER)
			await tree.process_frame
		check_eq(shell.context.service.session.state.prep_day, 2, "柔和 %s：只過一天" % soft)
		check_eq(darkest > 0.9, soft, "柔和 %s：最暗 %.2f" % [soft, darkest])
		check_eq([shell.transition._dark, shell.current_route()], [0.0, Routes.OFFICE], "回到明亮的工作室")
		tear_down()
		await tree.process_frame


## 視窗淡出時按鈕已不能按，也不會點到後面的畫面。
func test_windows_fade_without_letting_clicks_through() -> void:
	var shell: AppShell = await _open("03-office")
	var modal: ModalHost = shell.screen.modal
	var accepted: Array[int] = [0]
	modal.confirm("標題", "內容", "確認", func() -> void: accepted[0] += 1)
	check(modal.visible and modal.modulate.a < 1.0, "淡入")
	while _in_time(Time.get_ticks_msec() < modal._settle_until or modal.modulate.a < 1.0):
		await tree.process_frame
	check_eq(modal.modulate.a, 1.0, "完全顯示")
	var at: Vector2 = _center(shell, "NoticeConfirmButton")
	for tap: int in 4:
		_click(at)
		_type(KEY_ENTER)
		_pad(JOY_BUTTON_A)
	check_eq(accepted[0], 1, "只執行一次")
	check(not modal.is_open() and modal.visible, "立即關閉，畫面上還在淡出")
	_click(_center(shell, "ExploreButton"))
	check_eq(shell.current_route(), Routes.OFFICE, "沒有點到後面的按鈕")
	await _wait_msec(300)
	check(not modal.visible, "淡出後隱藏")
	_click(_center(shell, "ExploreButton"))
	check_eq(shell.current_route(), Routes.CITY_MAP, "恢復操作")


## 確認之後接著出現的結果通知，不會被連點的第二下關掉。取消與返回鍵仍立即有效。
func test_a_result_notice_survives_a_double_tap() -> void:
	for soft: bool in [true, false]:
		var shell: AppShell = await _open("03-office")
		shell.context.settings.soft_transitions = soft
		var modal: ModalHost = shell.screen.modal
		modal.confirm("標題", "內容", "確認", func() -> void: modal.notice("沒有存檔", "原因"))
		await _wait_msec(300)
		var at: Vector2 = _center(shell, "NoticeConfirmButton")
		_click(at)
		await tree.process_frame
		await tree.process_frame
		_click(_center(shell, "NoticeCloseButton"))
		_type(KEY_ENTER)
		check(modal.is_open() and shell.screen.get_node("%NoticeTitle").text == "沒有存檔", "柔和 %s：通知還在" % soft)
		await _wait_msec(300)
		_click(_center(shell, "NoticeCloseButton"))
		check(not modal.is_open(), "柔和 %s：之後可以關閉" % soft)
		await _wait_msec(300)
		modal.confirm("標題", "內容", "確認", func() -> void: pass)
		shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		check(not modal.is_open(), "柔和 %s：返回鍵可以立即取消" % soft)
		tear_down()
		await tree.process_frame


## 手把的 A 為確認、B 為返回，換場途中同樣不接受。
func test_a_gamepad_can_confirm_and_go_back() -> void:
	var shell: AppShell = await _open("03-office")
	(shell.screen.get_node("%ExploreButton") as Button).grab_focus()
	for press: int in 3:
		_pad(JOY_BUTTON_A)
	check_eq(shell.current_route(), Routes.CITY_MAP, "A 進入地圖")
	_pad(JOY_BUTTON_B)
	await ScreenGallery.settled(shell)
	check_eq(shell.current_route(), Routes.CITY_MAP, "換場途中的 B 沒有作用")
	_pad(JOY_BUTTON_B)
	await ScreenGallery.settled(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "B 返回")


## 條件仍成立而且還沒逾時。畫面卡住時測試要失敗，不可無限等待。
func _in_time(waiting: bool) -> bool:
	if not waiting:
		return false
	check(Time.get_ticks_msec() < _deadline, "等待沒有逾時")
	return Time.get_ticks_msec() < _deadline


## 以實際時鐘等待。計時器會把載入造成的停頓算進去而提早結束。
func _wait_msec(msec: int) -> void:
	var until: int = Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < until:
		await tree.process_frame


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		_viewport.push_input(event)


## 反覆切換不會累積畫面、節點或動畫。
func test_repeated_switching_leaves_nothing_behind() -> void:
	var shell: AppShell = await _open("03-office")
	var counts: Array[Array] = []
	for round: int in 13:
		for step: int in 2:
			if step == 0:
				shell.open(Routes.CITY_MAP)
			else:
				shell.back()
			await ScreenGallery.settled(shell)
		await tree.process_frame
		if round in [2, 12]:
			counts.append([_host(shell).get_child_count(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), tree.get_processed_tweens().size()])
	check_eq(counts[0], counts[1], "第 3 輪與第 13 輪相同")
	check_eq(counts[1][0], 1, "只有一個畫面")


func test_the_choice_is_kept_after_restarting() -> void:
	var shell: AppShell = await _open("03b-settings")
	var button: Button = shell.screen.get_node("%TransitionsButton")
	check_eq(button.text, "轉場效果：柔和", "預設")
	button.pressed.emit()
	check_eq(button.text, "轉場效果：關閉", "切換")
	var reopened: SettingsStore = SettingsStore.new(ScreenGallery.SETTINGS_PATH)
	reopened.load_settings()
	check_eq(reopened.soft_transitions, false, "重新啟動後仍然有效")
	for text: String in ['{"large_text": true}', '{"soft_transitions": "no"}', "broken"]:
		var file: FileAccess = FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var store: SettingsStore = SettingsStore.new(SETTINGS)
		store.load_settings()
		check_eq(store.soft_transitions, true, "舊設定檔 %s 使用預設" % text)
