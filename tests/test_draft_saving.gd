extends SaveTestCase
## 簽約之後的保存與中斷恢復：排程草稿、簽約後的劇情、寫入失敗後補存，以及同一週不同草稿的提醒。

const REPLACES: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.REPLACES
const NONE: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.NONE

var _content: ContentLoader = ContentLoader.load_all()
var _results: Array[SaveResult] = []


class BreakableFiles extends SaveFiles:
	var is_broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


func _service() -> GameService:
	var service: GameService = GameService.new(catalog(), store, _content.story)
	service.autosaved.connect(func(result: SaveResult) -> void: _results.append(result))
	return service


## 剛簽約，已經寫入自動槽。
func _signed() -> GameService:
	var service: GameService = _service()
	service.start_new_game(42)
	Scout.sign(service.session, "mu", 60)
	_results.clear()
	return service


## 只留下磁碟上的檔案，等同重新啟動。
func _restarted() -> GameSession:
	return SaveStore.new(directory).load_slot(AUTO, catalog()).session


func test_a_draft_survives_leaving_the_game() -> void:
	var service: GameService = _signed()
	fill_week(service.session)
	check_eq(_results.size(), 0, "排程時不逐格寫入")
	check(service.has_unsaved_progress() and not service.is_progress_saved(), "還沒保存")
	service.flush_progress()
	check_eq(_results.map(func(result: SaveResult) -> SaveResult.Status: return result.status), [SaveResult.Status.SAVED], "寫入一次")
	check(not service.has_unsaved_progress() and service.is_progress_saved(), "已保存")
	check_same(_restarted(), service.session, "重新啟動後的草稿相同")
	service.flush_progress()
	check_eq(_results.size(), 1, "沒有新的變動時不重複寫入")


## 排入的順序不同但內容相同，不算變動。改回原本的樣子也不算。
func test_only_the_content_of_the_draft_counts() -> void:
	var service: GameService = _signed()
	service.session.set_slot(0, "shift")
	service.session.set_slot(5, "vocal")
	service.flush_progress()
	for slot: int in [0, 5]:
		service.session.set_slot(slot, "rest")
	check(service.has_unsaved_progress(), "清空之後不同")
	service.session.set_slot(5, "vocal")
	service.session.set_slot(0, "shift")
	check(not service.has_unsaved_progress(), "以另一種順序排回相同的內容")
	service.session.set_slot(5, "drama")
	check(service.has_unsaved_progress(), "只有一格的活動不同")


func test_story_after_signing_is_saved_and_can_continue() -> void:
	var service: GameService = _signed()
	var story: Story = _content.story
	var player: StoryPlayer = StoryPlayer.new(service.session, story.scene_for(service.session, "mu", Story.SIGNED).id)
	check(service.has_unsaved_progress(), "讀過的句子還沒寫入")
	service.flush_progress()
	var loaded: GameSession = _restarted()
	check_same(loaded, service.session, "看到一半的進度")
	check(loaded.is_signed("mu") and story.can_replay_signing(loaded), "已簽約，而且可以重看")
	while player.step:
		player.advance()
	service.flush_progress()
	check(not story.can_replay_signing(_restarted()), "看完之後不再提供")


## 讀檔之後還沒有任何變動，就不可寫入，否則會無故取代自動槽裡的另一局。
func test_loading_without_playing_never_writes() -> void:
	store.save(AUTO, session_at(3))
	store.save(ONE, new_session(catalog(), "yuan"))
	var formal: PackedByteArray = read_bytes(store.path(AUTO))
	var service: GameService = _service()
	service.load_game(ONE)
	service.flush_progress()
	check_eq([_results.size(), read_bytes(store.path(AUTO)) == formal], [0, true], "自動槽的另一局不變")
	check(service.is_progress_kept() and not service.is_progress_saved(), "手動欄位裡有相同的一份，但自動槽不是這一局")
	service.session.set_slot(0, "shift")
	service.flush_progress()
	check_same(_restarted(), service.session, "有變動之後才寫入")
	var resumed: GameService = _service()
	resumed.load_game(AUTO)
	check(resumed.is_progress_saved(), "由自動槽讀回時就是這一局")
	resumed.delete_save(AUTO)
	check(not resumed.is_progress_saved() and not resumed.is_progress_kept(), "刪除後不可再說已保存")


## 任何一個保存點失敗，下一個保存點都會補上，而且上一份進度仍然可以讀取。
func test_a_failed_save_is_retried_at_the_next_point() -> void:
	for stage: String in ["草稿", "結算", "關閉週報", "跨到下一週並結算"]:
		tear_down()
		var files: BreakableFiles = BreakableFiles.new()
		store = SaveStore.new(directory, files)
		var service: GameService = _signed()
		var last: Dictionary = dump_session(service.session)
		files.is_broken = true
		fill_week(service.session)
		service.flush_progress()
		if stage != "草稿":
			service.session.commit_week(service.session.current_plan())
		if stage in ["關閉週報", "跨到下一週並結算"]:
			service.session.close_report()
		if stage == "跨到下一週並結算":
			service.session.commit_week(service.session.current_plan())
		check(not _results.is_empty() and _results.all(func(result: SaveResult) -> bool: return result.status == SaveResult.Status.IO_ERROR), "%s：都沒有寫入" % stage)
		check(service.has_unsaved_progress() and not service.is_progress_saved(), "%s：不可說已保存" % stage)
		check(dump_session(_restarted()) == last, "%s：上一份進度仍然可以讀取" % stage)
		files.is_broken = false
		service.flush_progress()
		check_eq(_results[-1].status, SaveResult.Status.SAVED, "%s：下一個保存點補存" % stage)
		check_same(_restarted(), service.session, "%s：補存之後相同" % stage)
		check(service.is_progress_saved(), "%s：已保存" % stage)


## 草稿已經保存，只有結算那一次寫入失敗。兩者的行程相同，但結算還沒保存，不可漏掉。
func test_a_settlement_that_failed_after_a_saved_draft_is_retried() -> void:
	var files: BreakableFiles = BreakableFiles.new()
	store = SaveStore.new(directory, files)
	var service: GameService = _signed()
	fill_week(service.session)
	service.flush_progress()
	check(service.is_progress_saved(), "草稿已保存")
	files.is_broken = true
	service.session.commit_week(service.session.current_plan())
	files.is_broken = false
	check(service.has_unsaved_progress() and not service.is_progress_saved(), "結算還沒保存")
	service.flush_progress()
	check_eq(_restarted().state.phase, GameState.Phase.REPORT, "補存的是週報")
	check_same(_restarted(), service.session, "補存之後相同")


## 週初保存成功之後，整週的寫入都失敗。下一週的空行程與這一週的空行程看起來一樣，不可誤判為已保存。
func test_an_empty_draft_next_week_is_not_mistaken_for_the_saved_one() -> void:
	var files: BreakableFiles = BreakableFiles.new()
	store = SaveStore.new(directory, files)
	var service: GameService = _signed()
	files.is_broken = true
	service.session.commit_week(service.session.current_plan())
	service.session.close_report()
	files.is_broken = false
	check(service.has_unsaved_progress(), "第 2 週還沒保存")
	service.flush_progress()
	check_eq(_restarted().state.week, 2, "補存的是第 2 週")


## 結算後在任何一步中斷，重新啟動只會是「還沒結算」或「週報」，再玩下去也不會重複扣款或成長。
func test_every_interruption_leaves_one_of_two_states() -> void:
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.CRASH, FaultyFiles.Mode.TORN_CRASH]:
		var interrupted: int = 0
		for fail_at: int in range(1, 30):
			tear_down()
			store = SaveStore.new(directory)
			var service: GameService = _signed()
			fill_week(service.session)
			service.flush_progress()
			var draft: Dictionary = dump_session(service.session)
			var files: FaultyFiles = FaultyFiles.new(mode, fail_at)
			store = SaveStore.new(directory, files)
			var playing: GameService = _service()
			# 讀檔也會用到檔案，因此以讀回的內容在另一個服務中結算。
			files.fail_at = 1 << 30
			playing.load_game(AUTO)
			files.fail_at = files.operations + fail_at
			playing.session.commit_week(playing.session.current_plan())
			var settled: Dictionary = dump_session(playing.session)
			var loaded: GameSession = _restarted()
			var found: Dictionary = dump_session(loaded)
			check(found == draft or found == settled, "第 %d 步中斷：不是兩者之一" % fail_at)
			if found == draft:
				loaded.commit_week(loaded.current_plan())
			check_eq(loaded.commit_week(loaded.state.plan), GameSession.Outcome.WRONG_PHASE, "不能再結算一次")
			check(dump_session(loaded) == settled, "第 %d 步中斷：接著玩的結果相同，沒有重複扣款或成長" % fail_at)
			if not files.was_triggered():
				break
			interrupted += 1
		check(interrupted > 3 and interrupted < 29, "模式 %d 的每一步都中斷過：%d 步" % [mode, interrupted])


func _draft(week: int, slots: Dictionary) -> GameSession:
	var session: GameSession = session_at(week)
	for slot: int in slots:
		session.set_slot(slot, slots[slot])
	return session


func test_another_draft_of_the_same_week_is_pointed_out() -> void:
	store.save(AUTO, _draft(2, {0: "shift", 1: "vocal"}))
	var risk: GameService.AutosaveRisk = _service().autosave_risk(_draft(2, {0: "drama"}))
	check_eq([risk.kind, risk.is_only_draft, risk.is_same_seed], [REPLACES, true, true], "只差排到一半的行程")
	check(risk.stored != null, "指出會被取代的進度")
	check_eq(_service().autosave_risk(_draft(2, {})).kind, REPLACES, "讀取的是空白行程，自動槽裡排好的會不見")
	check_eq(_service().autosave_risk(_draft(2, {1: "vocal", 0: "shift"})).kind, NONE, "內容相同，排入的順序不同")
	check_eq(_service().autosave_risk(_draft(3, {})).kind, NONE, "同一局較晚的週次")
	var settled: GameSession = _draft(2, {0: "drama"})
	settled.commit_week(settled.current_plan())
	check_eq(_service().autosave_risk(settled).kind, NONE, "這一週已經結算，草稿不再有用")
	var earlier: GameService.AutosaveRisk = _service().autosave_risk(_draft(1, {}))
	check_eq([earlier.kind, earlier.is_only_draft], [REPLACES, false], "較早的週次是另一種提醒")


## 帳本在關閉週報時不會多出一頁，因此上一週的週報看起來已經包含全部經過，但沒有下一週排好的行程。
func test_the_report_before_the_draft_also_loses_it() -> void:
	store.save(AUTO, _draft(2, {0: "shift", 1: "vocal"}))
	var report: GameSession = session_at(1)
	fill_week(report)
	report.commit_week(report.current_plan())
	check_eq(report.state.phase, GameState.Phase.REPORT, "停在第 1 週的週報")
	var risk: GameService.AutosaveRisk = _service().autosave_risk(report)
	check_eq([risk.kind, risk.is_only_draft], [REPLACES, true], "關閉週報之後就會被空白行程取代")
	store.delete(AUTO)
	store.save(AUTO, _draft(2, {}))
	check_eq(_service().autosave_risk(report).kind, NONE, "第 2 週還沒排任何活動")


## 讀取受保護欄位的備份再封存那個欄位之後，這一局只剩記憶體裡的一份。欄位已經清空，下一個保存點要寫入。
func test_archiving_the_only_copy_makes_the_game_unsaved() -> void:
	store.save(AUTO, session_at(2, catalog(70000)))
	var newer: PackedByteArray = read_bytes(store.path(AUTO))
	store.delete(AUTO)
	store.save(AUTO, session_at(2))
	write_bytes(store.path(AUTO, SaveStore.BACKUP), read_bytes(store.path(AUTO)))
	write_bytes(store.path(AUTO), newer)
	var service: GameService = _service()
	check_eq(service.load_confirmed_backup(AUTO, service.inspect_backup(AUTO).session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取備份")
	check(not service.has_unsaved_progress(), "備份還在")
	check_eq(service.archive_save(AUTO).outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "封存")
	check(service.has_unsaved_progress(), "已經沒有可以讀取的一份")
	service.flush_progress()
	check_same(_restarted(), service.session, "下一個保存點寫入清空的欄位")
	check(not service.has_unsaved_progress(), "寫入之後就不再重複")
	service.delete_save(AUTO)
	service.flush_progress()
	check(_restarted() == null, "玩家自己刪除的存檔不會被寫回來")


## 主檔由不相容的資料寫成，因此受保護。備份仍然可以讀取。
func _protect(slot: SaveStore.Slot, backup: GameSession, incompatible: GameSession = session_at(1, catalog(70000))) -> void:
	store.save(slot, incompatible)
	var newer: PackedByteArray = read_bytes(store.path(slot))
	store.delete(slot)
	store.save(slot, backup)
	write_bytes(store.path(slot, SaveStore.BACKUP), read_bytes(store.path(slot)))
	write_bytes(store.path(slot), newer)


## 手動欄位的備份也一樣。之後再封存其他欄位，不可讓這件事被忘記。
func test_the_only_copy_can_come_from_any_slot() -> void:
	for source: SaveStore.Slot in [AUTO, ONE]:
		tear_down()
		_protect(source, _draft(2, {0: "shift"}))
		_protect(TWO, _draft(2, {0: "drama"}))
		var service: GameService = _service()
		service.load_confirmed_backup(source, service.inspect_backup(source).session)
		service.archive_save(TWO)
		check(not service.has_unsaved_progress(), "欄位 %d：備份還在" % source)
		_protect(TWO, _draft(2, {0: "drama"}))
		service.archive_save(source)
		check(service.has_unsaved_progress(), "欄位 %d：已經沒有可以讀取的一份" % source)
		service.archive_save(TWO)
		check(service.has_unsaved_progress(), "欄位 %d：封存其他欄位之後仍然要寫入" % source)
		service.flush_progress()
		check_same(_restarted(), service.session, "欄位 %d：寫入自動槽" % source)


## 清除時先移除備份，主檔移除不了就停下。備份已經不在，不能等到全部清除才算。
## 封存沒有完成時欄位完全不變，備份仍然讀得到，不必補存。
func test_a_partly_cleared_slot_no_longer_holds_the_copy() -> void:
	for is_kept: bool in [true, false]:
		tear_down()
		var files: PickyFiles = PickyFiles.new()
		store = SaveStore.new(directory, files)
		_protect(ONE, _draft(2, {0: "shift"}))
		var service: GameService = _service()
		service.load_confirmed_backup(ONE, service.inspect_backup(ONE).session)
		var main: String = store.path(ONE).get_file()
		(files.unremovable if is_kept else files.unreadable).append(main)
		var expected: SaveStore.ArchiveResult.Outcome = SaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED if is_kept else SaveStore.ArchiveResult.Outcome.NOT_KEPT
		check_eq(service.archive_save(ONE).outcome, expected, "封存的結果")
		check_eq(_is_readable(service.session), not is_kept, "備份是否還在")
		check_eq(service.has_unsaved_progress(), is_kept, "備份不在了才需要補存")
		service.flush_progress()
		check(_is_readable(service.session), "保存點之後一定讀得到")


## 沒有套用的備份和目前這一局無關，封存那個欄位不必補存。
func test_a_backup_that_was_not_loaded_does_not_count() -> void:
	store.save(AUTO, _draft(2, {0: "vocal"}))
	store.save(ONE, _draft(2, {0: "shift"}))
	_protect(TWO, _draft(2, {0: "drama"}))
	var service: GameService = _service()
	service.load_game(ONE)
	check_eq(service.load_confirmed_backup(TWO, _draft(2, {})).outcome, GameService.ConfirmedLoad.Outcome.CHANGED, "不是玩家看到的那一份")
	service.archive_save(TWO)
	check(not service.has_unsaved_progress() and service.is_progress_kept(), "讀取的欄位還在")


func _is_readable(session: GameSession) -> bool:
	for slot: SaveStore.Slot in [AUTO, ONE, TWO]:
		for found: LoadResult in [store.load_slot(slot, session.catalog), store.load_backup(slot, session.catalog)]:
			if found.session and GameService.is_same_save(found.session, session):
				return true
	return false


## 任意順序的讀取、修改、覆蓋、封存與刪除之後，只要遊戲認為不必保存，就一定有一個欄位讀得到這一份。
## 玩家自己刪除的除外。
func test_nothing_is_forgotten_in_any_order() -> void:
	var lost: int = 0
	var drafts: Array = ["shift", "vocal", "drama"].map(func(activity: String) -> GameSession: return _draft(1, {0: activity}))
	var incompatible: GameSession = session_at(1, catalog(70000))
	var content: Catalog = catalog()
	for sample: int in 300:
		tear_down()
		var rng: SeededRng = SeededRng.new(sample)
		var pick: Callable = func(options: Array) -> Variant: return options[rng.roll(0, options.size() - 1)]
		for slot: SaveStore.Slot in [AUTO, ONE, TWO]:
			match rng.roll(0, 3):
				1:
					store.save(slot, pick.call(drafts))
				2, 3:
					_protect(slot, pick.call(drafts), incompatible)
		var service: GameService = GameService.new(content, store, _content.story)
		var is_deleted: bool = false
		var steps: PackedStringArray = []
		for step: int in 12:
			var slot: SaveStore.Slot = pick.call([AUTO, ONE, TWO])
			var action: String = pick.call(["load", "backup", "backup", "edit", "edit", "save", "save", "archive", "archive", "delete", "flush"])
			steps.append("%s %d" % [action, slot])
			match action:
				"load":
					if service.load_game(slot).session:
						is_deleted = false
				"backup":
					var backup: GameSession = service.inspect_backup(slot).session
					if backup:
						service.load_confirmed_backup(slot, backup)
						is_deleted = false
				"edit":
					if service.session:
						service.session.set_slot(0, pick.call(["shift", "vocal", "drama"]))
				"save":
					if slot != AUTO:
						service.save_game(slot)
				"archive":
					service.archive_save(slot)
				"delete":
					service.delete_save(slot)
					is_deleted = true
				"flush":
					service.flush_progress()
			if service.session == null or is_deleted:
				continue
			if service.has_unsaved_progress():
				lost += 1
			else:
				check(_is_readable(service.session), "種子 %d：沒有任何欄位讀得到，卻認為不必保存。%s" % [sample, "、".join(steps)])
	check(lost > 100, "有測到需要保存的情況：%d 次" % lost)


## 封存與這一局無關的欄位，不影響這一局，也不可因此寫入自動槽取代另一局。
func test_archiving_another_slot_changes_nothing() -> void:
	store.save(TWO, session_at(2, catalog(70000)))
	var newer: PackedByteArray = read_bytes(store.path(TWO))
	store.delete(TWO)
	write_bytes(store.path(TWO), newer)
	store.save(AUTO, _draft(3, {0: "drama"}))
	store.save(ONE, _draft(2, {0: "shift"}))
	var automatic: PackedByteArray = read_bytes(store.path(AUTO))
	var service: GameService = _service()
	service.load_game(ONE)
	check_eq(service.archive_save(TWO).outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "封存")
	check(not service.has_unsaved_progress() and service.is_progress_kept(), "讀取的欄位還在")
	service.flush_progress()
	check(read_bytes(store.path(AUTO)) == automatic, "自動槽裡的另一局不變")


## 讀取手動欄位、修改、覆蓋同一個欄位，再改回來：欄位裡的已經是另一份行程。
func test_overwriting_the_loaded_slot_is_noticed() -> void:
	store.save(ONE, _draft(2, {0: "shift"}))
	var service: GameService = _service()
	service.load_game(ONE)
	service.session.set_slot(0, "vocal")
	service.save_game(ONE)
	service.session.set_slot(0, "shift")
	check(not service.is_progress_kept(), "欄位裡是練唱，不是打工")
	check(service.has_unsaved_progress(), "打工的這一份已經不在任何欄位")
	service.flush_progress()
	check_same(_restarted(), service.session, "下一個保存點寫入自動槽")


func test_an_empty_draft_is_nothing_to_lose() -> void:
	store.save(AUTO, _draft(2, {}))
	check_eq(_service().autosave_risk(_draft(2, {0: "drama"})).kind, NONE, "自動槽還沒排任何活動")
