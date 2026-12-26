extends TestCase
## 存讀檔畫面。gallery 預先放入：自動槽第 2 週、壹第 3 週、貳損壞、參空白。

const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const ONE: SaveStore.Slot = SaveStore.Slot.MANUAL_1
const TWO: SaveStore.Slot = SaveStore.Slot.MANUAL_2
const THREE: SaveStore.Slot = SaveStore.Slot.MANUAL_3

var _gallery: ScreenGallery
var _viewport: SubViewport


func _open(screen_name: String) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport)
	_gallery.show(screen_name)
	await tree.process_frame
	return _gallery.shell


func tear_down() -> void:
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()


func _press(shell: AppShell, button_name: String) -> void:
	(shell.screen.get_node("%" + button_name) as Button).pressed.emit()


func _ticket(shell: AppShell, slot: SaveStore.Slot) -> SaveTicket:
	return shell.screen.get_node("%%Tickets/Ticket%d" % slot)


func _text(shell: AppShell, slot: SaveStore.Slot) -> String:
	var ticket: SaveTicket = _ticket(shell, slot)
	return "%s %s" % [ticket.get_node("%HeadlineLabel").text, ticket.get_node("%DetailLabel").text]


func _week(slot: SaveStore.Slot) -> int:
	var result: LoadResult = _gallery.store.load_slot(slot, ContentLoader.load_catalog().catalog)
	return result.session.state.week if result.session else 0


func test_shows_what_each_slot_contains() -> void:
	var shell: AppShell = await _open("10-saves")
	check_eq(_text(shell, AUTO), "第 2 週 江沐禾 64,000 元", "自動槽")
	check_eq(_text(shell, ONE), "第 3 週 許知遠 68,000 元", "壹")
	check(_text(shell, TWO).begins_with("存檔損壞"), "貳")
	check(_text(shell, THREE).begins_with("空白欄位"), "參")


func test_saves_to_an_empty_slot() -> void:
	var shell: AppShell = await _open("10-saves")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存好了", "提示")
	check(_text(shell, THREE).begins_with("第 1 週 尚未簽約"), "畫面更新")
	check_eq(_week(THREE), 1, "寫入檔案")


func test_overwriting_needs_confirmation() -> void:
	var shell: AppShell = await _open("10-saves")
	_ticket(shell, ONE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "覆蓋存檔？", "先確認")
	_press(shell, "NoticeCloseButton")
	check_eq(_week(ONE), 3, "取消後不變")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(_week(ONE), 1, "確認後才覆蓋")


func test_overwriting_a_damaged_slot_does_not_promise_a_backup() -> void:
	var shell: AppShell = await _open("10-saves")
	_ticket(shell, TWO).pressed.emit()
	check(shell.screen.get_node("%NoticeBody").text.contains("已經損壞"), "說明存檔已損壞")
	check(not shell.screen.get_node("%NoticeBody").text.contains("備份"), "不承諾保留備份")


func test_autosave_slot_cannot_be_written_by_hand() -> void:
	var shell: AppShell = await _open("10-saves")
	check(_ticket(shell, AUTO).disabled, "存檔時不可選自動槽")
	_press(shell, "LoadTab")
	check(not _ticket(shell, AUTO).disabled, "讀檔時可選自動槽")
	check(_ticket(shell, TWO).disabled and _ticket(shell, THREE).disabled, "損壞與空白不可讀")


func test_loading_replaces_the_game_and_opens_the_office() -> void:
	var shell: AppShell = await _open("10-saves")
	_press(shell, "LoadTab")
	var before: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	check(shell.context.service.session == before, "確認前不變")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "進入主畫面")
	check_eq(shell.context.service.session.state.week, 3, "讀到的進度")
	check(shell.screen.get_node("%HeadlineLabel").text.contains("許知遠"), "顯示已簽約的藝人")


func test_recovered_save_is_explained_before_continuing() -> void:
	var shell: AppShell = await _open("10-saves")
	_gallery.store.save(ONE, shell.context.service.inspect(AUTO).session)
	var broken: FileAccess = FileAccess.open(_gallery.store.path(ONE), FileAccess.WRITE)
	broken.store_string("broken")
	broken.close()
	_press(shell, "LoadTab")
	check(_ticket(shell, ONE).get_node("%TimeLabel").text.contains("備份"), "票根標示")
	var playing: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "改用備份？", "先說明")
	check(shell.screen.get_node("%NoticeBody").text.contains("第 3 週"), "備份是壹原本的進度")
	_press(shell, "NoticeCloseButton")
	check(shell.context.service.session == playing, "取消後目前遊戲不變")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "確認後進入")
	check_eq(shell.context.service.session.state.week, 3, "讀到備份")


func test_newer_save_is_protected_until_deleted() -> void:
	var shell: AppShell = await _open("10-saves")
	var newer: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	newer.store_string("{\"schema\":2,\"future\":true}")
	newer.close()
	shell.screen.refresh()
	check(_text(shell, THREE).contains("請先更新遊戲"), "說明原因")
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "沒有存檔", "拒絕覆寫")
	_press(shell, "NoticeCloseButton")
	_press(shell, "DeleteTab")
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check(_text(shell, THREE).begins_with("空白欄位"), "刪除後清空")


func test_deleting_needs_confirmation() -> void:
	var shell: AppShell = await _open("10-saves")
	_press(shell, "DeleteTab")
	check(_ticket(shell, THREE).disabled, "空槽不可刪除")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeCloseButton")
	check_eq(_week(ONE), 3, "取消後保留")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(_week(ONE), 0, "確認後刪除")
	check_eq(_week(AUTO), 2, "其他槽不受影響")


func test_new_game_warns_when_an_autosave_would_be_replaced() -> void:
	var shell: AppShell = await _open("01-title")
	_press(shell, "StartButton")
	check(shell.screen.get_node("%NoticeBody").text.contains("自動存檔裡有第 2 週的進度"), "告知會取代的進度")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "自動存檔會被取代", "標題就說明後果")
	_press(shell, "NoticeCloseButton")
	check_eq(shell.current_route(), Routes.TITLE, "取消後留在標題")
	_gallery.store.delete(AUTO)
	_press(shell, "StartButton")
	check(not shell.screen.get_node("%NoticeBody").text.contains("自動存檔"), "沒有自動存檔時不提醒")


func test_title_offers_loading_only_when_a_save_exists() -> void:
	var shell: AppShell = await _open("01-title")
	check(not shell.screen.get_node("%LoadButton").disabled, "有存檔")
	_gallery.clean()
	_gallery.show("01-title")
	check(shell.screen.get_node("%LoadButton").disabled, "沒有存檔")
