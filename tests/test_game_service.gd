extends SaveTestCase
## 畫面使用的入口：開局、存讀檔與自動存檔。

var _autosaves: Array[SaveResult] = []


func _service(content: Catalog = catalog()) -> GameService:
	var service: GameService = GameService.new(content, store)
	service.autosaved.connect(func(result: SaveResult) -> void: _autosaves.append(result))
	return service


func _autosaved_session(content: Catalog = catalog()) -> GameSession:
	return store.load_slot(AUTO, content).session


func test_autosaves_after_each_milestone_only() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	check_eq(_autosaves.size(), 0, "開局尚未簽約不存檔")
	Scout.sign(service.session, "nobody")
	check_eq(_autosaves.size(), 0, "簽約失敗不存檔")
	Scout.sign(service.session, "mu")
	check_eq(_autosaves.size(), 1, "簽約後")
	check_same(_autosaved_session(), service.session, "簽約後")

	fill_week(service.session)
	service.session.preview(service.session.state.plan)
	service.session.report(1)
	check_eq(_autosaves.size(), 1, "排程與預覽不存檔")
	service.session.commit_week(service.session.state.plan)
	check_eq(_autosaves.size(), 2, "結算後")
	check_same(_autosaved_session(), service.session, "結算後")
	service.session.commit_week(service.session.state.plan)
	check_eq(_autosaves.size(), 2, "重複提交不存檔")
	service.session.close_report()
	check_eq(_autosaves.size(), 3, "進入下一週後")
	check_same(_autosaved_session(), service.session, "進入下一週後")

	finish(service.session)
	check_same(_autosaved_session(), service.session, "結束後")
	check_eq(_autosaved_session().state.phase, GameState.Phase.FINISHED, "結束後的階段")
	for result: SaveResult in _autosaves:
		check_eq(result.status, SaveResult.Status.SAVED, result.detail)
	check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.EMPTY, "自動存檔不動手動槽")


func test_loading_replaces_the_game_only_on_success() -> void:
	var service: GameService = _service()
	check_eq(service.save_game(ONE).status, SaveResult.Status.NO_GAME, "沒有遊戲可存")
	service.start_new_game(42)
	Scout.sign(service.session, "mu")
	service.save_game(ONE)
	fill_week(service.session)
	var playing: GameSession = service.session
	var before: Dictionary = dump_session(playing)

	check_eq(service.load_game(TWO).status, LoadResult.Status.EMPTY, "空槽")
	write_text(store.path(TWO), "broken")
	write_text(store.path(TWO, SaveStore.BACKUP), "broken")
	check_eq(service.load_game(TWO).status, LoadResult.Status.DAMAGED, "兩份都損壞")
	write_text(store.path(TWO), "{\"schema\":%d," % (SaveMigrations.CURRENT_SCHEMA + 1))
	check_eq(service.load_game(TWO).status, LoadResult.Status.NEWER_SCHEMA, "新版存檔")
	service.inspect(ONE)
	check(service.session == playing, "失敗或查看時保留目前遊戲")
	check_eq(dump_session(service.session), before, "目前遊戲內容不變")

	check_eq(service.load_game(ONE).status, LOADED, "讀檔")
	check(service.session != playing, "成功後換成讀出的遊戲")
	check(service.session.state.plan.slots.is_empty(), "回到存檔當時的排程")


func test_loading_never_settles_or_autosaves() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	Scout.sign(service.session, "mu")
	fill_week(service.session)
	service.session.commit_week(service.session.state.plan)
	service.save_game(ONE)
	var expected: Dictionary = dump_session(service.session)
	var count: int = _autosaves.size()
	for attempt: int in 3:
		service.load_game(ONE)
		check_eq(dump_session(service.session), expected, "第 %d 次讀檔" % attempt)
	check_eq(_autosaves.size(), count, "讀檔不觸發自動存檔")
	check_eq(service.session.commit_week(service.session.state.plan), GameSession.Outcome.WRONG_PHASE, "讀檔後不可再次結算同一週")
	check_eq(service.session.state.cash, 61000, "收入與租金只計一次")


func test_replaced_game_no_longer_autosaves() -> void:
	var service: GameService = _service()
	service.start_new_game(1)
	var old: GameSession = service.session
	service.start_new_game(2)
	Scout.sign(old, "yuan")
	check_eq(_autosaves.size(), 0, "舊遊戲不再觸發")
	Scout.sign(service.session, "mu")
	service.save_game(ONE)
	service.load_game(ONE)
	var count: int = _autosaves.size()
	service.session.commit_week(service.session.state.plan)
	check_eq(_autosaves.size(), count + 1, "讀出的遊戲會觸發一次")


func test_failed_autosave_is_reported_and_does_not_stop_the_game() -> void:
	store = SaveStore.new(directory, FaultyFiles.new(FaultyFiles.Mode.CRASH, 1))
	var service: GameService = _service()
	service.start_new_game(42)
	check_eq(Scout.sign(service.session, "mu"), GameSession.Outcome.OK, "遊戲照常進行")
	check_eq(_autosaves.size(), 1, "通知畫面")
	check_eq(_autosaves[0].status, SaveResult.Status.IO_ERROR, "回報失敗")


## 每一步都存檔、重建所有物件再讀回，結果必須與不中斷的遊玩相同。
func test_four_weeks_with_restarts_match_an_unbroken_game() -> void:
	for artist_id: String in ["mu", "yuan"]:
		var unbroken: GameSession = new_session(catalog(), artist_id)
		var service: GameService = _service()
		service.start_new_game(42)
		Scout.sign(service.session, artist_id)
		while unbroken.state.phase != GameState.Phase.FINISHED:
			for session: GameSession in [unbroken, service.session]:
				fill_week(session)
			service.save_game(TWO)
			service = _restart(TWO)
			unbroken.commit_week(unbroken.state.plan)
			service.session.commit_week(service.session.state.plan)
			service = _restart(AUTO)
			unbroken.close_report()
			service.session.close_report()
			service = _restart(AUTO)
			check_same(service.session, unbroken, "%s 第 %d 週" % [artist_id, unbroken.state.week])
		check_eq(service.session.state.cash, 64000, "%s 最終現金" % artist_id)
		check_eq(service.session.rng.roll(0, 1000000), unbroken.rng.roll(0, 1000000), "後續亂數")


## 模擬重新啟動：只留下磁碟上的檔案。
func _restart(slot: SaveStore.Slot) -> GameService:
	store = SaveStore.new(directory)
	var service: GameService = _service()
	check_eq(service.load_game(slot).status, LOADED, "重新啟動後讀檔")
	return service
