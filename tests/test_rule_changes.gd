extends SaveTestCase
## 遊戲資料調整之後，既有的存檔照原本的前提繼續，新的遊戲才使用新的數值。
## 只使用存讀檔與遊戲的公開介面。95 份第 10 版的凍結樣本全部檢查。

const DIRECTORY: String = "res://tests/fixtures/saves"
const SAVED: SaveResult.Status = SaveResult.Status.SAVED

## 只改變「一局的前提」：既有的存檔連接著玩的結果都必須完全不變。
var premises: Dictionary[String, Callable] = {
	"開局現金 60000 → 70000": func(content: Catalog) -> void: content.starting_cash = 70000,
	"最後一週 4 → 52": func(content: Catalog) -> void: content.final_week = 52,
	"最後一週 4 → 3": func(content: Catalog) -> void: content.final_week = 3,
	"負債寬限 1 → 2": func(content: Catalog) -> void: content.debt_grace_weeks = 2,
	"負債寬限 1 → 0": func(content: Catalog) -> void: content.debt_grace_weeks = 0,
}
## 平衡數值：既有的存檔可以讀取，之後的週次使用新的數值。
var balance: Dictionary[String, Callable] = {
	"租金 8000 → 9000": func(content: Catalog) -> void: content.rent = 9000,
	"打工收入 5000 → 6000": func(content: Catalog) -> void: content.actions["shift"].gross = 6000,
	"課程費用 +500": func(content: Catalog) -> void:
		content.actions["vocal"].cost += 500
		content.actions["vocal"].course.cost += 500,
}


func _samples() -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIRECTORY):
		if file.begins_with("schema_10_") and file.ends_with(".json"):
			files.append(file)
	files.sort()
	return files


func _changed(change: Callable) -> Catalog:
	var content: Catalog = catalog()
	change.call(content)
	return content


func _load(file: String, content: Catalog) -> LoadResult:
	write_bytes(store.path(ONE), read_bytes(DIRECTORY.path_join(file)))
	return store.load_slot(ONE, content)


func _play_to_the_end(session: GameSession) -> void:
	var guard: int = 0
	while session.state.phase != GameState.Phase.FINISHED and guard < 400:
		guard += 1
		if session.state.phase == GameState.Phase.REPORT:
			session.close_report()
		else:
			session.commit_week(session.state.plan)


func test_changed_premises_do_not_touch_existing_saves() -> void:
	var files: PackedStringArray = _samples()
	check_eq(files.size(), 95, "凍結樣本的數量")
	var expected: Dictionary[String, GameSession] = {}
	var ended: Dictionary[String, GameSession] = {}
	for file: String in files:
		expected[file] = _load(file, catalog()).session
		ended[file] = _load(file, catalog()).session
		if ended[file].state.phase != GameState.Phase.SCOUTING:
			_play_to_the_end(ended[file])
	for label: String in premises:
		var content: Catalog = _changed(premises[label])
		for file: String in files:
			var result: LoadResult = _load(file, content)
			check_eq(result.status, LOADED, "%s，%s：%s" % [label, file, "；".join(result.errors)])
			if result.session == null:
				continue
			check_same(result.session, expected[file], "%s，%s：讀到的內容" % [label, file])
			if result.session.state.phase == GameState.Phase.SCOUTING:
				continue
			_play_to_the_end(result.session)
			check_same(result.session, ended[file], "%s，%s：接著玩到結束" % [label, file])
			check_eq(result.session.rng.to_save(), ended[file].rng.to_save(), "%s，%s：亂數" % [label, file])


func test_finished_and_bankrupt_saves_stay_that_way() -> void:
	for label: String in premises:
		var content: Catalog = _changed(premises[label])
		for file: String in ["schema_10_finished_mu.json", "schema_10_finished_yuan.json", "schema_10_bankrupt_mu.json", "schema_10_bankrupt_early_mu.json"]:
			var session: GameSession = _load(file, content).session
			if session == null:
				check(false, "%s，%s 讀不出來" % [label, file])
				continue
			check_eq(session.state.phase, GameState.Phase.FINISHED, "%s，%s：仍然是結束" % [label, file])
			check_eq(session.is_bankrupt(), file.contains("bankrupt"), "%s，%s：破產與否不變" % [label, file])
			check_eq(session.commit_week(session.state.plan), GameSession.Outcome.WRONG_PHASE, "%s，%s：不能再排程" % [label, file])


func test_changed_balance_still_loads_and_applies_to_later_weeks() -> void:
	for label: String in balance:
		var content: Catalog = _changed(balance[label])
		for file: String in _samples():
			var result: LoadResult = _load(file, content)
			check_eq(result.status, LOADED, "%s，%s：%s" % [label, file, "；".join(result.errors)])
			if result.session == null or result.session.state.phase == GameState.Phase.SCOUTING:
				continue
			_play_to_the_end(result.session)
			check_eq(result.session.state.phase, GameState.Phase.FINISHED, "%s，%s：玩得到結束" % [label, file])
			store.delete(TWO)
			check_eq(store.save(TWO, result.session).status, SAVED, "%s，%s：結束後可以存檔" % [label, file])
			check_same(store.load_slot(TWO, content).session, result.session, "%s，%s：存檔後讀取相同" % [label, file])
	# 之後的週次確實使用新的數值。
	var raised: GameSession = _load("schema_10_planning_mu.json", _changed(balance["租金 8000 → 9000"])).session
	var before: int = raised.state.cash
	raised.commit_week(WeekPlan.new(raised.state.week))
	check_eq(raised.state.cash, before - 9000, "全休息的一週只付新的租金")


func test_a_save_made_now_keeps_its_premises_when_the_data_changes_later() -> void:
	var session: GameSession = session_at(2)
	check_eq(store.save(ONE, session).status, SAVED, "以目前的資料存檔")
	for label: String in premises:
		var result: LoadResult = store.load_slot(ONE, _changed(premises[label]))
		check_eq(result.status, LOADED, "%s：%s" % [label, "；".join(result.errors)])
		if result.session == null:
			continue
		check_same(result.session, session, "%s：內容相同" % label)
		_play_to_the_end(result.session)
		check_eq(result.session.state.week, 4, "%s：這一局仍然在第 4 週結束" % label)


func test_new_games_use_the_latest_data() -> void:
	var content: Catalog = catalog()
	content.starting_cash = 70000
	content.final_week = 6
	content.debt_grace_weeks = 0
	var session: GameSession = new_session(content)
	check_eq(session.state.cash, 70000, "新的開局現金")
	check_eq(store.save(ONE, session).status, SAVED, "存檔")
	# 讀取時資料又改回原本的數值，這一局仍然照自己開始時的前提。
	var loaded: GameSession = store.load_slot(ONE, catalog()).session
	check_same(loaded, session, "讀取")
	_play_to_the_end(loaded)
	check_eq([loaded.state.week, loaded.is_bankrupt()], [6, false], "六週，現金足夠")
	var poor: Catalog = catalog()
	poor.starting_cash = 5000
	poor.debt_grace_weeks = 0
	var broke: GameSession = new_session(poor)
	_play_to_the_end(broke)
	check_eq([broke.state.week, broke.is_bankrupt()], [1, true], "沒有寬限時第一次負債就破產")
