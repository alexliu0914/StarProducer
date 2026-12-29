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
	Scout.sign(service.session, "mu", 70)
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
		Baseline.apply(service.session)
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


func _play(service: GameService, artist_id: String, action: String, picks: Array = []) -> void:
	Scout.play(Stories.classic(), service.session, artist_id, action, picks)


## 探索的每個進展都寫入探索槽，正式自動存檔完全不受影響。
func test_exploration_is_saved_without_touching_the_formal_autosave() -> void:
	store.save(AUTO, session_at(3))
	var formal: PackedByteArray = read_bytes(store.path(AUTO))
	var service: GameService = _service()
	service.start_new_game(42)
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "還沒有進展時不寫入")
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "yuan", action)
		service.flush_exploration()
		check(service.is_exploration_saved(), "%s 後已保存" % action)
		check_same(store.load_slot(EXPLORE, catalog()).session, service.session, "%s 後" % action)
	check_eq(read_bytes(store.path(AUTO)), formal, "上一局的自動存檔不變")
	check(not FileAccess.file_exists(store.path(AUTO, SaveStore.BACKUP)), "也沒有把它擠成備份")


## 選擇的當下就存檔，程式突然關閉也不會遺失。
func test_a_choice_is_saved_immediately() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	_play(service, "mu", Story.MEET)
	var story: Story = Stories.classic()
	var player: StoryPlayer = StoryPlayer.new(story, service.session, story.scene_for(service.session, "mu", Story.TALK))
	player.skip()
	player.choose("crowd")
	var stored: GameSession = store.load_slot(EXPLORE, catalog()).session
	check_eq(stored.state.story.choices.get("mu_talk_ask", ""), "crowd", "選擇已寫入")
	check(stored.knows("mu", CandidateState.Mark.MET), "先前的進度也在")


## 自動存檔的當下就要包含整步的結果。程式在之後任何一刻被關閉，都不會只存到一半。
func test_every_exploration_autosave_is_complete() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Stories.MEETINGS))
	var nodes: Array = data["scenes"][0]["nodes"]
	nodes[0]["effects"] = [{"type": "learn", "artist": "mu", "fact": "cafe_job"}]
	nodes[1]["when"] = [{"type": "visits", "artist": "mu", "at_least": 2}]
	var service: GameService = _service()
	service.start_new_game(42)
	var player: StoryPlayer = StoryPlayer.new(null, service.session, Story.from_data(data).scenes["mu_first"])
	check_eq(service.session.state.story.skipped.keys(), [nodes[1]["id"]], "已決定略過下一句")
	check_same(store.load_slot(EXPLORE, catalog()).session, service.session, "存檔包含略過的紀錄")
	check_eq(player.step.id, nodes[0]["id"], "還停在第一句")


## 不論按繼續、選擇或略過，每次存檔都和當下的遊戲完全相同，包含選擇之後略過的節點。
func test_autosaves_match_the_game_after_every_action() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Stories.MEETINGS))
	for node: Dictionary in data["scenes"][0]["nodes"]:
		if node["id"] in ["mu_first_song1", "mu_first_song2", "mu_first_part1"]:
			node["when"] = [{"type": "visits", "artist": "mu", "at_least": 2}]
	var scene: Story.Scene = Story.from_data(data).scenes["mu_first"]
	var service: GameService = _service()
	service.start_new_game(42)
	var player: StoryPlayer = StoryPlayer.new(null, service.session, scene)
	for pick: String in ["song", "part"]:
		player.skip()
		var before: int = _autosaves.size()
		player.choose(pick)
		check_eq(_autosaves.size(), before + 1, "%s：一個動作只存一次" % pick)
		check_same(store.load_slot(EXPLORE, catalog()).session, service.session, "%s 之後" % pick)
	check_eq(service.session.state.story.skipped.keys(), ["mu_first_song1", "mu_first_song2", "mu_first_part1"], "選擇之後略過的節點")
	var count: int = _autosaves.size()
	player.advance()
	check_eq(_autosaves.size(), count, "只讀了一句普通台詞，不必存檔")


func test_signing_moves_the_progress_to_the_formal_autosave() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	Scout.deal(service.session, "mu")
	check_same(_autosaved_session(), service.session, "簽約後寫入自動槽")
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "探索存檔已併入正式進度")
	var saves: int = _autosaves.size()
	_play(service, "mu", Story.SIGNED)
	_play(service, "mu", Story.TALK)
	# 目前的劇情在簽約後沒有選項，直接發出訊號，確保日後加入選項也一樣。
	service.session.explored.emit()
	check_eq(_autosaves.size(), saves, "簽約後的劇情不再寫入任何自動存檔")


## 正式存檔沒有成功前，探索存檔是唯一的進度，不可清除。
func test_exploration_survives_a_failed_signing_autosave() -> void:
	var files: BrokenAutoFiles = BrokenAutoFiles.new()
	store = SaveStore.new(directory, files)
	var service: GameService = _service()
	service.start_new_game(42)
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	files.broken = true
	Scout.deal(service.session, "mu")
	check_eq(_autosaves[-1].status, SaveResult.Status.IO_ERROR, "自動存檔失敗")
	check(store.load_slot(EXPLORE, catalog()).session.can_sign("mu"), "仍可由探索存檔繼續")
	files.broken = false
	check_eq(service.autosave().status, SaveResult.Status.SAVED, "重試成功")
	check(_autosaved_session().is_signed("mu"), "正式進度")
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "之後才清除探索存檔")


## 讀取另一局的正式存檔繼續玩，不可刪掉還在探索中的那一局。
func test_playing_another_game_keeps_the_exploration() -> void:
	var service: GameService = _service()
	service.start_new_game(1)
	_play(service, "yuan", Story.MEET)
	var exploring: PackedByteArray = read_bytes(store.path(EXPLORE))
	store.save(ONE, session_at(2))
	service.load_game(ONE)
	service.session.commit_week(service.session.state.plan)
	check_eq(read_bytes(store.path(EXPLORE)), exploring, "探索存檔不變")
	service.start_new_game(2)
	Scout.sign(service.session, "mu")
	check_eq(read_bytes(store.path(EXPLORE)), exploring, "沒寫過探索存檔的一局簽約時也不清除")
	service.load_game(EXPLORE)
	service.start_new_game(3)
	Scout.sign(service.session, "mu")
	check_eq(read_bytes(store.path(EXPLORE)), exploring, "離開探索中的一局後，新的一局也不清除它")


func test_loaded_exploration_continues_in_the_same_slot() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	_play(service, "mu", Story.MEET)
	service = _restart(EXPLORE)
	check(service.is_exploring() and service.is_exploration_saved(), "讀回探索進度")
	var count: int = _autosaves.size()
	service.flush_exploration()
	check_eq(_autosaves.size(), count, "沒有新進展時不重複寫入")
	_play(service, "mu", Story.TALK)
	service.flush_exploration()
	check_same(store.load_slot(EXPLORE, catalog()).session, service.session, "接著寫入同一個槽")
	Scout.deal(service.session, "yuan")
	_play(service, "mu", Story.AUDITION)
	Scout.deal(service.session, "mu")
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "簽約後併入正式進度")


func test_a_new_game_is_not_reported_as_saved() -> void:
	var service: GameService = _service()
	service.start_new_game(1)
	_play(service, "mu", Story.MEET)
	service.start_new_game(2)
	check(not service.is_exploration_saved(), "上一局的保存狀態不可帶到新的一局")


func test_deleting_the_exploration_save_is_not_reported_as_saved() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	_play(service, "mu", Story.MEET)
	check(service.is_exploration_saved(), "已保存")
	service.delete_save(EXPLORE)
	check(not service.is_exploration_saved(), "刪除後不可再說已保存")
	service.flush_exploration()
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "離開時不會把玩家刪掉的存檔寫回來")
	_play(service, "mu", Story.OBSERVE)
	check(service.is_exploration_saved(), "有新進展時重新開始保存")


## 停在選項時先寫入一次，選擇後的寫入失敗。只數讀過幾句會誤以為已經保存。
func test_a_choice_that_failed_to_save_is_retried() -> void:
	var files: BrokenAutoFiles = BrokenAutoFiles.new()
	files.target = "explore.json"
	store = SaveStore.new(directory, files)
	var service: GameService = _service()
	service.start_new_game(42)
	_play(service, "mu", Story.MEET)
	var story: Story = Stories.classic()
	var player: StoryPlayer = StoryPlayer.new(story, service.session, story.scene_for(service.session, "mu", Story.TALK))
	player.skip()
	service.flush_exploration()
	files.broken = true
	player.choose(player.step.options[0].id)
	check(not service.is_exploration_saved(), "選擇還沒寫入")
	files.broken = false
	service.flush_exploration()
	check(service.is_exploration_saved(), "恢復後補存")
	check_eq(store.load_slot(EXPLORE, catalog()).session.state.story.choices, service.session.state.story.choices, "選擇已寫入")


## 換日前先存今天的進度，換日後再存一次。換日失敗沒存到時，之後會補存。
func test_ending_a_day_saves_before_and_after() -> void:
	var files: BrokenAutoFiles = BrokenAutoFiles.new()
	files.target = "explore.json"
	store = SaveStore.new(directory, files)
	var service: GameService = _service()
	service.start_new_game(42)
	service.session.visit("mu")
	var days: Array[int] = []
	service.autosaved.connect(func(result: SaveResult) -> void:
		if result.status == SaveResult.Status.SAVED:
			days.append(store.load_slot(EXPLORE, catalog()).session.state.prep_day))
	service.end_day()
	check_eq(days, [1, 2] as Array[int], "換日前與換日後")
	files.broken = true
	service.end_day()
	files.broken = false
	check(service.has_unsaved_exploration(), "只有日期不同，也還沒寫入")
	service.flush_exploration()
	check_eq(store.load_slot(EXPLORE, catalog()).session.state.prep_day, 3, "補存")


## 一般場景可以改選。兩條路線都讀過之後，改變的只有選擇，仍要補存。
func test_changing_only_a_choice_is_still_unsaved() -> void:
	var files: BrokenAutoFiles = BrokenAutoFiles.new()
	files.target = "explore.json"
	store = SaveStore.new(directory, files)
	var service: GameService = _service()
	service.start_new_game(42)
	var story: Story = Stories.classic()
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	for option: int in [0, 1, 0]:
		files.broken = option == 0 and not service.session.state.story.choices.get("mu_audition_ask", "").is_empty() and service.is_exploration_saved()
		var player: StoryPlayer = StoryPlayer.new(story, service.session, story.scene_for(service.session, "mu", Story.AUDITION))
		player.skip()
		player.choose(player.step.options[option].id)
		player.skip()
		files.broken = false
		if option == 1:
			service.flush_exploration()
	check(service.has_unsaved_exploration(), "只有選擇不同，也還沒寫入")
	service.flush_exploration()
	check_eq(store.load_slot(EXPLORE, catalog()).session.state.story.choices, service.session.state.story.choices, "補存後選擇一致")


## 手動存檔後讀回同一局再簽約，探索槽裡同一局的舊進度也要清除。
func test_signing_clears_the_same_game_loaded_from_another_slot() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	service.save_game(ONE)
	service.load_game(ONE)
	check(not service.would_replace_exploration(service.session), "同一份進度不需要提醒")
	Scout.deal(service.session, "mu")
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "不留下已簽約的探索進度")


## 同一局的手動存檔比較舊時，探索槽裡多出來的進度不可被清掉。
func test_signing_keeps_an_exploration_that_went_further() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	service.session.open_talks("mu")
	service.save_game(ONE)
	_play(service, "yuan", Story.MEET)
	service.load_game(ONE)
	check(service.would_replace_exploration(service.session), "讀取較舊的進度需要提醒")
	service.session.sign_artist("mu", service.session.state.candidates["mu"].talks.offer())
	check(store.load_slot(EXPLORE, catalog()).session.knows("yuan", CandidateState.Mark.MET), "保留較新的探索")


## 探索槽是否被目前這局包含，要同時看是不是同一局、讀過的內容與做過的選擇。
func test_only_an_included_exploration_counts_as_the_same_progress() -> void:
	var service: GameService = _service()
	var others: Dictionary[String, GameSession] = {}
	for label: String in ["相同", "別局", "選擇不同", "再訪較多", "日期較晚"]:
		others[label] = GameSession.new_game(catalog(), 7 if label == "別局" else 42)
		Scout.play(Stories.classic(), others[label], "mu", Story.MEET)
		Scout.play(Stories.classic(), others[label], "mu", Story.TALK, ["own_song", "keep"])
	others["選擇不同"].state.story.choices["mu_dream_ask"] = "practical"
	others["再訪較多"].visit("mu")
	others["日期較晚"].end_day()
	service.start_new_game(42)
	_play(service, "mu", Story.MEET)
	_play(service, "mu", Story.TALK, ["own_song", "keep"])
	check(not service.would_replace_exploration(others["相同"]), "相同進度")
	check(service.would_replace_exploration(others["別局"]), "進度相同的另一局")
	check(service.would_replace_exploration(others["選擇不同"]), "選擇不同")
	for label: String in ["再訪較多", "日期較晚"]:
		check(not service.would_replace_exploration(others[label]), "%s的進度已包含目前的內容" % label)
	service.session.visit("mu")
	service.flush_exploration()
	check(service.would_replace_exploration(others["相同"]), "探索槽多了一次拜訪")
	service.session.end_day()
	check(service.would_replace_exploration(others["再訪較多"]), "探索槽已經到下一天")
	check(not service.would_replace_exploration(session_at(2)), "已簽約的進度不會寫入探索槽")


## 「重新來過」可以重複，同一天只多了一件相處的事，讀過的台詞與選擇都不變。
func test_starting_over_counts_as_progress() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	for id: String in ["mu", "yuan"]:
		Scout.qualify(service.session, id)
	var start: Dictionary[String, int] = service.session.state.candidates["mu"].relationship.start
	for axis: String in start:
		start[axis] = 100 if axis == People.WARINESS else 0
	Scout.agree(service.session, "yuan")
	service.save_game(ONE)
	var effect: Story.Effect = Story.Effect.new()
	effect.type = Story.EffectType.START_OVER
	effect.artist = "mu"
	service.session._apply([effect], "node")
	check(service.has_unsaved_exploration(), "還沒寫入")
	service.flush_exploration()
	var earlier: GameSession = store.load_slot(ONE, catalog()).session
	check(service.would_replace_exploration(earlier), "較早的手動存檔沒有這次進展，要先提醒")
	service.load_game(ONE)
	service.session.sign_artist("yuan", 40)
	check_eq(store.load_slot(EXPLORE, catalog()).status, LOADED, "簽下另一位時，不可清掉進展較多的探索")


## 每一步談判都立即存檔，因此強制關閉後讀回來，次數不會回復。較早的手動存檔會先提醒。
func test_each_negotiation_step_is_saved_at_once() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	Scout.agree(service.session, "mu", 40)
	service.session.hear_terms("mu")
	service.save_game(ONE)
	var talks: ContractTalks = service.session.state.candidates["mu"].talks
	service.session.propose("mu", 45, talks.moves.size())
	check(service.is_exploration_saved(), "提案後已自動存檔")
	var stored: GameSession = store.load_slot(EXPLORE, catalog()).session
	check_eq([stored.state.candidates["mu"].talks.offer(), stored.counters_left("mu")], [45, 2], "讀回來仍是用掉之後的次數")
	check(service.would_replace_exploration(store.load_slot(ONE, catalog()).session), "較早的手動存檔沒有這次提案，要先提醒")
	check(not service.would_replace_exploration(service.session), "目前的進度不必提醒")
	service.session.end_talks("mu")
	check(not store.load_slot(EXPLORE, catalog()).session.state.candidates["mu"].talks.is_open(), "結束談判也已存檔")


func test_a_failed_clean_up_is_retried_after_the_next_week() -> void:
	var files: BrokenAutoFiles = BrokenAutoFiles.new()
	files.target = "explore.json"
	store = SaveStore.new(directory, files)
	var service: GameService = _service()
	service.start_new_game(42)
	for action: String in [Story.MEET, Story.TALK, Story.AUDITION]:
		_play(service, "mu", action)
	files.broken = true
	Scout.deal(service.session, "mu")
	check_eq(_autosaves[-1].status, SaveResult.Status.SAVED, "正式存檔成功")
	check(store.load_slot(EXPLORE, catalog()).session != null, "探索存檔暫時刪不掉")
	files.broken = false
	service.session.commit_week(service.session.state.plan)
	check_eq(store.load_slot(EXPLORE, catalog()).status, LoadResult.Status.EMPTY, "下次自動存檔時清除")


## 只有指定的檔案無法寫入、改名或刪除。
class BrokenAutoFiles extends SaveFiles:
	var broken: bool = false
	var target: String = "auto.json"

	func write(path: String, bytes: PackedByteArray) -> Error:
		return ERR_FILE_CANT_WRITE if broken and path.contains(target) else super(path, bytes)

	func rename(from: String, to: String) -> Error:
		return ERR_FILE_CANT_WRITE if broken and from.contains(target) else super(from, to)

	func remove(path: String) -> Error:
		return ERR_FILE_CANT_WRITE if broken and path.contains(target) else super(path)


## 以下為 SAVE-002：讀取另一份進度之前，判斷之後的自動存檔會不會取代自動槽裡的進度。

const NONE: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.NONE
const REPLACES: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.REPLACES
const BLOCKED: GameService.AutosaveRisk.Kind = GameService.AutosaveRisk.Kind.BLOCKED


## 以固定行程推進到指定週次。種子決定是不是同一局。
func _game(seed_value: int, artist_id: String, week: int, share: int = 60) -> GameSession:
	var session: GameSession = Baseline.new_game(catalog(), seed_value)
	Scout.sign(session, artist_id, share)
	while session.state.week < week:
		fill_week(session)
		session.commit_week(session.state.plan)
		session.close_report()
	return session


func _risk(next: GameSession) -> GameService.AutosaveRisk:
	return _service().autosave_risk(next)


func test_empty_autosave_slot_is_no_risk() -> void:
	check_eq(_risk(_game(1, "mu", 2)).kind, NONE, "自動槽是空的")
	check_eq(_risk(Baseline.new_game(catalog(), 1)).kind, NONE, "還沒簽約的進度")


func test_same_game_at_the_same_or_a_later_point_is_no_risk() -> void:
	store.save(AUTO, _game(1, "mu", 2))
	check_eq(_risk(_game(1, "mu", 2)).kind, NONE, "同一份進度")
	check_eq(_risk(_game(1, "mu", 3)).kind, NONE, "同一局較晚的進度，自動存檔只會往前")
	var report: GameSession = _game(1, "mu", 2)
	fill_week(report)
	report.commit_week(report.state.plan)
	check_eq(_risk(report).kind, NONE, "同一週已經結算")
	var draft: GameSession = _game(1, "mu", 2)
	draft.set_slot(0, "shift")
	check_eq(_risk(draft).kind, NONE, "同一週只差排到一半的行程")


func test_another_game_would_replace_the_autosave() -> void:
	store.save(AUTO, _game(1, "mu", 3))
	var risk: GameService.AutosaveRisk = _risk(_game(2, "yuan", 2))
	check_eq(risk.kind, REPLACES, "另一局")
	check(not risk.is_same_seed, "種子不同")
	check_eq(risk.stored.state.week if risk.stored else 0, 3, "指出會被取代的進度")
	check_eq(risk.stored.state.artist.id if risk.stored else "", "mu", "指出會被取代的藝人")


func test_another_game_with_the_same_artist_and_week_is_still_another_game() -> void:
	var stored: GameSession = _game(1, "mu", 2)
	var other: GameSession = _game(2, "mu", 2)
	# 基準角色的能力固定，因此兩局的藝人、週次、現金與能力全部相同，只有種子不同。
	check_eq(other.state.cash, stored.state.cash, "現金相同")
	check_eq(other.state.artist.abilities, stored.state.artist.abilities, "能力相同")
	store.save(AUTO, stored)
	var risk: GameService.AutosaveRisk = _risk(other)
	check_eq(risk.kind, REPLACES, "不能只看藝人、週次與金額")
	check(not risk.is_same_seed, "種子不同")


func test_earlier_point_of_the_same_game_would_roll_the_autosave_back() -> void:
	store.save(AUTO, _game(1, "mu", 3))
	var risk: GameService.AutosaveRisk = _risk(_game(1, "mu", 2))
	check_eq(risk.kind, REPLACES, "同一局較早的進度")
	check(risk.is_same_seed, "種子相同")
	check_eq(risk.stored.state.week if risk.stored else 0, 3, "較晚的進度會被取代")
	check_eq(_risk(Baseline.new_game(catalog(), 1)).kind, REPLACES, "回到簽約之前也一樣，簽約後就會取代")


func test_same_opening_played_differently_would_replace_the_autosave() -> void:
	store.save(AUTO, _game(1, "mu", 3))
	var other_artist: GameService.AutosaveRisk = _risk(_game(1, "yuan", 3))
	check_eq(other_artist.kind, REPLACES, "同一個開局簽了另一位")
	check(other_artist.is_same_seed, "種子相同")
	check_eq(_risk(_game(1, "mu", 3, 55)).kind, REPLACES, "同一位但合約不同")
	var rested: GameSession = Baseline.new_game(catalog(), 1)
	Scout.sign(rested, "mu", 60)
	while rested.state.week < 4:
		rest_one_week(rested)
	check_eq(_risk(rested).kind, REPLACES, "週次較晚，但前幾週的經過不同")


## 兩位都談到同樣的地步之後才分開：探索與談判的經過完全相同，只有簽約不同。
func _both_agreed(seed_value: int) -> GameSession:
	var session: GameSession = Baseline.new_game(catalog(), seed_value)
	Scout.agree(session, "mu", 60)
	Scout.agree(session, "yuan", 60)
	return session


func test_same_history_but_another_artist_signed_would_replace_the_autosave() -> void:
	var stored: GameSession = _both_agreed(1)
	check_eq(stored.sign_artist("mu", 60), GameSession.Outcome.OK, "簽下江沐禾")
	var other: GameSession = _both_agreed(1)
	check_eq(other.sign_artist("yuan", 60), GameSession.Outcome.OK, "簽下許知遠")
	store.save(AUTO, stored)
	var risk: GameService.AutosaveRisk = _risk(other)
	check_eq(risk.kind, REPLACES, "探索經過相同，簽下的人不同")
	check(risk.is_same_seed, "種子相同")
	var same: GameSession = _both_agreed(1)
	same.sign_artist("mu", 60)
	check_eq(_risk(same).kind, NONE, "簽下同一位就是同一份進度")


func test_same_history_but_signed_on_another_day_would_replace_the_autosave() -> void:
	var stored: GameSession = _both_agreed(1)
	check_eq(stored.sign_artist("mu", 60), GameSession.Outcome.OK, "當天簽約")
	var later_day: GameSession = _both_agreed(1)
	later_day.end_day()
	check_eq(later_day.sign_artist("mu", 60), GameSession.Outcome.OK, "隔天才簽約")
	check(later_day.state.artist.contract.signed_day != stored.state.artist.contract.signed_day, "簽約日不同")
	store.save(AUTO, stored)
	check_eq(_risk(later_day).kind, REPLACES, "同一位、同樣的分成，但合約不是同一份")


func test_protected_autosave_slot_is_blocked_not_replaced() -> void:
	var content: Catalog = catalog(70000)
	store.save(AUTO, _game(1, "mu", 3))
	var before: PackedByteArray = read_bytes(store.path(AUTO))
	var risk: GameService.AutosaveRisk = _service(content).autosave_risk(Baseline.new_game(content, 2))
	check_eq(risk.kind, BLOCKED, "自動槽受保護")
	check(risk.stored == null, "讀不出來，沒有可以描述的進度")
	check(read_bytes(store.path(AUTO)) == before, "判斷風險不改動檔案")


func test_damaged_autosave_uses_the_readable_backup_to_judge() -> void:
	store.save(AUTO, _game(1, "mu", 2))
	store.save(AUTO, _game(1, "mu", 3))
	write_text(store.path(AUTO), "damaged")
	var risk: GameService.AutosaveRisk = _risk(_game(2, "yuan", 2))
	check_eq(risk.kind, REPLACES, "備份裡還有進度")
	check_eq(risk.stored.state.week if risk.stored else 0, 2, "以備份的進度說明")
	check_eq(_risk(_game(1, "mu", 3)).kind, NONE, "這一局已經包含備份的進度")
	store.delete(AUTO)
	write_text(store.path(AUTO), "damaged")
	check_eq(_risk(_game(2, "yuan", 2)).kind, NONE, "主檔與備份都讀不出來，沒有進度可以失去")


func test_judging_the_risk_changes_no_file_and_no_game() -> void:
	var service: GameService = _service()
	service.start_new_game(5)
	var playing: GameSession = service.session
	store.save(AUTO, _game(1, "mu", 3))
	store.save(EXPLORE, Baseline.new_game(catalog(), 9))
	var files: Dictionary = {}
	for file: String in DirAccess.get_files_at(directory):
		files[file] = read_bytes(directory.path_join(file))
	service.autosave_risk(_game(2, "yuan", 2))
	check(service.session == playing, "目前遊戲不變")
	for file: String in DirAccess.get_files_at(directory):
		check(files.get(file) == read_bytes(directory.path_join(file)), "%s 不變" % file)
	check_eq(DirAccess.get_files_at(directory).size(), files.size(), "沒有新增或刪除檔案")
	check_eq(_autosaves.size(), 0, "沒有觸發自動存檔")


func test_same_save_compares_the_whole_content() -> void:
	check(GameService.is_same_save(_game(1, "mu", 2), _game(1, "mu", 2)), "完全相同")
	check(not GameService.is_same_save(_game(1, "mu", 2), _game(1, "mu", 3)), "週次不同")
	check(not GameService.is_same_save(_game(1, "mu", 2), _game(2, "mu", 2)), "種子不同")
	var draft: GameSession = _game(1, "mu", 2)
	draft.set_slot(0, "shift")
	check(not GameService.is_same_save(_game(1, "mu", 2), draft), "行程不同")


## 以下為 SAVE-002 審查 ISSUE-001：確認後的讀取由服務層一次完成。

const CONFIRMED: GameService.ConfirmedLoad.Outcome = GameService.ConfirmedLoad.Outcome.LOADED
const CHANGED: GameService.ConfirmedLoad.Outcome = GameService.ConfirmedLoad.Outcome.CHANGED
const UNREADABLE: GameService.ConfirmedLoad.Outcome = GameService.ConfirmedLoad.Outcome.UNREADABLE


func test_confirmed_load_applies_only_what_was_shown() -> void:
	var service: GameService = _service()
	service.start_new_game(5)
	var playing: GameSession = service.session
	store.save(ONE, _game(1, "mu", 2))
	var shown: GameSession = service.inspect(ONE).session
	check_eq(service.load_confirmed(ONE, _game(1, "mu", 3)).outcome, CHANGED, "與玩家看到的不同")
	check(service.session == playing, "沒有套用")
	check_eq(service.load_confirmed(ONE, null).outcome, CHANGED, "沒有確認過任何內容就不套用")
	check(service.session == playing, "沒有套用")
	check_eq(service.load_confirmed(TWO, shown).outcome, UNREADABLE, "空的槽")
	check_eq(service.load_confirmed(TWO, shown).found.status, LoadResult.Status.EMPTY, "附上讀取的結果")
	check(service.session == playing, "沒有套用")
	var loaded: GameService.ConfirmedLoad = service.load_confirmed(ONE, shown)
	check_eq(loaded.outcome, CONFIRMED, "相同就套用")
	check(service.session == loaded.found.session, "套用的就是這一次讀到並比對過的那一份")
	check(service.session != shown, "不是畫面傳進來的那個物件")
	check_same(service.session, shown, "內容與玩家確認的相同")
	service.session.commit_week(service.session.state.plan)
	check_eq(_autosaves.size(), 1, "套用之後自動存檔接在新的這一局")


func test_confirmed_load_tracks_the_exploration_slot() -> void:
	var service: GameService = _service()
	store.save(EXPLORE, Baseline.new_game(catalog(), 3))
	store.save(ONE, Baseline.new_game(catalog(), 3))
	check_eq(service.load_confirmed(EXPLORE, service.inspect(EXPLORE).session).outcome, CONFIRMED, "由探索槽讀取")
	check(service.is_exploration_saved(), "探索槽就是這一局")
	check_eq(service.load_confirmed(ONE, service.inspect(ONE).session).outcome, CONFIRMED, "由手動槽讀取")
	check(not service.is_exploration_saved(), "不是由探索槽讀取的")
	check_eq(service.load_confirmed(EXPLORE, _game(1, "mu", 2)).outcome, CHANGED, "沒有套用")
	check(not service.is_exploration_saved(), "沒有套用時探索槽的狀態不變")


func test_confirmed_backup_load_applies_only_what_was_shown() -> void:
	var content: Catalog = catalog(70000)
	var service: GameService = _service(content)
	store.save(ONE, session_at(2, content))
	store.save(ONE, session_at(3, content))
	# 主檔換成這個版本讀不出來的內容，備份是第 2 週。
	store.save(TWO, session_at(3))
	write_bytes(store.path(ONE), read_bytes(store.path(TWO)))
	check_eq(service.inspect(ONE).status, LoadResult.Status.REJECTED, "主檔受保護")
	var shown: GameSession = service.inspect_backup(ONE).session
	check_eq(shown.state.week if shown else 0, 2, "備份的進度")
	check_eq(service.load_confirmed_backup(ONE, session_at(3, content)).outcome, CHANGED, "與玩家看到的不同")
	check(service.session == null, "沒有套用")
	var loaded: GameService.ConfirmedLoad = service.load_confirmed_backup(ONE, shown)
	check_eq(loaded.outcome, CONFIRMED, "相同就套用")
	check(service.session == loaded.found.session, "套用的就是比對過的那一份")
	check_eq(service.save_game(ONE).status, SaveResult.Status.PROTECTED, "槽仍然受保護")
	DirAccess.remove_absolute(store.path(ONE, SaveStore.BACKUP))
	check_eq(service.load_confirmed_backup(ONE, shown).outcome, UNREADABLE, "備份不見了")
