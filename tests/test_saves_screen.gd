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
		# 封存副本不會隨存檔槽刪除，測試自己清掉，才不會留到下一項。
		var directory: String = _gallery.store.path(THREE).get_base_dir()
		for file: String in _kept_files():
			DirAccess.remove_absolute(directory.path_join(file))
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
	var shell: AppShell = await _open("14-saves")
	check_eq(_text(shell, AUTO), "第 2 週 江沐禾 64,000 元", "自動槽")
	check_eq(_text(shell, ONE), "第 3 週 許知遠 68,000 元", "壹")
	check(_text(shell, TWO).begins_with("存檔損壞"), "貳")
	check(_text(shell, THREE).begins_with("空白欄位"), "參")


func test_saves_to_an_empty_slot() -> void:
	var shell: AppShell = await _open("14-saves")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存好了", "提示")
	check(_text(shell, THREE).begins_with("準備期 第 2 天 尚未簽約"), "畫面更新")
	check_eq(_week(THREE), 1, "寫入檔案")


func test_overwriting_needs_confirmation() -> void:
	var shell: AppShell = await _open("14-saves")
	_ticket(shell, ONE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "覆蓋存檔？", "先確認")
	_press(shell, "NoticeCloseButton")
	check_eq(_week(ONE), 3, "取消後不變")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(_week(ONE), 1, "確認後才覆蓋")


func test_overwriting_a_damaged_slot_does_not_promise_a_backup() -> void:
	var shell: AppShell = await _open("14-saves")
	_ticket(shell, TWO).pressed.emit()
	check(shell.screen.get_node("%NoticeBody").text.contains("已經損壞"), "說明存檔已損壞")
	check(not shell.screen.get_node("%NoticeBody").text.contains("備份"), "不承諾保留備份")


func test_autosave_slot_cannot_be_written_by_hand() -> void:
	var shell: AppShell = await _open("14-saves")
	check(_ticket(shell, AUTO).disabled, "存檔時不可選自動槽")
	_press(shell, "LoadTab")
	check(not _ticket(shell, AUTO).disabled, "讀檔時可選自動槽")
	check(_ticket(shell, TWO).disabled and _ticket(shell, THREE).disabled, "損壞與空白不可讀")


func test_loading_replaces_the_game_and_opens_the_office() -> void:
	var shell: AppShell = await _open("14-saves")
	_press(shell, "LoadTab")
	var before: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	check(shell.context.service.session == before, "確認前不變")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "進入主畫面")
	check_eq(shell.context.service.session.state.week, 3, "讀到的進度")
	check(shell.screen.get_node("%HeadlineLabel").text.contains("許知遠"), "顯示已簽約的藝人")


func test_recovered_save_is_explained_before_continuing() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.store.save(ONE, shell.context.service.inspect(AUTO).session)
	var broken: FileAccess = FileAccess.open(_gallery.store.path(ONE), FileAccess.WRITE)
	broken.store_string("broken")
	broken.close()
	_press(shell, "LoadTab")
	check(_source(shell, ONE).contains("備份"), "票根標示")
	var playing: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "從備份恢復", "先說明")
	check(shell.screen.get_node("%NoticeBody").text.contains("第 3 週"), "備份是壹原本的進度")
	_press(shell, "NoticeCloseButton")
	check(shell.context.service.session == playing, "取消後目前遊戲不變")
	_ticket(shell, ONE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "確認後進入")
	check_eq(shell.context.service.session.state.week, 3, "讀到備份")


## 備份是第 2 週。中斷的存檔裡，備份是第 2 週、已寫好的新檔是第 3 週。
func test_tickets_name_the_recovery_source() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.arrange_backup_recovery(TWO)
	_gallery.arrange_interrupted_save(THREE)
	_press(shell, "LoadTab")
	check_eq(_source(shell, TWO), "從備份恢復", "備份來源")
	check(_text(shell, TWO).begins_with("第 2 週"), "備份的進度")
	check_eq(_source(shell, THREE), "中斷存檔恢復", "中斷來源")
	check(_text(shell, THREE).begins_with("第 3 週"), "中斷存檔的進度")
	check_eq(_source(shell, AUTO), "", "正常存檔不標示來源")
	check(_ticket(shell, THREE).get_node("%TimeLabel").text.begins_with("20"), "仍顯示存檔時間")


func test_backup_recovery_is_explained_and_can_be_cancelled() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.arrange_backup_recovery(THREE)
	await _check_recovery(shell, "從備份恢復", "正式存檔無法使用，\n找到第 2 週的有效備份，是否讀取？", 2)


func test_interrupted_save_is_not_described_as_an_older_backup() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.arrange_interrupted_save(THREE)
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	for wrong: String in ["備份", "比你記得的早", "無法使用"]:
		check(not shell.screen.get_node("%NoticeBody").text.contains(wrong), "不可提到「%s」" % wrong)
	_press(shell, "NoticeCloseButton")
	await _check_recovery(shell, "中斷存檔恢復", "上次存檔時遊戲意外中斷，\n找到第 3 週的有效進度，是否恢復？", 3)


## 存檔在寫入新檔後中斷，而正式檔也損壞時，來源仍是中斷的存檔。
func test_interrupted_save_beats_a_damaged_main_file() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.arrange_interrupted_save(THREE)
	var broken: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	broken.store_string("damaged")
	broken.close()
	_press(shell, "LoadTab")
	check_eq(_source(shell, THREE), "中斷存檔恢復", "來源")
	check(_text(shell, THREE).begins_with("第 3 週"), "進度")


func test_recovering_an_exploration_names_the_preparation_day() -> void:
	var shell: AppShell = await _open("03-office")
	var service: GameService = shell.context.service
	for day: int in 4:
		service.end_day()
	service.save_game(THREE)
	service.save_game(THREE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	file.store_string("damaged")
	file.close()
	shell.open(Routes.SAVES)
	_ticket(shell, THREE).pressed.emit()
	check(shell.screen.get_node("%NoticeBody").text.contains("找到準備期 第 5 天的有效備份"), shell.screen.get_node("%NoticeBody").text)


## 沒有進行中的遊戲時，同樣先說明來源，但不提未存檔的進度。
func test_recovery_from_the_title_also_asks_first() -> void:
	var shell: AppShell = await _open("01-title")
	_gallery.arrange_interrupted_save(THREE)
	_press(shell, "LoadButton")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "中斷存檔恢復", "先說明")
	check(not shell.screen.get_node("%NoticeBody").text.contains("還沒存檔"), "沒有遊戲會消失")
	check(shell.context.state() == null, "確認前不載入")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.context.state().week if shell.context.state() else 0, 3, "恢復中斷的進度")


## 取消時遊戲與檔案都不變，確認後讀到指定週次。
func _check_recovery(shell: AppShell, title: String, body: String, week: int) -> void:
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	var state: GameState = playing.state
	var before: Dictionary = SaveCodec.encode(playing, 0, "")
	var files: Dictionary = _files()
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, title, "視窗標題")
	check(shell.screen.get_node("%NoticeBody").text.begins_with(body), "說明「%s」" % shell.screen.get_node("%NoticeBody").text)
	check(shell.screen.get_node("%NoticeBody").text.contains("目前還沒存檔的進度會消失"), "保留未存檔警告")
	_press(shell, "NoticeCloseButton")
	check(shell.context.service.session == playing and playing.state == state, "取消後仍是原本的遊戲")
	check_eq(SaveCodec.encode(playing, 0, ""), before, "取消後狀態不變")
	check_eq(_files(), files, "取消後檔案不變")
	check_eq(shell.current_route(), Routes.SAVES, "取消後留在存檔畫面")
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "確認後進入遊戲")
	check_eq(shell.context.state().week, week, "讀到的週次")
	check_eq(_files(), files, "讀檔不改動檔案")
	await tree.process_frame


func _source(shell: AppShell, slot: SaveStore.Slot) -> String:
	var label: Label = _ticket(shell, slot).get_node_or_null("%SourceLabel")
	return label.text if label and label.is_visible_in_tree() else ""


func _files() -> Dictionary:
	var found: Dictionary = {}
	for file: String in DirAccess.get_files_at(ScreenGallery.DIRECTORY):
		found[file] = FileAccess.get_md5(ScreenGallery.DIRECTORY.path_join(file))
	return found


func _write_newer(slot: SaveStore.Slot) -> void:
	var newer: FileAccess = FileAccess.open(_gallery.store.path(slot), FileAccess.WRITE)
	newer.store_string("{\"schema\":%d,\"future\":true}" % (SaveMigrations.CURRENT_SCHEMA + 1))
	newer.close()


## 校驗碼正確，但現金與帳本不符。
func _write_rejected(slot: SaveStore.Slot, from: SaveStore.Slot, suffix: String = "") -> PackedByteArray:
	var body: Dictionary = SaveEnvelope.unpack(FileAccess.get_file_as_bytes(_gallery.store.path(from)), SaveMigrations.CURRENT_SCHEMA).body
	body["cash"] = int(body["cash"]) + 1
	var bytes: PackedByteArray = SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body)
	var file: FileAccess = FileAccess.open(_gallery.store.path(slot, suffix), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return bytes


func _kept_files() -> PackedStringArray:
	var kept: PackedStringArray = []
	var directory: String = _gallery.store.path(THREE).get_base_dir()
	for file: String in DirAccess.get_files_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray():
		if file.contains(SaveStore.KEPT):
			kept.append(file)
	return kept


func test_newer_save_is_protected_until_deleted() -> void:
	var shell: AppShell = await _open("14-saves")
	_write_newer(THREE)
	shell.screen.refresh()
	check(_text(shell, THREE).contains("請先更新遊戲"), "說明原因")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "封存後清出欄位？", "不提供覆寫")
	_press(shell, "NoticeCloseButton")
	check(_text(shell, THREE).contains("請先更新遊戲"), "取消後不變")
	_press(shell, "DeleteTab")
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check(_text(shell, THREE).begins_with("空白欄位"), "玩家可以明確刪除")
	check(_kept_files().is_empty(), "刪除不留下封存檔")


func test_retired_save_is_explained_and_can_only_be_archived() -> void:
	var shell: AppShell = await _open("14-saves")
	var original: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/retired/schema_4.json")
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	file.store_buffer(original)
	file.close()
	shell.screen.refresh()
	check_eq(_text(shell, THREE), "不再支援的舊版存檔 版本太舊，這個版本已經無法讀取。原檔沒有更動。", "說明版本太舊")
	check(not _text(shell, THREE).contains("損壞") and not _text(shell, THREE).contains("升級"), "不說成損壞，也不暗示可以升級")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "封存後清出欄位？", "不提供覆寫")
	check(shell.screen.get_node("%NoticeBody").text.contains("版本太舊"), "確認視窗也說明原因")
	_press(shell, "NoticeCloseButton")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE)) == original, "取消後原檔不變")
	_press(shell, "LoadTab")
	check(not _ticket(shell, THREE).disabled, "讀取分頁也能處理它")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "封存後清出欄位？", "沒有可讀的備份時提供封存，不是讀取")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "已封存", "封存")
	var kept: PackedStringArray = _kept_files()
	check(kept.size() == 1 and FileAccess.get_file_as_bytes(_gallery.store.path(THREE).get_base_dir().path_join(kept[0])) == original, "副本與原檔逐位元相同")


func test_rejected_save_is_explained_and_not_called_damaged() -> void:
	var shell: AppShell = await _open("14-saves")
	_write_rejected(THREE, ONE)
	shell.screen.refresh()
	check_eq(_text(shell, THREE), "受保護的存檔 與這個版本的規則不符，原檔沒有更動。", "說明原因")
	check(not _text(shell, THREE).contains("損壞"), "不說成損壞")
	_press(shell, "LoadTab")
	check(not _ticket(shell, THREE).disabled, "讀取分頁也能處理它")


func test_protected_slot_is_archived_before_it_is_cleared() -> void:
	var shell: AppShell = await _open("14-saves")
	var original: PackedByteArray = _write_rejected(THREE, ONE)
	shell.screen.refresh()
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "封存後清出欄位？", "先確認")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "已封存", "結果")
	var kept: PackedStringArray = _kept_files()
	check_eq(kept.size(), 1, "一份封存副本")
	if kept.size() == 1:
		check(shell.screen.get_node("%NoticeBody").text.contains(kept[0]), "告知檔名")
		check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE).get_base_dir().path_join(kept[0])) == original, "副本與原檔逐位元相同")
	_press(shell, "NoticeCloseButton")
	check(_text(shell, THREE).begins_with("空白欄位"), "欄位清空")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存好了", "清出後可以使用")


func test_archive_that_cannot_clear_the_slot_says_the_copies_are_safe() -> void:
	var shell: AppShell = await _open("14-saves")
	var original: PackedByteArray = _write_rejected(THREE, ONE)
	var files: PickyFiles = PickyFiles.new()
	files.unremovable.append(SaveStore.FILE_NAMES[THREE])
	_gallery.store._files = files
	shell.screen.refresh()
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "已封存，欄位還沒清出", "說明封存已經成功")
	var body: String = shell.screen.get_node("%NoticeBody").text
	check(not body.contains("沒有任何改變") and not body.contains("無法另存"), "不說成沒有封存")
	var kept: PackedStringArray = _kept_files()
	check_eq(kept.size(), 1, "一份封存副本")
	if kept.size() == 1:
		check(body.contains(kept[0]), "告知副本的檔名")
		check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE).get_base_dir().path_join(kept[0])) == original, "副本完整")
	_press(shell, "NoticeCloseButton")
	check(_text(shell, THREE).begins_with("受保護的存檔"), "欄位仍然顯示受保護")
	files.unremovable.clear()
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "已封存", "再試一次可以完成")
	check_eq(_kept_files().size(), 1, "不會多出副本")


func test_archive_that_cannot_copy_says_nothing_changed() -> void:
	var shell: AppShell = await _open("14-saves")
	var original: PackedByteArray = _write_rejected(THREE, ONE)
	var files: PickyFiles = PickyFiles.new()
	_gallery.store._files = files
	shell.screen.refresh()
	# 畫面已經知道這個槽受保護，之後才讀不到。
	files.unreadable.append(SaveStore.FILE_NAMES[THREE])
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "沒有封存", "封存沒有完成")
	check(shell.screen.get_node("%NoticeBody").text.contains("沒有任何改變"), "欄位沒有改變")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE)) == original, "原檔確實沒有改變")
	check(_kept_files().is_empty(), "沒有留下副本")


func test_temporarily_unreadable_slot_is_not_offered_for_archiving() -> void:
	var shell: AppShell = await _open("14-saves")
	_write_rejected(THREE, ONE)
	var files: PickyFiles = PickyFiles.new()
	files.unreadable.append(SaveStore.FILE_NAMES[THREE])
	_gallery.store._files = files
	shell.screen.refresh()
	check(_text(shell, THREE).begins_with("暫時無法讀取"), "說明稍後再試")
	_ticket(shell, THREE).pressed.emit()
	check(shell.screen.get_node("%NoticeTitle").text != "封存後清出欄位？", "讀不到的檔案無法封存，不提供封存")
	_press(shell, "NoticeCloseButton")
	_press(shell, "LoadTab")
	check(_ticket(shell, THREE).disabled, "讀取分頁不能點選")
	check(_kept_files().is_empty(), "沒有留下副本")


func test_older_backup_of_a_protected_slot_is_only_loaded_when_chosen() -> void:
	var shell: AppShell = await _open("14-saves")
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(ONE))
	var original: PackedByteArray = _write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	_press(shell, "LoadTab")
	check(_text(shell, THREE).begins_with("受保護的存檔"), "不自動改用備份")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "讀取較舊的備份？", "由玩家決定")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.context.service.session.state.week, 3, "讀到備份的進度")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE)) == original, "原檔不變")
	check_eq(shell.context.service.save_game(THREE).status, SaveResult.Status.PROTECTED, "這個欄位仍然不能寫入")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(THREE, SaveStore.BACKUP)) == backup, "備份不變")


func test_protected_automatic_slot_can_be_archived_even_with_a_readable_backup() -> void:
	var shell: AppShell = await _open("14-saves")
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(AUTO))
	_write_rejected(AUTO, AUTO)
	var file: FileAccess = FileAccess.open(_gallery.store.path(AUTO, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	shell.screen.refresh()
	check(not _ticket(shell, AUTO).disabled, "存檔分頁可以點選受保護的自動槽")
	check(_ticket(shell, SaveStore.Slot.EXPLORE).disabled, "沒有受保護的自動槽仍然不能手動寫入")
	_ticket(shell, AUTO).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "封存後清出欄位？", "提供封存，不是手動寫入")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "已封存", "結果")
	var kept: PackedStringArray = _kept_files()
	check(kept.size() >= 2, "原檔與備份都有副本：%s" % [kept])
	check("\n".join(kept).contains("auto.json.kept.") and "\n".join(kept).contains("auto.json.bak.kept."), "副本以原本的檔名開頭")
	_press(shell, "NoticeCloseButton")
	check(_text(shell, AUTO).begins_with("空白欄位"), "自動槽清出")
	check_eq(shell.context.service.autosave().status, SaveResult.Status.SAVED, "自動存檔恢復")


func test_loading_a_backup_also_warns_about_the_exploration_slot() -> void:
	var shell: AppShell = await _open("14-saves")
	# 探索槽是目前這一局，備份是另一局還沒簽約的進度。
	var other: GameSession = GameSession.new_game(ContentLoader.load_catalog().catalog, 7)
	_gallery.store.save(THREE, other)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	_write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	check(_gallery.store.load_slot(SaveStore.Slot.EXPLORE, ContentLoader.load_catalog().catalog).session != null, "探索槽裡有另一份進度")
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "讀取較舊的備份？", "先確認")
	var body: String = shell.screen.get_node("%NoticeBody").text
	check(body.contains("目前還沒存檔的進度會消失"), "說明目前的進度會消失")
	check(body.contains("「探索」欄位裡還有另一份進度"), "說明探索槽會被取代")


## 以下為 SAVE-002：讀取另一份進度前，說明自動欄位裡的哪一份進度會被取代。

func _catalog() -> Catalog:
	return ContentLoader.load_catalog().catalog


## 簽約並推進到指定週次的一局，存入指定的槽。
func _save_game(slot: SaveStore.Slot, seed_value: int, artist_id: String, week: int) -> void:
	var session: GameSession = GameSession.new_game(_catalog(), seed_value)
	Scout.sign(session, artist_id)
	while session.state.week < week:
		session.commit_week(session.state.plan)
		session.close_report()
	_gallery.store.save(slot, session)


func _all_files() -> Dictionary:
	var files: Dictionary = {}
	var directory: String = _gallery.store.path(THREE).get_base_dir()
	for file: String in DirAccess.get_files_at(directory):
		files[file] = FileAccess.get_file_as_bytes(directory.path_join(file))
	return files


func _body(shell: AppShell) -> String:
	return shell.screen.get_node("%NoticeBody").text


func test_loading_another_game_names_the_autosave_that_would_be_replaced() -> void:
	var shell: AppShell = await _open("14-saves")
	_save_game(THREE, 7, "yuan", 3)
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	var files: Dictionary = _all_files()
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "讀取這份存檔？", "先確認")
	check(_body(shell).contains("「自動」欄位裡是另一局遊戲"), "說明是另一局：%s" % _body(shell))
	check(_body(shell).contains("第 2 週") and _body(shell).contains("江沐禾"), "指出會失去哪一份進度")
	_press(shell, "NoticeCloseButton")
	check(shell.context.service.session == playing, "取消後目前遊戲不變")
	check(_all_files() == files, "取消後所有檔案不變")
	check_eq(shell.current_route(), Routes.SAVES, "取消後留在原畫面")
	_ticket(shell, THREE).pressed.emit()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "確認後讀取")
	check_eq(shell.context.service.session.state.artist.id, "yuan", "讀到選擇的那一局")
	check(_all_files() == files, "讀取本身不改動任何檔案")


func test_loading_with_an_empty_autosave_slot_does_not_mention_it() -> void:
	var shell: AppShell = await _open("14-saves")
	_gallery.store.delete(AUTO)
	_press(shell, "LoadTab")
	_ticket(shell, ONE).pressed.emit()
	check(not _body(shell).contains("「自動」"), "自動欄位是空的，不提醒：%s" % _body(shell))


func test_loading_a_later_point_of_the_autosaved_game_does_not_warn_about_it() -> void:
	var shell: AppShell = await _open("14-saves")
	var later: GameSession = _gallery.store.load_slot(AUTO, _catalog()).session
	later.commit_week(later.state.plan)
	later.close_report()
	_gallery.store.save(THREE, later)
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	check(not _body(shell).contains("「自動」"), "同一局較晚的進度不需要提醒：%s" % _body(shell))
	_press(shell, "NoticeCloseButton")
	_ticket(shell, AUTO).pressed.emit()
	check(not _body(shell).contains("「自動」"), "讀取自動欄位本身不需要提醒")


func test_loading_an_earlier_point_of_the_autosaved_game_warns_about_rolling_back() -> void:
	var shell: AppShell = await _open("14-saves")
	var earlier: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(AUTO))
	var later: GameSession = _gallery.store.load_slot(AUTO, _catalog()).session
	later.commit_week(later.state.plan)
	later.close_report()
	_gallery.store.save(AUTO, later)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE), FileAccess.WRITE)
	file.store_buffer(earlier)
	file.close()
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	check(_body(shell).contains("「自動」欄位裡的進度") and _body(shell).contains("第 3 週"), "指出較晚的進度：%s" % _body(shell))
	check(not _body(shell).contains("另一局遊戲"), "不說成另一局")


func test_loading_while_the_autosave_slot_is_protected_says_autosave_cannot_write() -> void:
	var shell: AppShell = await _open("14-saves")
	var protected_bytes: PackedByteArray = _write_rejected(AUTO, AUTO)
	_press(shell, "LoadTab")
	_ticket(shell, ONE).pressed.emit()
	check(_body(shell).contains("「自動」欄位目前受保護"), "說明自動存檔寫不進去：%s" % _body(shell))
	check(not _body(shell).contains("會被取代"), "受保護的檔案不會被取代")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.context.service.autosave().status, SaveResult.Status.PROTECTED, "自動存檔仍然被擋下")
	check(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)) == protected_bytes, "受保護的原檔不變")


func test_loading_a_backup_also_names_the_autosave_that_would_be_replaced() -> void:
	var shell: AppShell = await _open("14-saves")
	_save_game(THREE, 7, "yuan", 3)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	_write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "讀取較舊的備份？", "由玩家決定")
	check(_body(shell).contains("「自動」欄位裡是另一局遊戲"), "備份也經過相同的判斷：%s" % _body(shell))


func test_backup_of_the_protected_autosave_slot_is_not_explained_twice() -> void:
	var shell: AppShell = await _open("14-saves")
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(AUTO))
	_write_rejected(AUTO, AUTO)
	var file: FileAccess = FileAccess.open(_gallery.store.path(AUTO, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	_press(shell, "LoadTab")
	_ticket(shell, AUTO).pressed.emit()
	check(_body(shell).contains("讀取後這個欄位仍然受保護"), "已經說明這個欄位受保護")
	check(not _body(shell).contains("「自動」欄位目前受保護"), "不重複說明：%s" % _body(shell))


func test_backup_that_changed_after_the_confirmation_appeared_is_not_loaded() -> void:
	var shell: AppShell = await _open("14-saves")
	_save_game(THREE, 7, "yuan", 3)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	_write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	_ticket(shell, THREE).pressed.emit()
	file = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(_gallery.store.path(AUTO)))
	file.close()
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存檔已經改變", "不讀取玩家沒看過的備份")
	check(shell.context.service.session == playing, "目前遊戲不變")


func test_every_loss_is_explained_in_one_confirmation() -> void:
	var shell: AppShell = await _open("14-saves")
	# 探索欄位是目前這一局，要讀取的是另一局還沒簽約的進度。
	_gallery.store.save(THREE, GameSession.new_game(_catalog(), 7))
	_press(shell, "LoadTab")
	_ticket(shell, THREE).pressed.emit()
	var body: String = _body(shell)
	check(body.contains("目前還沒存檔的進度會消失"), "目前的進度")
	check(body.contains("「探索」欄位裡還有另一份進度"), "探索欄位")
	check(body.contains("「自動」欄位裡是另一局遊戲"), "自動欄位")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.current_route(), Routes.OFFICE, "一次確認就讀取")
	check(not shell.screen.modal.is_open(), "沒有第二個確認")


func test_save_that_changed_after_the_confirmation_appeared_is_not_loaded() -> void:
	var shell: AppShell = await _open("14-saves")
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	# 確認視窗開著的時候，這個欄位換成了另一份進度。
	_save_game(ONE, 7, "mu", 2)
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存檔已經改變", "不讀取玩家沒看過的進度")
	check(shell.context.service.session == playing, "目前遊戲不變")
	check_eq(shell.current_route(), Routes.SAVES, "留在原畫面")
	check(_text(shell, ONE).contains("江沐禾"), "畫面更新為現在的內容")


func test_save_that_became_unreadable_after_the_confirmation_appeared_keeps_the_game() -> void:
	var shell: AppShell = await _open("14-saves")
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	_ticket(shell, ONE).pressed.emit()
	_gallery.store.delete(ONE)
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "無法讀取", "說明讀不到")
	check(shell.context.service.session == playing, "目前遊戲不變")
	check_eq(shell.current_route(), Routes.SAVES, "留在原畫面")


## 以下為審查 ISSUE-001：確認之後只讀取一次，套用的就是比對過的那一份。

## 開啟確認視窗，並換上會記錄讀取的檔案操作。回傳它。
func _ask_to_load_with_picky_files(shell: AppShell, slot: SaveStore.Slot) -> PickyFiles:
	_press(shell, "LoadTab")
	_ticket(shell, slot).pressed.emit()
	var files: PickyFiles = PickyFiles.new()
	_gallery.store._files = files
	return files


func _encoded(session: GameSession) -> Dictionary:
	return SaveCodec.encode(session, 0, "")


func test_confirmed_load_reads_the_save_once_and_uses_what_it_compared() -> void:
	var shell: AppShell = await _open("14-saves")
	var shown: Dictionary = _encoded(_gallery.store.load_slot(ONE, _catalog()).session)
	var files: PickyFiles = _ask_to_load_with_picky_files(shell, ONE)
	_press(shell, "NoticeConfirmButton")
	check_eq(files.reads.count(SaveStore.FILE_NAMES[ONE]), 1, "確認之後目標存檔只讀取一次：%s" % [files.reads])
	check_eq(shell.current_route(), Routes.OFFICE, "讀取")
	check(_encoded(shell.context.service.session) == shown, "套用的就是玩家確認的內容")


func test_save_replaced_right_after_it_was_compared_is_never_applied() -> void:
	var shell: AppShell = await _open("14-saves")
	var shown: Dictionary = _encoded(_gallery.store.load_slot(ONE, _catalog()).session)
	_save_game(THREE, 7, "mu", 2)
	var other: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	var files: PickyFiles = _ask_to_load_with_picky_files(shell, ONE)
	# 比對用的那一次讀取之後，檔案立刻被換成另一局。
	files.replaced_after_read[SaveStore.FILE_NAMES[ONE]] = other
	_press(shell, "NoticeConfirmButton")
	check(shell.context.service.session != null and _encoded(shell.context.service.session) == shown, "套用的是比對過的那一份，不是之後換上的內容")
	check_eq(shell.context.service.session.state.artist.id, "yuan", "仍然是玩家確認的那一局")


func test_save_that_fails_right_after_it_was_compared_does_not_fail_silently() -> void:
	var shell: AppShell = await _open("14-saves")
	var shown: Dictionary = _encoded(_gallery.store.load_slot(ONE, _catalog()).session)
	var files: PickyFiles = _ask_to_load_with_picky_files(shell, ONE)
	files.unreadable_after_read.append(SaveStore.FILE_NAMES[ONE])
	_press(shell, "NoticeConfirmButton")
	# 只讀取一次時，比對過的那一份已經在手上，之後檔案出事也不影響。
	check_eq(shell.current_route(), Routes.OFFICE, "已經比對過的內容照常讀取，不會停在沒有任何提示的畫面")
	check(_encoded(shell.context.service.session) == shown, "套用的就是比對過的內容")


func test_confirmed_backup_load_reads_the_backup_once_and_uses_what_it_compared() -> void:
	var shell: AppShell = await _open("14-saves")
	_save_game(THREE, 7, "yuan", 3)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	var shown: Dictionary = _encoded(_gallery.store.load_slot(THREE, _catalog()).session)
	_write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	var files: PickyFiles = _ask_to_load_with_picky_files(shell, THREE)
	files.replaced_after_read[SaveStore.FILE_NAMES[THREE] + SaveStore.BACKUP] = FileAccess.get_file_as_bytes(_gallery.store.path(AUTO))
	_press(shell, "NoticeConfirmButton")
	check_eq(files.reads.count(SaveStore.FILE_NAMES[THREE] + SaveStore.BACKUP), 1, "確認之後備份只讀取一次：%s" % [files.reads])
	check_eq(shell.current_route(), Routes.OFFICE, "讀取")
	check(_encoded(shell.context.service.session) == shown, "套用的是比對過的備份，不是之後換上的內容")


func test_backup_that_became_unreadable_after_the_confirmation_appeared_keeps_the_game() -> void:
	var shell: AppShell = await _open("14-saves")
	_save_game(THREE, 7, "yuan", 3)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(_gallery.store.path(THREE))
	_write_rejected(THREE, ONE)
	var file: FileAccess = FileAccess.open(_gallery.store.path(THREE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(backup)
	file.close()
	var playing: GameSession = shell.context.service.session
	var files: PickyFiles = _ask_to_load_with_picky_files(shell, THREE)
	files.unreadable.append(SaveStore.FILE_NAMES[THREE] + SaveStore.BACKUP)
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "無法讀取", "說明讀不到")
	check(shell.context.service.session == playing, "目前遊戲不變")
	check_eq(shell.current_route(), Routes.SAVES, "留在原畫面")


func test_failed_confirmation_keeps_the_game_the_history_and_the_exploration_state() -> void:
	var shell: AppShell = await _open("14-saves")
	var service: GameService = shell.context.service
	var playing: GameSession = service.session
	var before: Dictionary = _encoded(playing)
	shell.context.history.add("", "讀檔失敗時這一句要留著")
	var screens: Array = shell._history.duplicate(true)
	var was_saved: bool = service.is_progress_saved()
	var files: Dictionary = _all_files()
	for failure: String in ["改變", "讀不到"]:
		var picky: PickyFiles = _ask_to_load_with_picky_files(shell, ONE)
		if failure == "改變":
			_save_game(ONE, 7, "mu", 2)
			files = _all_files()
		else:
			picky.unreadable.append(SaveStore.FILE_NAMES[ONE])
		_press(shell, "NoticeConfirmButton")
		check(service.session == playing, "%s：目前遊戲是同一個物件" % failure)
		check(_encoded(service.session) == before, "%s：目前遊戲的內容不變" % failure)
		check_eq(shell._history, screens, "%s：畫面歷史不變" % failure)
		check_eq(shell.context.history.lines.size(), 1, "%s：對話紀錄沒有被清掉" % failure)
		check_eq(service.is_progress_saved(), was_saved, "%s：探索欄位的狀態不變" % failure)
		check(service.is_exploring(), "%s：仍在探索" % failure)
		check_eq(shell.current_route(), Routes.SAVES, "%s：留在原畫面" % failure)
		check(_all_files() == files, "%s：沒有檔案被改動" % failure)
		_press(shell, "NoticeCloseButton")
		_gallery.store._files = SaveFiles.new()
		shell.screen.refresh()


func test_repeated_taps_load_once_and_ask_once() -> void:
	var shell: AppShell = await _open("14-saves")
	_press(shell, "LoadTab")
	_ticket(shell, ONE).pressed.emit()
	_ticket(shell, ONE).pressed.emit()
	check(shell.screen.modal.is_open(), "只有一個確認")
	var confirm: Button = shell.screen.get_node("%NoticeConfirmButton")
	confirm.pressed.emit()
	if is_instance_valid(confirm):
		confirm.pressed.emit()
	check_eq(shell.current_route(), Routes.OFFICE, "讀取一次")
	check_eq(shell.context.service.session.state.week, 3, "讀到的進度")
	check(not shell.screen.modal.is_open(), "沒有殘留的視窗")


func test_back_key_cancels_the_load_and_changes_nothing() -> void:
	var shell: AppShell = await _open("14-saves")
	_press(shell, "LoadTab")
	var playing: GameSession = shell.context.service.session
	var files: Dictionary = _all_files()
	_ticket(shell, ONE).pressed.emit()
	var back: InputEventAction = InputEventAction.new()
	back.action = "ui_cancel"
	back.pressed = true
	_viewport.push_input(back)
	await tree.process_frame
	check(not shell.screen.modal.is_open(), "返回鍵關閉確認")
	check(shell.context.service.session == playing, "目前遊戲不變")
	check(_all_files() == files, "所有檔案不變")
	check_eq(shell.current_route(), Routes.SAVES, "留在原畫面")


func test_deleting_needs_confirmation() -> void:
	var shell: AppShell = await _open("14-saves")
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


func test_new_game_warning_uses_the_interrupted_progress() -> void:
	var shell: AppShell = await _open("01-title")
	_gallery.arrange_interrupted_save(AUTO)
	_press(shell, "StartButton")
	check(shell.screen.get_node("%NoticeBody").text.contains("自動存檔裡有第 3 週的進度（中斷存檔恢復）"), "以中斷存檔的進度提醒")
	check(not shell.screen.get_node("%NoticeBody").text.contains("備份"), "不稱為備份")
	_press(shell, "NoticeCloseButton")
	_gallery.store.save(AUTO, shell.context.service.inspect(ONE).session)
	_gallery.arrange_backup_recovery(AUTO)
	_press(shell, "StartButton")
	check(shell.screen.get_node("%NoticeBody").text.contains("自動存檔裡有第 3 週的進度（從備份恢復）"), "標明來自備份")


func test_title_offers_loading_only_when_a_save_exists() -> void:
	var shell: AppShell = await _open("01-title")
	check(not shell.screen.get_node("%LoadButton").disabled, "有存檔")
	_gallery.clean()
	_gallery.show("01-title")
	check(shell.screen.get_node("%LoadButton").disabled, "沒有存檔")


## 主檔正常、備份是升級不了的舊版時，畫面看到的是一般的欄位，存檔也確實成功，那份備份原樣封存。
func test_slot_with_a_backup_that_cannot_be_upgraded_saves_as_shown() -> void:
	var shell: AppShell = await _open("14-saves")
	var body: Dictionary = SaveEnvelope.unpack(FileAccess.get_file_as_bytes("res://tests/fixtures/saves/schema_10_planning_mu.json"), 10).body
	body["cash"] = int(body["cash"]) + 1
	var illegal: PackedByteArray = SaveEnvelope.pack(10, body)
	var file: FileAccess = FileAccess.open(_gallery.store.path(ONE, SaveStore.BACKUP), FileAccess.WRITE)
	file.store_buffer(illegal)
	file.close()
	shell.screen.refresh()
	check_eq(_text(shell, ONE), "第 3 週 許知遠 68,000 元", "畫面顯示一般的欄位")
	_ticket(shell, ONE).pressed.emit()
	check_eq(shell.screen.get_node("%NoticeTitle").text, "覆蓋存檔？", "與一般欄位相同的確認")
	_press(shell, "NoticeConfirmButton")
	check_eq(shell.screen.get_node("%NoticeTitle").text, "存好了", "存檔成功")
	check_eq(_week(ONE), 1, "寫入檔案")
	var directory: String = _gallery.store.path(ONE).get_base_dir()
	var kept: Array = Array(_kept_files()).filter(func(name: String) -> bool: return name.begins_with(SaveStore.FILE_NAMES[ONE] + SaveStore.BACKUP + SaveStore.KEPT))
	check_eq(kept.map(func(name: String) -> bool: return FileAccess.get_file_as_bytes(directory.path_join(name)) == illegal), [true], "升級不了的備份原樣封存一份")
