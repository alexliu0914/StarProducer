extends TestCase
## 以真實按鈕操作本週行程：21 格、選活動、連續填入、返回鍵、保存與中斷。

const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const ONE: SaveStore.Slot = SaveStore.Slot.MANUAL_1
## 示範的 13 格：6 格打工、3 堂歌藝、2 堂創作、2 堂魅力。與 P1.4A 估算點擊次數時相同的數量。
const EXAMPLE: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "vocal": [1, 7, 13], "idea_sparks": [4, 16], "posture": [10, 19]}

var _gallery: ScreenGallery
var _viewport: SubViewport
var _taps: int = 0


class SwitchableFiles extends SaveFiles:
	var is_broken: bool = false
	var writes: int = 0

	func write(path: String, bytes: PackedByteArray) -> Error:
		writes += 1
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


## 剛簽約，停在工作室，自動槽就是這一局。
func _signed(artist_id: String = "mu", files: SaveFiles = null) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new(), files)
	_gallery.show("13-office-mu" if artist_id == "mu" else "13b-office-yuan")
	_gallery.shell.context.service.autosave()
	await tree.process_frame
	return _gallery.shell


func _board(artist_id: String = "mu", files: SaveFiles = null) -> AppShell:
	var shell: AppShell = await _signed(artist_id, files)
	shell.open(Routes.SCHEDULE)
	await tree.process_frame
	return shell


func tear_down() -> void:
	SafeFrame.simulated_insets = Vector4.ZERO
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null


func _session(shell: AppShell) -> GameSession:
	return shell.context.service.session


func _plan(shell: AppShell) -> Dictionary:
	return _session(shell).current_plan().slots


func _node(shell: AppShell, path: String) -> Node:
	return shell.screen.get_node_or_null("%" + path)


## 玩家看得到而且能按的按鈕才按得下去。
func _tap(shell: AppShell, path: String) -> bool:
	var button: Button = _node(shell, path)
	var is_ready: bool = button != null and button.is_visible_in_tree() and not button.disabled
	check(is_ready, "%s 應可按" % path)
	if is_ready:
		_taps += 1
		button.pressed.emit()
	return is_ready


func _slot(slot: int) -> String:
	return "Board/Slot%d" % slot


func _card(id: String) -> String:
	return "Picker/Card_%s" % id


func _text(shell: AppShell, label: String) -> String:
	var node: Label = _node(shell, label)
	return node.text if node and node.is_visible_in_tree() else ""


## 畫面上看得到的全部文字。
func _texts(node: Node) -> String:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return ""
	var result: String = str(node.get("text")) + "\n" if node is Label or node is Button else ""
	for child: Node in node.get_children():
		result += _texts(child)
	return result


func _back(shell: AppShell) -> void:
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame


func _choose(shell: AppShell, slot: int, id: String) -> void:
	_tap(shell, _slot(slot))
	_tap(shell, _card(id))
	_tap(shell, "ConfirmButton")


func _fill_with(shell: AppShell, id: String) -> void:
	_tap(shell, "FillButton")
	_tap(shell, _card(id))
	_tap(shell, "ConfirmButton")


func _stored() -> GameSession:
	return _gallery.store.load_slot(AUTO, ContentLoader.load_catalog().catalog).session


# ---- 工作室

func test_the_studio_leads_to_this_week() -> void:
	for id: String in ["mu", "yuan"]:
		var shell: AppShell = await _signed(id)
		var session: GameSession = _session(shell)
		for slot: int in [0, 3]:
			session.set_slot(slot, "shift")
		session.set_slot(1, "drama")
		session.state.artist.fatigue = 37
		shell.open(Routes.OFFICE, {}, true)
		var shown: String = _texts(shell.screen)
		for expected: String in [session.catalog.artists[id].name, "第 1 週", "60,000 元", "疲勞 37", "課程 1・打工 2・休息 18"]:
			check(shown.contains(expected), "%s：工作室應顯示「%s」" % [id, expected])
		check(not shown.contains("未開放"), "不再標示未開放")
		_tap(shell, "ScheduleButton")
		check_eq(shell.current_route(), Routes.SCHEDULE, "進入本週行程")
		await _back(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "返回工作室")
		_tap(shell, "ExploreButton")
		check_eq(shell.current_route(), Routes.CITY_MAP, "簽約後仍可出門")
		tear_down()
		await tree.process_frame


## 簽約前沒有行程可排，原本的主要操作不變。
func test_the_studio_before_signing_is_unchanged() -> void:
	var shell: AppShell = await _signed()
	_gallery.show("03-office")
	check(not (_node(shell, "ScheduleButton") as Control).visible and (_node(shell, "EndDayButton") as Control).visible, "結束今天")
	check_eq((_node(shell, "ExploreButton") as Button).theme_type_variation, &"PrimaryButton", "出門探索是主要操作")


## 簽約當天的劇情沒看完時可以重看，看完就不再出現。
func test_an_unfinished_signing_story_is_offered_in_the_studio() -> void:
	var shell: AppShell = await _signed()
	if not _tap(shell, "ReplayButton"):
		return
	check_eq(shell.current_route(), Routes.DIALOGUE, "重看")
	for guard: int in 100:
		if shell.current_route() != Routes.DIALOGUE:
			break
		(shell.screen.get_node("%AdvanceButton") as Button).pressed.emit()
	check_eq(shell.current_route(), Routes.OFFICE, "看完回到工作室")
	check(not (_node(shell, "ReplayButton") as Control).visible, "看完之後不再提供")


# ---- 21 格

func test_all_slots_are_shown_and_rest_is_a_real_choice() -> void:
	var shell: AppShell = await _board()
	for slot: int in WeekPlan.SLOT_COUNT:
		var cell: Button = _node(shell, _slot(slot))
		check(cell != null and cell.is_visible_in_tree() and not cell.disabled, "第 %d 格可以點" % slot)
		if cell:
			check(_texts(cell).contains("休息"), "空格顯示休息")
	var shown: String = _texts(shell.screen)
	for expected: String in ["週一", "週日", "江沐禾", "休息 21", "第 1 週", "60,000 元", "空著的格子會休息"]:
		check(shown.contains(expected), "應顯示「%s」" % expected)
	check(not shown.contains("／21") and not shown.contains("/21"), "不暗示要排滿 21 格")


func test_a_cell_can_be_filled_changed_and_cleared() -> void:
	var shell: AppShell = await _board()
	_choose(shell, 4, "vocal")
	check_eq(_plan(shell), {4: "vocal"} as Dictionary[int, String], "排入")
	check(_text(shell, "Board/Slot4/Lines/Name").contains("基礎發聲"), "立即更新")
	check(_texts(shell.screen).contains("課程 1・休息 20"), "活動分布")
	_choose(shell, 4, "shift")
	check_eq(_plan(shell), {4: "shift"} as Dictionary[int, String], "更換")
	_choose(shell, 4, "rest")
	check(_plan(shell).is_empty(), "改回休息")
	check(_text(shell, "Board/Slot4/Lines/Name").contains("休息"), "顯示休息")


## 這一週的預估、收支、疲勞與堂數都等於正式查詢的結果。
func test_the_summary_matches_the_rules() -> void:
	for id: String in ["mu", "yuan"]:
		var shell: AppShell = await _board(id)
		_session(shell).state.artist.fatigue = 7
		for activity: String in EXAMPLE:
			for slot: int in EXAMPLE[activity]:
				_session(shell).set_slot(slot, activity)
		shell.open(Routes.SCHEDULE, {}, true)
		var session: GameSession = _session(shell)
		var report: WeekReport = session.preview(session.current_plan())
		check(_text(shell, "CashLabel").contains(UiTokens.money(report.cash_end)), "結算後資金：%s" % _text(shell, "CashLabel"))
		for number: int in [report.fatigue_start, report.fatigue_peak, report.fatigue_end]:
			check(_text(shell, "FatigueLabel").contains(str(number)), "疲勞 %d：%s" % [number, _text(shell, "FatigueLabel")])
		for ability: String in report.ability_gains:
			check(_text(shell, "GrowthLabel").contains("%s +%d" % [Abilities.NAMES[ability], report.ability_gains[ability]]), "成長：%s" % _text(shell, "GrowthLabel"))
		var lessons: Dictionary[String, Vector2i] = session.weekly_lessons(session.current_plan())
		for ability: String in Abilities.IDS:
			check(_text(shell, "Lessons/%s" % ability).contains("%d/%d" % [lessons[ability].x, session.catalog.courses.weekly_limit]), "%s 的堂數：%s" % [ability, _text(shell, "Lessons/%s" % ability)])
		check(_texts(shell.screen).contains("課程 7・打工 6・休息 8"), "活動分布")
		check_eq(_text(shell, "CashDetailLabel"), "收入 %s・課程 %s・租金 %s" % [UiTokens.money(report.income), UiTokens.money(report.action_cost), UiTokens.money(report.rent)], "收支")
		check_eq(_text(shell, "NowLabel"), "疲勞 %d" % session.active_fatigue(), "目前疲勞")
		var drawn: Array = (_node(shell, "FatigueChart") as FatigueLine)._entries.map(func(entry: LedgerEntry) -> int: return entry.fatigue_after)
		check_eq(drawn, report.entries.slice(0, 21).map(func(entry: LedgerEntry) -> int: return entry.fatigue_after), "走勢")
		tear_down()
		await tree.process_frame


## 改了前面，後面的課因此超額：標示並說明是哪一格，不刪除。騰出名額後自動恢復。
func test_a_fourth_lesson_is_marked_and_recovers() -> void:
	var shell: AppShell = await _board()
	for slot: int in [3, 6, 9]:
		_choose(shell, slot, "vocal")
	_choose(shell, 0, "vocal")
	check_eq(_plan(shell).size(), 4, "安排都還在")
	check(_text(shell, "MessageLabel").contains("週四早") and _text(shell, "MessageLabel").contains("歌藝這週已經上滿 3 堂"), "說明：%s" % _text(shell, "MessageLabel"))
	check(_text(shell, "Lessons/sing").contains("4上3"), "堂數超額")
	check(_texts(_node(shell, _slot(9))).contains("改休息") if _node(shell, _slot(9)) else false, "格子以文字標示")
	_choose(shell, 3, "shift")
	check(not _text(shell, "MessageLabel").contains("上滿"), "恢復正常")
	check_eq(_plan(shell)[9], "vocal", "不需要重新安排")


func test_debt_and_bankruptcy_are_warned() -> void:
	var shell: AppShell = await _board()
	var session: GameSession = _session(shell)
	session.state.cash = 5000
	shell.open(Routes.SCHEDULE, {}, true)
	check(_text(shell, "CashLabel").contains("-3,000") and _text(shell, "CashLabel").contains("欠錢"), "負債：%s" % _text(shell, "CashLabel"))
	session.state.week = 2
	session.state.plan = WeekPlan.new(2)
	session.state.debt_weeks = 1
	shell.open(Routes.SCHEDULE, {}, true)
	check(_text(shell, "CashLabel").contains("撐不下去"), "破產：%s" % _text(shell, "CashLabel"))


func test_running_the_week_is_clearly_not_open_yet() -> void:
	var shell: AppShell = await _board()
	var button: Button = _node(shell, "StartButton")
	check(button != null and button.disabled and _texts(button).contains("尚未開放"), "標示未開放而且不能按")
	check_eq(_session(shell).state.phase, GameState.Phase.PLANNING, "沒有結算")


# ---- 選活動

func test_all_courses_are_listed_with_what_the_player_needs() -> void:
	var shell: AppShell = await _board()
	var session: GameSession = _session(shell)
	_tap(shell, _slot(14))
	check(_texts(shell.screen).contains("週五晚"), "說明是哪一格")
	for course: Courses.Course in session.catalog.courses.all:
		if not _tap(shell, _card(course.id)):
			continue
		var shown: String = "\n".join(["TitleLabel", "FactsLabel", "NoteLabel"].map(func(label: String) -> String: return _text(shell, label)))
		for expected: String in [course.name, Courses.LEVELS[course.level], Abilities.NAMES[course.ability], UiTokens.money(course.cost), "疲勞"]:
			check(shown.contains(expected), "%s：應說明「%s」：%s" % [course.id, expected, shown])
		if course.requires > 0:
			var value: int = session.known_ability("mu", course.ability)
			check(shown.contains(str(course.requires)) and shown.contains("還差 %d" % (course.requires - value)), "%s：門檻與差距：%s" % [course.id, shown])
			check((_node(shell, "ConfirmButton") as Button).disabled, "不能排入")
			check(_texts(_node(shell, _card(course.id))).contains("差 %d" % (course.requires - value)), "卡片上也有文字，不只靠顏色")
			check((_node(shell, _card(course.id)).find_children("*", "IconView", true, false)[0] as Control).is_visible_in_tree(), "%s：有鎖頭" % course.id)
		else:
			var offer: CourseOffer = session.courses_at(session.current_plan(), 14).filter(func(each: CourseOffer) -> bool: return each.course.id == course.id)[0]
			check(shown.contains("%d → %d" % [offer.value, offer.value + offer.gain]) and shown.contains("疲勞 0 → %d" % course.fatigue), "%s：成長與疲勞：%s" % [course.id, shown])
			check(_texts(_node(shell, _card(course.id))).contains("+%d" % offer.gain), "%s：卡片上的成長" % course.id)
		check(shown.contains("排了 0 堂，最多 3 堂"), "%s：每週堂數：%s" % [course.id, shown])
	check(_plan(shell).is_empty(), "看過每一門都不改變行程")
	await _back(shell)
	for slot: int in [0, 3]:
		_choose(shell, slot, "vocal")
	_tap(shell, _slot(9))
	_tap(shell, _card("pop_singing"))
	var then: int = session.courses_at(session.current_plan(), 9).filter(func(offer: CourseOffer) -> bool: return offer.course.id == "vocal")[0].value
	check(then > session.known_ability("mu", "sing"), "這週稍早的課已經讓歌藝提升")
	check(_texts(_node(shell, "Picker")).contains("歌藝 %d" % then) and _text(shell, "NoteLabel").contains("目前 %d" % then), "欄頭與說明使用同一個數值")
	for id: String in ["rest", "shift"]:
		_tap(shell, _card(id))
	check(_node(shell, _card("rehearse")) == null, "不提供新增排練")


func test_leaving_the_picker_changes_nothing() -> void:
	var shell: AppShell = await _board()
	_choose(shell, 2, "drama")
	var before: Dictionary = _plan(shell)
	_tap(shell, _slot(2))
	_tap(shell, _card("shift"))
	await _back(shell)
	check_eq(shell.current_route(), Routes.SCHEDULE, "先回到行程，不離開畫面")
	check((_node(shell, "Board") as Control).is_visible_in_tree() if _node(shell, "Board") else false, "看到 21 格")
	check(_plan(shell) == before, "取消不改變行程")
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "再返回才離開")


## 排入之前就說明會影響後面的哪一格。
func test_the_picker_warns_about_later_slots() -> void:
	var shell: AppShell = await _board()
	for slot: int in [3, 6, 9]:
		_choose(shell, slot, "vocal")
	_tap(shell, _slot(0))
	_tap(shell, _card("vocal"))
	check(_text(shell, "NoteLabel").contains("週四早"), "指出後面的格子：%s" % _text(shell, "NoteLabel"))
	await _back(shell)
	_tap(shell, _slot(12))
	_tap(shell, _card("vocal"))
	check(_text(shell, "NoteLabel").contains("歌藝這週已經上滿 3 堂"), "第 4 堂：%s" % _text(shell, "NoteLabel"))
	check((_node(shell, "ConfirmButton") as Button).disabled if _node(shell, "ConfirmButton") else false, "不能再新增")


# ---- 連續填入

func test_filling_many_slots_and_counting_taps() -> void:
	var shell: AppShell = await _board()
	_taps = 0
	for activity: String in EXAMPLE:
		if activity == "shift":
			_fill_with(shell, activity)
		else:
			_tap(shell, "ChangeButton")
			_tap(shell, _card(activity))
			_tap(shell, "ConfirmButton")
		for slot: int in EXAMPLE[activity]:
			_tap(shell, _slot(slot))
			check_eq(_plan(shell).get(slot, ""), activity, "立即排入")
			check(not shell.screen.modal.is_open(), "不逐格確認")
	_tap(shell, "StopButton")
	print("連續填入 13 格共 %d 次點擊" % _taps)
	check_eq(_plan(shell).size(), 13, "13 格都排好")
	check(_taps <= 26, "實際 %d 次" % _taps)
	check((_node(shell, "FillButton") as Control).is_visible_in_tree() if _node(shell, "FillButton") else false, "已離開連續填入")


func test_fill_mode_is_obvious_and_back_leaves_it_first() -> void:
	var shell: AppShell = await _board()
	_fill_with(shell, "vocal")
	var shown: String = _texts(shell.screen)
	check(shown.contains("連續填入") and shown.contains("基礎發聲"), "說明模式與目前的活動")
	_tap(shell, _slot(0))
	var edges: Array = (_node(shell, "Board") as WeekBoard).cells.map(func(cell: ActivityTile) -> ActivityTile.Edge: return cell._edge)
	check_eq([edges[0], edges.count(ActivityTile.Edge.CHOSEN)], [ActivityTile.Edge.CHOSEN, 1], "同一項活動的格子有外框")
	_tap(shell, "ChangeButton")
	await _back(shell)
	check(_text(shell, "MessageLabel").contains("基礎發聲"), "更換到一半返回，仍是原本的活動")
	await _back(shell)
	check_eq(shell.current_route(), Routes.SCHEDULE, "返回鍵先結束連續填入")
	_tap(shell, _slot(1))
	check_eq(_plan(shell), {0: "vocal"} as Dictionary[int, String], "結束後點格子是選活動，不再填入")
	await _back(shell)
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "之後才離開")


func test_a_refused_fill_keeps_the_plan_and_says_why() -> void:
	var shell: AppShell = await _board()
	_choose(shell, 9, "drama")
	_fill_with(shell, "vocal")
	for slot: int in [0, 3, 6]:
		_tap(shell, _slot(slot))
	var before: Dictionary = _plan(shell)
	_tap(shell, _slot(9))
	check(_plan(shell) == before, "原本的安排不變")
	check_eq(_text(shell, "MessageLabel"), "週四早沒有排入：歌藝這週已經上滿 3 堂", "說明")
	for count: int in 5:
		_tap(shell, _slot(0))
	check(_plan(shell) == before, "連點同一格不會取消或重複")


# ---- 連點

## 等保護時間過去。以實際經過的時間判斷，機器忙碌時也不會提早。
func _until_ready(shell: AppShell) -> void:
	while Time.get_ticks_msec() <= shell.screen._ready_at:
		await tree.process_frame


## 有動畫設定時，切換區塊後的短時間內不接受操作，第二下不會落在剛出現的按鈕上。
func test_a_double_tap_never_reaches_the_next_view() -> void:
	var shell: AppShell = await _board()
	shell.context.motion.instant = false
	_tap(shell, _slot(0))
	_tap(shell, _card("vocal"))
	check(not _text(shell, "TitleLabel").contains("基礎發聲"), "剛切換時不接受選擇")
	await _until_ready(shell)
	_tap(shell, _card("vocal"))
	for count: int in 3:
		if _node(shell, "ConfirmButton"):
			(_node(shell, "ConfirmButton") as Button).pressed.emit()
	if _node(shell, _slot(5)):
		(_node(shell, _slot(5)) as Button).pressed.emit()
	check_eq(_plan(shell), {0: "vocal"} as Dictionary[int, String], "只排入一次")
	check((_node(shell, "Board") as Control).is_visible_in_tree() if _node(shell, "Board") else false, "沒有又打開選活動")


# ---- 保存

func test_editing_does_not_write_but_leaving_does() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _board("mu", files)
	files.writes = 0
	_choose(shell, 0, "vocal")
	_fill_with(shell, "shift")
	for slot: int in [3, 6, 9]:
		_tap(shell, _slot(slot))
	check_eq(files.writes, 0, "編輯途中不寫入")
	var expected: Dictionary = _plan(shell)
	shell.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(_stored().current_plan().slots == expected, "連續填入途中進入背景")
	check(_text(shell, "MessageLabel").contains("打工"), "回來時仍在連續填入")
	_tap(shell, _slot(12))
	shell.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check_eq(_stored().current_plan().slots.size(), 5, "正常關閉")
	_tap(shell, _slot(15))
	await _back(shell)
	await _back(shell)
	check_eq(shell.current_route(), Routes.OFFICE, "離開")
	check_eq(_stored().current_plan().slots.size(), 6, "離開畫面")
	_tap(shell, "ScheduleButton")
	check(_text(shell, "Board/Slot15/Lines/Name").contains("打工"), "再進來還在")


func test_a_failed_save_is_told_and_retried() -> void:
	var files: SwitchableFiles = SwitchableFiles.new()
	var shell: AppShell = await _board("mu", files)
	_choose(shell, 0, "vocal")
	files.is_broken = true
	await _back(shell)
	await tree.process_frame
	check(shell.screen.modal.is_open(), "提醒保存失敗")
	check_eq(_plan(shell).size(), 1, "行程還在")
	_tap(shell, "NoticeCloseButton")
	files.is_broken = false
	_tap(shell, "ScheduleButton")
	check_eq(_stored().current_plan().slots.size(), 1, "下一次換頁補存")


## 有排到一半的行程時直接回到行程，返回鍵到工作室。沒有時從工作室開始。
func test_loading_a_draft_returns_to_the_schedule() -> void:
	for has_draft: bool in [true, false]:
		var shell: AppShell = await _board()
		if has_draft:
			_choose(shell, 0, "vocal")
		await _back(shell)
		shell.context.service.save_game(ONE)
		_tap(shell, "SaveButton")
		_tap(shell, "LoadTab")
		(shell.screen.get_node("%%Tickets/Ticket%d" % ONE) as Button).pressed.emit()
		if shell.screen.modal.is_open():
			_tap(shell, "NoticeConfirmButton")
		check_eq(shell.current_route(), Routes.SCHEDULE if has_draft else Routes.OFFICE, "讀檔之後的畫面")
		if has_draft:
			check(_text(shell, "Board/Slot0/Lines/Name").contains("基礎發聲"), "草稿還在")
			await _back(shell)
			check_eq(shell.current_route(), Routes.OFFICE, "返回鍵到工作室，不是標題")
			check(_session(shell) != null, "這一局還在")
		tear_down()
		await tree.process_frame


# ---- 舊行程與隔離

## 存檔中已有的排練照常顯示。日後規則改變而不合法的行程，仍然畫得出 21 格並說明，不會出錯。
func test_unusual_plans_can_still_be_shown() -> void:
	var shell: AppShell = await _board()
	var session: GameSession = _session(shell)
	session.set_slot(0, "rehearse")
	shell.open(Routes.SCHEDULE, {}, true)
	check(_text(shell, "Board/Slot0/Lines/Name").contains("排練"), "已有的排練")
	for slot: int in 7:
		session.state.plan.slots[slot] = "shift"
	session.state.plan.slots[20] = "removed_course"
	shell.open(Routes.SCHEDULE, {}, true)
	check(_text(shell, "Board/Slot6/Lines/Name").contains("打工"), "超過次數的原樣顯示")
	check(_texts(_node(shell, _slot(20))).contains("停辦活動"), "已不存在的活動也有名稱")
	check(_text(shell, "MessageLabel").contains("週三早"), "指出第一個問題：%s" % _text(shell, "MessageLabel"))
	_tap(shell, _slot(6))
	await _back(shell)


func test_the_screen_never_touches_the_state_directly() -> void:
	for path: String in ["res://src/ui/screens/schedule_screen.gd", "res://src/ui/components/week_board.gd", "res://src/ui/components/activity_tile.gd", "res://src/ui/components/activity_picker.gd", "res://src/ui/components/fatigue_line.gd"]:
		check(FileAccess.file_exists(path), "%s 存在" % path)
		var source: String = FileAccess.get_file_as_string(path)
		for forbidden: String in ["state.plan", "state.artist", ".set_slot(", "commit_week", "starting_cash", "final_week", "debt_grace_weeks", "SeededRng", ".effect", "entry.rest"]:
			check(not source.contains(forbidden), "%s 不應使用 %s" % [path.get_file(), forbidden])


func test_every_control_is_reachable_with_arrow_keys() -> void:
	var shell: AppShell = await _board()
	for view: String in ["board", "fill", "picker"]:
		match view:
			"fill":
				_fill_with(shell, "vocal")
			"picker":
				_tap(shell, "ChangeButton")
		await tree.process_frame
		await tree.process_frame
		var start: Control = _viewport.gui_get_focus_owner()
		check(start != null, "%s：有預設焦點" % view)
		if start == null:
			continue
		var reached: Array[Control] = [start]
		for from: Control in reached:
			for key: Key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
				from.grab_focus()
				for pressed: bool in [true, false]:
					var event: InputEventKey = InputEventKey.new()
					event.keycode = key
					event.pressed = pressed
					_viewport.push_input(event)
				var next: Control = _viewport.gui_get_focus_owner()
				if next and not next in reached:
					reached.append(next)
		for button: Button in shell.screen.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not button.disabled:
				check(button in reached, "%s：方向鍵走不到 %s" % [view, button.name])


## 內容改變或切換區塊時，格子、人物欄與下方按鈕都停在原處，不會左右或上下跳動。
func test_nothing_moves_while_editing() -> void:
	for layout: Array in [[Vector2i(1280, 720), 0], [Vector2i(1113, 626), 0], [Vector2i(1113, 626), 56]]:
		var canvas: Vector2i = layout[0]
		SafeFrame.simulated_insets = Vector4(layout[1], 0, layout[1], 0)
		var shell: AppShell = await _signed()
		_viewport.size = canvas
		shell.open(Routes.SCHEDULE)
		await tree.process_frame
		await tree.process_frame
		var watched: Array = ["Board/Slot0", "Board/Slot20", "NameLabel", "CashLabel", "Lessons/act"]
		var places: Callable = func() -> Array: return watched.map(func(path: String) -> Vector2: return (_node(shell, path) as Control).global_position.round())
		var before: Array = places.call()
		for slot: int in [3, 6, 9]:
			_choose(shell, slot, "vocal")
		_choose(shell, 0, "vocal")
		await tree.process_frame
		await tree.process_frame
		check_eq(places.call(), before, "%s：堂數超額" % canvas)
		_fill_with(shell, "shift")
		await tree.process_frame
		await tree.process_frame
		check_eq(places.call(), before, "%s：連續填入" % canvas)
		_session(shell).state.cash = -20000
		_session(shell).state.debt_weeks = 1
		_tap(shell, _slot(0))
		await tree.process_frame
		await tree.process_frame
		check(_text(shell, "CashLabel").contains("撐不下去"), "破產警語")
		check_eq(places.call(), before, "%s：最長的警語也不撐開版面" % canvas)
		_tap(shell, "ChangeButton")
		await tree.process_frame
		await tree.process_frame
		check_eq((_node(shell, "NameLabel") as Control).global_position.round(), before[2], "%s：選活動時人物欄不動" % canvas)
		tear_down()
		await tree.process_frame


# ---- 停掉的格子

## 已經排好但會改成休息的格子：點開時說明原因，疲勞寫活動本身的增減，不可寫成休息的恢復。
func test_a_stopped_slot_explains_itself() -> void:
	var shell: AppShell = await _board()
	var session: GameSession = _session(shell)
	session.set_slot(6, "shift")
	session.set_slot(7, "drama")
	for sample: Array in [[0, "vocal"], [1, "drama"], [2, "rhythm_basics"], [3, "posture"], [4, "speech_basics"], [5, "idea_sparks"]]:
		session.set_slot(sample[0], sample[1])
	shell.open(Routes.SCHEDULE, {}, true)
	check(_texts(_node(shell, _slot(6))).contains("改休息"), "週三早停掉")
	check(_texts(_node(shell, _slot(5))).contains("成長減少"), "疲勞高的課寫出成長減少")
	check_eq([(_node(shell, _slot(6)) as ActivityTile)._edge, (_node(shell, _slot(5)) as ActivityTile)._edge], [ActivityTile.Edge.TROUBLE, ActivityTile.Edge.NORMAL], "停掉的格子另有粗框與斜線")
	_tap(shell, _slot(6))
	check(_text(shell, "NoteLabel").contains("太累了"), "打工也要說明原因：%s" % _text(shell, "NoteLabel"))
	check(_text(shell, "FactsLabel").contains("疲勞 +12"), "疲勞：%s" % _text(shell, "FactsLabel"))
	await _back(shell)
	_tap(shell, _slot(4))
	check(_text(shell, "NoteLabel").contains("已經累了"), "成長減少的原因：%s" % _text(shell, "NoteLabel"))


## 因為疲勞而少上的課，堂數也看得出來。
func test_lessons_show_how_many_really_happen() -> void:
	var shell: AppShell = await _board()
	_session(shell).state.artist.fatigue = 60
	for slot: int in 3:
		_session(shell).set_slot(slot, "vocal")
	shell.open(Routes.SCHEDULE, {}, true)
	var lessons: Vector2i = _session(shell).weekly_lessons(_session(shell).current_plan())["sing"]
	check(lessons.y < lessons.x, "有課停掉")
	check(_text(shell, "Lessons/sing").contains("%d上%d" % [lessons.x, lessons.y]), "堂數：%s" % _text(shell, "Lessons/sing"))


## 再點一次同一格不會把剛才的警告蓋掉，也不說已填入一格其實會停掉的課。
func test_filling_the_same_slot_again_keeps_the_warning() -> void:
	var shell: AppShell = await _board()
	for slot: int in [3, 6, 9]:
		_choose(shell, slot, "vocal")
	_fill_with(shell, "vocal")
	_tap(shell, _slot(0))
	var warning: String = _text(shell, "MessageLabel")
	check(warning.contains("週四早會改成休息"), "填入後說明影響：%s" % warning)
	_tap(shell, _slot(0))
	check_eq(_text(shell, "MessageLabel"), warning, "連點後警告還在")
	_tap(shell, _slot(9))
	check(_text(shell, "MessageLabel").contains("歌藝這週已經上滿 3 堂"), "停掉的格子說明原因：%s" % _text(shell, "MessageLabel"))


## 這週稍早的課會讓後面的格子解鎖時，連續填入也選得到，不能只看第一個空格。
func test_a_course_unlocked_later_this_week_can_be_filled() -> void:
	var shell: AppShell = await _board()
	_session(shell).state.artist.abilities["sing"] = 392
	_session(shell).set_slot(1, "vocal")
	shell.open(Routes.SCHEDULE, {}, true)
	_tap(shell, "FillButton")
	_tap(shell, _card("vocal_master"))
	check((_node(shell, "ConfirmButton") as Button).disabled, "整週都達不到的不能選")
	_tap(shell, _card("pop_singing"))
	check(_text(shell, "NoteLabel").contains("400"), "說明門檻：%s" % _text(shell, "NoteLabel"))
	if not _tap(shell, "ConfirmButton"):
		return
	_tap(shell, _slot(0))
	check(not _plan(shell).has(0) and _text(shell, "MessageLabel").contains("歌藝需要 400"), "還沒達到的格子說明原因")
	_tap(shell, _slot(4))
	check_eq(_plan(shell).get(4, ""), "pop_singing", "達到之後的格子可以填")


# ---- 說明的內容

## 只推薦現在真的能上的課。已經上滿時改說下週，到頂時不說永遠達不到的門檻。
func test_advice_can_be_followed() -> void:
	var shell: AppShell = await _board()
	_tap(shell, _slot(9))
	_tap(shell, _card("pop_singing"))
	check(_text(shell, "NoteLabel").contains("可以先上「基礎發聲」"), "可以上：%s" % _text(shell, "NoteLabel"))
	await _back(shell)
	for slot: int in 3:
		_choose(shell, slot, "vocal")
	_tap(shell, _slot(9))
	_tap(shell, _card("pop_singing"))
	check(_text(shell, "NoteLabel").contains("下週") and not _text(shell, "NoteLabel").contains("可以先上"), "已滿：%s" % _text(shell, "NoteLabel"))
	await _back(shell)
	_session(shell).state.candidates["mu"].potential.caps["dance"] = _session(shell).state.artist.abilities["dance"]
	_tap(shell, _slot(9))
	_tap(shell, _card("pop_dance"))
	var shown: String = _text(shell, "TitleLabel") + _text(shell, "NoteLabel")
	check(shown.contains("沒有成長空間") and not shown.contains("還差") and not shown.contains("解鎖"), "到頂：%s" % shown)


func test_debt_is_mentioned_before_choosing() -> void:
	var shell: AppShell = await _board()
	_session(shell).state.cash = 9000
	shell.open(Routes.SCHEDULE, {}, true)
	_tap(shell, _slot(0))
	_tap(shell, _card("vocal"))
	check(_text(shell, "NoteLabel").contains("欠 500 元"), "這堂課會讓公司欠錢：%s" % _text(shell, "NoteLabel"))
	_tap(shell, _card("shift"))
	check(not _text(shell, "NoteLabel").contains("欠"), "打工不會")
	await _back(shell)
	_session(shell).state.cash = 1000
	_tap(shell, _slot(0))
	_tap(shell, _card("shift"))
	check(_session(shell).outlook(_session(shell).current_plan()).is_in_debt() and not _text(shell, "NoteLabel").contains("欠"), "本來就會欠錢時，打工是在改善，不說是它造成的")


func test_the_last_week_does_not_promise_another() -> void:
	var shell: AppShell = await _board()
	check(_text(shell, "FatigueLabel").contains("帶到下週"), "還有下一週")
	_session(shell).state.week = 4
	_session(shell).state.plan = WeekPlan.new(4)
	shell.open(Routes.SCHEDULE, {}, true)
	check(not _text(shell, "FatigueLabel").contains("下週"), "最後一週：%s" % _text(shell, "FatigueLabel"))


func test_the_studio_after_the_week_says_so() -> void:
	var shell: AppShell = await _signed()
	_session(shell).set_slot(0, "vocal")
	_session(shell).commit_week(_session(shell).current_plan())
	shell.open(Routes.OFFICE, {}, true)
	check(not _texts(shell.screen).contains("休息 21"), "不可說這週都在休息")
	check(not (_node(shell, "ScheduleButton") as Control).visible and _texts(shell.screen).contains("週報還沒有開放"), "說明為什麼不能排")


# ---- 返回與版面

## 連按兩下返回，第二下不會離開畫面。
func test_a_double_back_only_goes_one_step() -> void:
	for mode: String in ["pick", "fill"]:
		var shell: AppShell = await _board()
		if mode == "pick":
			_tap(shell, _slot(0))
		else:
			_fill_with(shell, "vocal")
		shell.context.motion.instant = false
		await _back(shell)
		await _back(shell)
		check_eq(shell.current_route(), Routes.SCHEDULE, "%s：還在行程" % mode)
		await _until_ready(shell)
		shell.context.motion.instant = true
		await _back(shell)
		check_eq(shell.current_route(), Routes.OFFICE, "%s：之後可以離開" % mode)
		tear_down()
		await tree.process_frame


## 在這個畫面切換大字模式，版面要立刻重排，切回來也一樣。
func test_switching_text_size_relayouts_at_once() -> void:
	var shell: AppShell = await _board()
	var bottom: Callable = func() -> float: return (_node(shell, "FillButton") as Control).get_global_rect().end.y
	for canvas: Vector2i in [Vector2i(1113, 626), Vector2i(1280, 720), Vector2i(1113, 626)]:
		_viewport.size = canvas
		await tree.process_frame
		await tree.process_frame
		check(bottom.call() <= canvas.y - UiTokens.EDGE_Y + 1, "%s：按鈕底部 %d" % [canvas, bottom.call()])
		check_eq((_node(shell, "FatigueChart") as Control).visible, canvas.y >= 700, "%s：走勢" % canvas)
	check(_text(shell, "Lessons/sing").begins_with("歌 "), "堂數改用短名稱")


## 點任何一張卡片，版面都不會被說明文字撐開。
func test_no_description_stretches_the_screen() -> void:
	SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)
	for id: String in ["mu", "yuan"]:
		var shell: AppShell = await _signed(id)
		_viewport.size = Vector2i(1113, 626)
		for slot: int in [3, 6, 9]:
			_session(shell).set_slot(slot, "vocal")
		_session(shell).state.cash = 9000
		# 直接改過的金額存不進去，不讓存檔失敗的視窗擋住畫面。
		shell.context.service._saved_progress = GameService._progress_of(_session(shell))
		shell.open(Routes.SCHEDULE)
		for mode: String in [_slot(0), "FillButton"]:
			_tap(shell, mode)
			for card: String in (_node(shell, "Picker") as ActivityPicker).cards:
				_tap(shell, _card(card))
				await tree.process_frame
				check_eq((_node(shell, "Rows") as Control).size.x, 921.0, "%s %s %s" % [id, mode, card])
			await _back(shell)
		SafeFrame.simulated_insets = Vector4.ZERO
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null
		SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)


## 更長的手機開大字模式時，人物會往右站，格子與時段名稱要讓開。
func test_the_board_makes_room_for_the_face_on_very_wide_screens() -> void:
	var shell: AppShell = await _signed()
	_viewport.size = Vector2i(1600, 626)
	shell.open(Routes.SCHEDULE)
	await tree.process_frame
	await tree.process_frame
	var face: Rect2 = (_node(shell, "Character") as CharacterView).face_rect()
	for label: Label in (_node(shell, "Board") as WeekBoard)._periods:
		check(not face.intersects(label.get_global_rect()), "%s 遮住臉部" % label.text)
	check((_node(shell, "Board/Slot20") as Control).get_global_rect().end.x <= 1600 - UiTokens.EDGE_X + 1, "右側沒有超出畫面")
