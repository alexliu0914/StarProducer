extends SaveTestCase
## 一局的前提（frame）與每週查詢、結算、週報及簽約後的保存一起運作：
## 既有的進度一律使用自己的前提，目前的資料只決定新開始的遊戲。全部經由正式的介面驗證。

const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const FINISHED: GameState.Phase = GameState.Phase.FINISHED
const REPLACES: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.REPLACES

var _content: ContentLoader = ContentLoader.load_all()
var _results: Array[SaveResult] = []


class BreakableFiles extends SaveFiles:
	var is_broken: bool = false

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


## 指定前提的遊戲資料。
func _rules(cash: int, final_week: int, grace: int) -> Catalog:
	var content: Catalog = catalog(cash, final_week)
	content.debt_grace_weeks = grace
	return content


func _current(session: GameSession) -> PackedByteArray:
	return SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, SaveCodec.encode(session, 1000, "0.0.1"))


## 把內容放進存檔槽，在另一套資料下讀取。
func _loaded(bytes: PackedByteArray, content: Catalog, label: String) -> GameSession:
	write_bytes(store.path(ONE), bytes)
	var found: LoadResult = SaveStore.new(directory).load_slot(ONE, content)
	check_eq(found.status, LOADED, "%s：%s" % [label, "；".join(found.errors)])
	return found.session


## 一週的預告、結算、週報與關閉週報對結束及破產的判斷。任何一處不一致就記錄失敗。回傳這一週之後遊戲是否結束。
func _play_week_consistently(session: GameSession, label: String) -> bool:
	var plan: WeekPlan = session.current_plan()
	var week: int = session.state.week
	var rng_before: Dictionary = session.rng.to_save()
	var frame_before: GameFrame = session.state.frame
	var state_before: Variant = dump(session.state)
	var foreseen: WeekOutlook = session.outlook(plan)
	var previewed: WeekReport = session.preview(plan)
	check_eq(session.rng.to_save(), rng_before, "%s：預告不使用亂數" % label)
	check(dump(session.state) == state_before and session.state.frame == frame_before, "%s：預告不改變狀態與前提" % label)
	check_eq(session.commit_week(plan), GameSession.Outcome.OK, "%s：結算" % label)
	var settled: WeekOutlook = session.settled_outlook()
	check_eq([foreseen.is_final, foreseen.is_bankrupt, foreseen.debt_weeks], [settled.is_final, settled.is_bankrupt, settled.debt_weeks], "%s：預告與結算後的判斷相同" % label)
	check_eq([settled.is_bankrupt, settled.debt_weeks], [session.is_bankrupt(), session.state.debt_weeks], "%s：與正式狀態相同" % label)
	check(dump(previewed) == dump(session.report(week)), "%s：預覽與週報相同" % label)
	check(dump(foreseen.report) == dump(settled.report), "%s：預告與結算後的週報相同" % label)
	check_eq(session.close_report(), GameSession.Outcome.OK, "%s：關閉週報" % label)
	check_eq(session.state.phase == FINISHED, settled.is_final, "%s：關閉週報後是否結束與預告相同" % label)
	if not settled.is_final:
		check_eq(session.state.week, week + 1, "%s：進入下一週" % label)
	return settled.is_final


## 以固定行程（或全休息）玩到結束，回傳結束時的週次與是否破產。
func _finish_consistently(session: GameSession, label: String, is_resting: bool = false) -> Array:
	for round: int in GameFrame.MAX_WEEKS:
		if session.state.phase == FINISHED:
			break
		if session.state.phase == GameState.Phase.REPORT:
			session.close_report()
			continue
		if not is_resting:
			fill_week(session)
		if _play_week_consistently(session, "%s 第 %d 週" % [label, session.state.week]):
			break
	check_eq(session.state.phase, FINISHED, "%s：有結束" % label)
	return [session.state.week, session.is_bankrupt()]


func test_final_week_comes_from_the_game_not_the_current_data() -> void:
	var later_rules: Catalog = _rules(60000, 52, 1)
	var original: GameSession = session_at(4)
	for kind: String in ["第 10 版升級", "第 11 版"]:
		var bytes: PackedByteArray = older_bytes(original) if kind == "第 10 版升級" else _current(original)
		var session: GameSession = _loaded(bytes, later_rules, kind)
		if session == null:
			continue
		check_eq([session.state.frame.final_week, session.catalog.final_week], [4, 52], "%s：前提是 4 週，目前的資料是 52 週" % kind)
		fill_week(session)
		check(session.outlook(session.current_plan()).is_final, "%s：預告第 4 週是最後一週" % kind)
		check_eq(_finish_consistently(session, kind), [4, false], "%s：在第 4 週結束" % kind)
		var control: GameSession = _loaded(bytes, catalog(), kind + " 對照")
		_finish_consistently(control, kind + " 對照")
		check(dump(session.state) == dump(control.state), "%s：與資料沒有改變時的結果完全相同" % kind)
		check_eq(session.rng.to_save(), control.rng.to_save(), "%s：之後的亂數相同" % kind)


func test_debt_grace_comes_from_the_game_not_the_current_data() -> void:
	# 寬限 1 週的遊戲，目前的資料改為 2 週：第二個負債週仍然破產。
	var strict: GameSession = new_session(_rules(5000, 10, 1))
	rest_one_week(strict)
	check_eq([strict.state.debt_weeks, strict.is_bankrupt()], [1, false], "首次負債")
	var session: GameSession = _loaded(_current(strict), _rules(5000, 10, 2), "寬限 1 → 2")
	if session:
		check_eq([session.state.frame.debt_grace_weeks, session.catalog.debt_grace_weeks], [1, 2], "前提是 1 週，目前的資料是 2 週")
		check(session.outlook(session.current_plan()).is_bankrupt, "預告下一週破產")
		check_eq(_finish_consistently(session, "寬限 1 → 2", true), [2, true], "第 2 週破產")

	# 寬限 2 週的遊戲，目前的資料改為 0 週：第一、二個負債週都還沒破產，第三個才破產。
	var lenient: GameSession = new_session(_rules(5000, 10, 2))
	rest_one_week(lenient)
	session = _loaded(_current(lenient), _rules(5000, 10, 0), "寬限 2 → 0")
	if session:
		check_eq([session.state.frame.debt_grace_weeks, session.catalog.debt_grace_weeks], [2, 0], "前提是 2 週，目前的資料是 0 週")
		check_eq([session.state.debt_weeks, session.is_bankrupt()], [1, false], "負債 1 週，還沒破產")
		var next: WeekOutlook = session.outlook(session.current_plan())
		check_eq([next.debt_weeks, next.is_bankrupt, next.is_final], [2, false, false], "下一週仍在寬限內")
		check_eq(_finish_consistently(session, "寬限 2 → 0", true), [3, true], "第 3 週破產")


func test_a_new_game_takes_the_current_data() -> void:
	write_bytes(store.path(ONE), older_bytes(session_at(2)))
	var service: GameService = GameService.new(_rules(70000, 52, 2), store)
	check_eq(service.load_game(ONE).status, LOADED, "先讀取一份舊的進度")
	check(service.session.state.frame.equals(GameFrame.new(60000, 4, 1)), "舊進度保留自己的前提")
	service.start_new_game(7)
	check(service.session.state.frame.equals(GameFrame.new(70000, 52, 2)), "新遊戲使用目前的資料")
	check_eq(service.session.state.cash, 70000, "現金是新的開局金額")
	Scout.sign(service.session, "mu")
	rest_one_week(service.session)
	check_eq(service.session.state.week, 2, "新遊戲照常進行")
	check(not service.session.outlook(service.session.current_plan()).is_final, "第 2 週不是最後一週")


func test_every_kind_of_progress_reloads_with_its_own_frame() -> void:
	var games: Dictionary[String, GameSession] = {
		"進行中": session_at(2),
		"第四週": session_at(4),
		"正常結束": session_at(4),
		"首次負債": new_session(catalog(5000)),
		"提早破產": new_session(catalog(5000)),
	}
	fill_week(games["進行中"])
	finish(games["正常結束"])
	rest_one_week(games["首次負債"])
	finish(games["提早破產"])
	check_eq([games["正常結束"].state.week, games["正常結束"].is_bankrupt()], [4, false], "準備：正常結束")
	check_eq([games["首次負債"].state.debt_weeks, games["首次負債"].is_bankrupt()], [1, false], "準備：首次負債")
	check_eq([games["提早破產"].state.week, games["提早破產"].is_bankrupt()], [2, true], "準備：提早破產")
	# 三項前提全部不同的資料。
	var changed: Catalog = _rules(70000, 52, 0)
	for name: String in games:
		var bytes: PackedByteArray = _current(games[name])
		var session: GameSession = _loaded(bytes, changed, name)
		if session == null:
			continue
		check_same(session, games[name], "%s：讀回來的狀態相同" % name)
		check(session.state.frame.equals(games[name].state.frame), "%s：前提不變" % name)
		check_eq([session.is_bankrupt(), session.state.phase], [games[name].is_bankrupt(), games[name].state.phase], "%s：破產與階段的判斷不變" % name)
		check(_current(session) == bytes, "%s：再寫出來逐位元相同" % name)
		var control: GameSession = _loaded(bytes, catalog(games[name].state.frame.starting_cash), name + " 對照")
		check_eq(_finish_consistently(session, name), _finish_consistently(control, name + " 對照"), "%s：接著玩到結束的結果相同" % name)
		check(dump(session.state) == dump(control.state), "%s：結束時的狀態相同" % name)


func test_preview_and_audit_use_the_starting_cash_of_the_game() -> void:
	var poor: GameSession = new_session(catalog(5000))
	for slot: int in [0, 1, 2]:
		poor.set_slot(slot, "vocal")
	var expected: Variant = dump(poor.preview(poor.current_plan()))
	var expected_outlook: WeekOutlook = poor.outlook(poor.current_plan())
	var session: GameSession = _loaded(_current(poor), _rules(70000, 52, 2), "開局 5000，目前的資料 70000")
	if session == null:
		return
	check_eq([session.state.cash, session.state.frame.starting_cash], [5000, 5000], "現金與前提都是這一局的")
	check(dump(session.preview(session.current_plan())) == expected, "預覽與原本相同（現金不足的課仍然上不了）")
	var found: WeekOutlook = session.outlook(session.current_plan())
	check_eq([found.is_bankrupt, found.is_final, found.debt_weeks], [expected_outlook.is_bankrupt, expected_outlook.is_final, expected_outlook.debt_weeks], "預告相同")
	_play_week_consistently(session, "開局 5000")
	check_eq(_loaded(_current(session), _rules(70000, 52, 2), "結算後再讀取") != null, true, "帳本稽核仍以 5000 起算")
	# 帳本與前提對不上時仍然拒絕：把前提改成目前資料的金額。
	var body: Dictionary = SaveCodec.encode(session, 1000, "0.0.1")
	body["frame"]["starting_cash"] = 70000
	write_bytes(store.path(ONE), SaveEnvelope.pack(SaveMigrations.CURRENT_SCHEMA, body))
	check_eq(store.load_slot(ONE, _rules(70000, 52, 2)).status, LoadResult.Status.REJECTED, "前提被改成目前的金額時拒絕")


## 以下為簽約後的保存與第 10 版升級的整合。

func _service(files: SaveFiles = SaveFiles.new()) -> GameService:
	var service: GameService = GameService.new(catalog(), SaveStore.new(directory, files), _content.story)
	service.autosaved.connect(func(result: SaveResult) -> void: _results.append(result))
	return service


## 自動槽是第 10 版的存檔，讀取後的服務。
func _from_older(session: GameSession, files: SaveFiles = SaveFiles.new()) -> GameService:
	write_bytes(store.path(AUTO), older_bytes(session))
	var service: GameService = _service(files)
	check_eq(service.load_game(AUTO).status, LOADED, "讀取第 10 版")
	_results.clear()
	return service


func _files() -> PackedStringArray:
	return DirAccess.get_files_at(directory)


func _originals() -> Array:
	return Array(_files()).filter(func(file: String) -> bool: return file.contains(".v10."))


func _schema_in(slot: SaveStore.Slot = AUTO) -> int:
	return SaveEnvelope.unpack(read_bytes(store.path(slot)), 1000).schema


func test_browsing_a_schema_10_game_writes_nothing() -> void:
	var saved: GameSession = session_at(2)
	saved.set_slot(0, "shift")
	var original: PackedByteArray = older_bytes(saved)
	var service: GameService = _from_older(saved)
	var session: GameSession = service.session
	var rng_before: Dictionary = session.rng.to_save()
	var frame_before: GameFrame = session.state.frame
	var state_before: Variant = dump(session.state)
	# 所有唯讀的查詢與保存點。
	session.outlook(session.current_plan())
	session.preview(session.current_plan())
	session.current_plan()
	session.report(1)
	session.is_bankrupt()
	service.inspect(AUTO)
	service.autosave_risk(session)
	service.would_replace_exploration(session)
	service.is_progress_saved()
	service.is_progress_kept()
	service.flush_progress()
	service.flush_progress()
	check_eq(_results.size(), 0, "沒有觸發存檔")
	check_eq(_files(), PackedStringArray([SaveStore.FILE_NAMES[AUTO]]), "沒有多出任何檔案")
	check(read_bytes(store.path(AUTO)) == original, "原檔逐位元不變")
	check_eq(session.rng.to_save(), rng_before, "沒有使用亂數")
	check(session.state.frame == frame_before and dump(session.state) == state_before, "前提與狀態不變")
	check(service.is_progress_saved() and not service.has_unsaved_progress(), "畫面顯示已保存")


func test_changing_the_plan_upgrades_at_the_next_save_point() -> void:
	var saved: GameSession = session_at(2)
	var original: PackedByteArray = older_bytes(saved)
	var service: GameService = _from_older(saved)
	fill_week(service.session)
	check(read_bytes(store.path(AUTO)) == original, "排程時還沒有寫入")
	check(service.has_unsaved_progress(), "有尚未保存的草稿")
	service.flush_progress()
	check_eq(_results.map(func(result: SaveResult) -> SaveResult.Status: return result.status), [SAVED], "保存點寫入一次")
	check_eq(_schema_in(), SaveMigrations.CURRENT_SCHEMA, "寫成第 11 版")
	check_eq(_originals().size(), 1, "保留一份第 10 版原檔")
	if _originals().size() == 1:
		check(read_bytes(directory.path_join(_originals()[0])) == original, "原檔逐位元相同")
	var restarted: GameSession = SaveStore.new(directory).load_slot(AUTO, catalog()).session
	check_same(restarted, service.session, "重新啟動後的草稿相同")
	check(restarted != null and restarted.state.frame.equals(GameFrame.new(60000, 4, 1)), "前提是第 10 版的基準")
	check(service.is_progress_saved(), "已保存")
	# 之後的結算與關閉週報照常。
	service.session.commit_week(service.session.state.plan)
	service.session.close_report()
	check_eq(SaveStore.new(directory).load_slot(AUTO, catalog()).session.state.week, 3, "結算與關閉週報後的進度已寫入")
	check_eq(_originals().size(), 1, "原檔仍然只有一份")


func test_failed_upgrade_keeps_the_draft_pending_and_retries() -> void:
	var saved: GameSession = session_at(2)
	var original: PackedByteArray = older_bytes(saved)
	var files: BreakableFiles = BreakableFiles.new()
	var service: GameService = _from_older(saved, files)
	fill_week(service.session)
	files.is_broken = true
	service.flush_progress()
	check_eq(_results.size(), 1, "嘗試寫入一次")
	check(_results.size() == 1 and _results[0].status != SAVED, "回報失敗")
	check(read_bytes(store.path(AUTO)) == original, "第 10 版原檔逐位元不變")
	check(service.has_unsaved_progress() and not service.is_progress_saved(), "草稿仍然待保存，畫面不可顯示已保存")
	check_eq(SaveStore.new(directory).load_slot(AUTO, catalog()).session.current_plan().slots.size(), 0, "磁碟上仍是升級前的進度")
	# 失敗期間再排一格，下一個保存點要寫入最新的內容。
	service.session.set_slot(20, "vocal")
	service.flush_progress()
	check_eq(_results.size(), 2, "每個保存點都重試")
	check(read_bytes(store.path(AUTO)) == original, "仍然不變")
	files.is_broken = false
	service.flush_progress()
	check_eq(_results.size(), 3, "恢復後再試一次")
	check(_results.size() == 3 and _results[2].status == SAVED, "成功")
	check_eq(_schema_in(), SaveMigrations.CURRENT_SCHEMA, "寫成第 11 版")
	check_eq(_originals().map(func(file: String) -> bool: return read_bytes(directory.path_join(file)) == original), [true], "原檔保留一份，逐位元相同")
	check_same(SaveStore.new(directory).load_slot(AUTO, catalog()).session, service.session, "寫入的是最新的草稿")
	check(not service.has_unsaved_progress(), "已保存")
	service.flush_progress()
	check_eq(_results.size(), 3, "沒有新的變動時不再寫入")


func test_draft_risk_still_works_against_a_schema_10_save() -> void:
	var stored: GameSession = session_at(2)
	fill_week(stored)
	write_bytes(store.path(AUTO), older_bytes(stored))
	var service: GameService = _service()
	# 同一局、同一週，但草稿不同。
	var other_draft: GameSession = session_at(2)
	other_draft.set_slot(0, "vocal")
	var risk: GameService.AutosaveRisk = service.autosave_risk(other_draft)
	check_eq([risk.kind, risk.is_only_draft, risk.is_same_seed], [REPLACES, true, true], "只會失去草稿")
	# 草稿相同就沒有風險。
	var same_draft: GameSession = session_at(2)
	fill_week(same_draft)
	check_eq(service.autosave_risk(same_draft).kind, GameService.AutosaveRisk.Kind.NONE, "草稿相同")
	# 已經結算那一週的進度包含它。
	check_eq(service.autosave_risk(session_at(3)).kind, GameService.AutosaveRisk.Kind.NONE, "較晚的進度")
	# 種子與經過相同、前提不同：不同的一局，不是只差草稿。
	var other_frame: GameSession = session_at(2, _rules(60000, 52, 1))
	fill_week(other_frame)
	risk = service.autosave_risk(other_frame)
	check_eq([risk.kind, risk.is_only_draft, risk.is_same_seed], [REPLACES, false, true], "前提不同就是另一局")
	check_eq(_files(), PackedStringArray([SaveStore.FILE_NAMES[AUTO]]), "比較不寫入任何檔案")


func test_backup_source_is_tracked_across_the_upgrade() -> void:
	# 主檔受保護（已退役的版本），備份是第 10 版。
	var retired: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/saves/retired/schema_4.json")
	var saved: GameSession = session_at(2)
	var original: PackedByteArray = older_bytes(saved)
	write_bytes(store.path(ONE), retired)
	write_bytes(store.path(ONE, SaveStore.BACKUP), original)
	var service: GameService = _service()
	var shown: LoadResult = service.inspect_backup(ONE)
	check_eq(service.load_confirmed_backup(ONE, shown.session).outcome, GameService.ConfirmedLoad.Outcome.LOADED, "讀取備份")
	check(not service.is_progress_kept() and not service.has_unsaved_progress(), "備份不算保存在某個欄位，也還沒有變動")
	service.flush_progress()
	check_eq(_results.size(), 0, "沒有變動時不寫入，槽內完全不變")
	check(read_bytes(store.path(ONE)) == retired and read_bytes(store.path(ONE, SaveStore.BACKUP)) == original, "受保護的槽不變")
	check_eq(service.save_game(ONE).status, SaveResult.Status.PROTECTED, "主檔受保護時不可寫入這個槽")
	# 玩家封存那個槽：這一局唯一的一份離開了，下一個保存點要補存。
	check_eq(service.archive_save(ONE).outcome, SaveStore.ArchiveResult.Outcome.CLEARED, "封存")
	var kept: Array = Array(_files()).filter(func(file: String) -> bool: return file.contains(SaveStore.BACKUP + SaveStore.KEPT))
	check_eq(kept.map(func(file: String) -> bool: return read_bytes(directory.path_join(file)) == original), [true], "第 10 版備份原樣封存")
	check(service.has_unsaved_progress(), "需要補存")
	service.flush_progress()
	check_eq(_results.map(func(result: SaveResult) -> SaveResult.Status: return result.status), [SAVED], "補存到自動槽")
	check_eq(_schema_in(AUTO), SaveMigrations.CURRENT_SCHEMA, "以第 11 版寫入")
	check_same(SaveStore.new(directory).load_slot(AUTO, catalog()).session, service.session, "內容相同")
	check(service.is_progress_saved(), "已保存")
