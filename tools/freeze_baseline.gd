extends SceneTree
## 由重構前的正式程式寫出對照基準：第 10 版樣本、升級的預期結果、經營、亂數、判定與畫面。說明見 docs/BASELINE.md。
##
##   tools/freeze_baseline.sh           第一次凍結。已經有結果時拒絕執行，不會覆寫
##   tools/freeze_baseline.sh --check   重新計算並逐位元組比較，不寫入任何檔案
##
## 正式程式、資料、場景、專案設定、存檔版本或引擎與基準不同時一律拒絕，因此重構後的程式不可能產生預期結果。

## 凍結的正式程式，也就是 P1.3F-4 合併後的 main。
const BASELINE: String = "e5a391d10fcb05bb8c9b0c783ddaad1aacf72f50"
const SOURCES: Array[String] = ["data", "project.godot", "scenes", "src"]
## 上列內容在 BASELINE 的指紋，見 Golden.sha256_of_tree。
const SOURCE_SHA256: String = "9e0bbf3e4162e51b4ff38bc51b539019a8cb378d4bc6ec02e37de524f2e57ce2"
## 63 份第 1 到 9 版樣本在 BASELINE 的指紋，見 Golden.old_samples_sha256。
const OLD_SAMPLES_SHA256: String = "d9d113ca77bd4530cd5b74e8e1b0c5a675006207dfae81ebd86ca9491b379d6e"
const SCHEMA: int = 10
const ENGINE: String = "4.7.2-stable (official) ed1daf0bf"
const SAVED_AT: int = 1798600000
const GAME_VERSION: String = "0.0.1"

var _base: GoldenBaseline
## 路徑對應要寫入的內容。
var _files: Dictionary[String, PackedByteArray] = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var checking: bool = "--check" in arguments
	var problem: String = refusal(ProjectSettings.globalize_path("res://"), _engine(), SaveMigrations.CURRENT_SCHEMA)
	if not problem and Golden.old_samples_sha256() != OLD_SAMPLES_SHA256:
		problem = "第 1 到 9 版的正式樣本與 %s 不同" % BASELINE
	if not problem and not checking and (FileAccess.file_exists(Golden.MANIFEST) or Golden.sample_names().any(func(name: String) -> bool: return name.begins_with("schema_10"))):
		problem = "已經凍結過，不可覆寫。只要核對請加上 --check"
	if problem:
		print("拒絕產生對照基準：%s" % problem)
		quit(1)
		return
	_base = GoldenBaseline.new()
	_write_samples()
	if not checking:
		# 之後的步驟由檔案讀取樣本，與測試相同。
		_save_all()
	var commit: String = ""
	for argument: String in arguments:
		if argument.begins_with("--commit="):
			commit = argument.trim_prefix("--commit=")
	await _compute()
	_add_manifest(commit, checking)
	if checking:
		var different: Array = _files.keys().filter(func(path: String) -> bool: return FileAccess.get_file_as_bytes(path) != _files[path])
		print("核對 %d 個檔案，不同 %d 個 %s" % [_files.size(), different.size(), different])
		quit(1 if different else 0)
		return
	_save_all()
	print("寫出 %d 個檔案" % _files.size())
	quit()


static func _engine() -> String:
	var version: Dictionary = Engine.get_version_info()
	return "%s %s" % [version["string"], (version["hash"] as String).left(9)]


## 不能產生的原因。可以產生時為空字串。
static func refusal(root: String, engine: String, schema: int) -> String:
	if engine != ENGINE:
		return "引擎為 %s，必須是 %s" % [engine, ENGINE]
	if schema != SCHEMA:
		return "存檔版本為 %d，必須是 %d" % [schema, SCHEMA]
	if Golden.sha256_of_tree(root, SOURCES) != SOURCE_SHA256:
		return "%s 與 %s 不同" % ["、".join(SOURCES), BASELINE]
	return ""


func _save_all() -> void:
	DirAccess.make_dir_recursive_absolute(Golden.SAVES)
	for path: String in _files:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(_files[path])
		file.close()


func _compute() -> void:
	for name: String in Golden.sample_names():
		_add_json(Golden.SAVES.path_join(name + ".json"), _base.written_v10(_base.load_sample(name)))
	var runs: Dictionary = {}
	var names: Dictionary[String, Array] = GoldenBaseline.run_names()
	for name: String in names:
		runs[name] = _base.run.callv(names[name])
	_add_golden("runs", runs)
	var continued: Dictionary = {}
	for name: String in GoldenBaseline.continued_samples():
		continued.merge(_base.continuations(name))
	_add_golden("continuations", continued)
	var games: Dictionary = {}
	for seed_value: int in GoldenBaseline.SEEDS:
		games[str(seed_value)] = _base.new_game(seed_value)
	_add_golden("new_games", games)
	_add_golden("cases", _base.judge_cases())
	_add_golden("damaged", _base.judge_damage())
	var screens: GoldenScreens = GoldenScreens.new(self)
	var shown: Dictionary = {}
	for name: String in GoldenScreens.names():
		shown[name] = await screens.capture(name)
	screens.close()
	_add_golden("screens", shown)


func _add_golden(name: String, data: Dictionary) -> void:
	_files["%s/%s.json" % [Golden.ROOT, name]] = Golden.text_of(Golden.normalized(data)).to_utf8_buffer()


func _add_json(path: String, data: Dictionary) -> void:
	_files[path] = (JSON.stringify(data, "", true) + "\n").to_utf8_buffer()


## 每個檔案的來源與指紋。核對時沿用原本記錄的提交。
func _add_manifest(commit: String, checking: bool) -> void:
	var samples: Dictionary = {}
	for name: String in Golden.sample_names():
		samples[name] = {
			"source_sha256": Golden.sha256(Golden.sample_bytes(name)),
			"expected_sha256": Golden.sha256(_files[Golden.SAVES.path_join(name + ".json")]),
		}
	var files: Dictionary = {}
	for path: String in _files:
		if path.get_base_dir() == Golden.ROOT:
			files[path.get_file()] = Golden.sha256(_files[path])
	if checking and FileAccess.file_exists(Golden.MANIFEST):
		commit = JSON.parse_string(FileAccess.get_file_as_string(Golden.MANIFEST))["source"]["tool_commit"]
	var manifest: Dictionary = {
		"source": {"formal_commit": BASELINE, "formal_sha256": SOURCE_SHA256, "formal_paths": SOURCES, "old_samples_sha256": OLD_SAMPLES_SHA256, "engine": ENGINE, "schema": SCHEMA, "tool": "tools/freeze_baseline.gd", "tool_commit": commit},
		"samples": samples,
		"files": files,
	}
	_files[Golden.MANIFEST] = (JSON.stringify(manifest, " ", true) + "\n").to_utf8_buffer()


# ---- 第 10 版正式樣本。全部由公開指令、真實劇情與談判推進，另有說明的除外。

func _write_samples() -> void:
	_add_sample("scouting", _game(42))
	for id: String in GoldenBaseline.PEOPLE:
		var other: String = GoldenBaseline.PEOPLE[1 - GoldenBaseline.PEOPLE.find(id)]
		var deals: Dictionary[int, Playthrough] = _deals(id)
		for share: int in GoldenBaseline.SHARES:
			_add_sample("ready_%s_%d" % [id, share], deals[share].session)
		# 談判桌上，已經有幾次回應。簽約之後也聽完當晚的劇情，並且和對手初次見面。
		var talks: GoldenScript = _script(7)
		talks.court(id)
		talks.negotiate(id)
		_add_sample("talks_%s" % id, talks.session)
		talks.seal(id)
		_add_sample("signed_%s" % id, talks.session)
		# 完整認識另一位、談到破裂，隔天以後再簽下這一位。
		var known: GoldenScript = _script(11)
		known.court(other)
		known.quarrel(other)
		known.session.end_day()
		known.court_and_sign(id)
		_add_sample("rival_known_%s" % id, known.session)
		var open: GoldenScript = _script(13)
		open.court(other)
		open.negotiate(other)
		open.court_and_sign(id)
		_add_sample("rival_open_%s" % id, open.session)
		# 每一種談判回應。先涵蓋全部種類，再讓其中一位成為對手。
		var wide: Array[GameSession] = _every_kind_of_talk(other, _files["%s/schema_%d_rival_open_%s.json" % [Golden.SAMPLES, SCHEMA, id]])
		for index: int in wide.size():
			_add_sample("talks_every_kind_%s_%d" % [other, index + 1], wide[index])
			var signer: GoldenScript = GoldenScript.new(_copy(wide[index]), _base.content.story)
			signer.court_and_sign(id)
			_add_sample("rival_every_kind_%s_%d" % [id, index + 1], signer.session)
		# 這位只見過並觀察過，另一位試演後談到一半中斷。主亂數已經離開初始狀態：正式規則不會抽取，因此由這裡抽取幾次。
		var explored: GoldenScript = _script(21)
		explored.play(id, Story.MEET)
		explored.play(id, Story.OBSERVE)
		explored.court(other)
		explored.negotiate(other)
		explored.session.end_talks(other)
		for roll: int in 5:
			explored.session.rng.roll(1, 6)
		_add_sample("random_moved_scouting_%s" % id, explored.session)
		explored.court_and_sign(id)
		explored.manage("varied", false, 1)
		_add_sample("random_moved_planning_%s" % id, explored.session)
		# 每次都說錯話，對方暫時不願意簽約，要重新拿出誠意。
		var refused_by: Playthrough = Playthrough.new(_base.content.story, _game(23), id, Playthrough.by_score(-1)).run()
		_add_sample("refused_%s" % id, refused_by.session)
		# 排程中，含有還沒執行的超額課程。
		var planning: GoldenScript = _script(9)
		planning.court_and_sign(id)
		planning.manage("varied", false, 2)
		planning._arrange(GoldenScript.plan_for("varied", 1, id))
		_add_sample("planning_%s" % id, planning.session)
		var report: GoldenScript = _script(32)
		report.court_and_sign(id)
		report._arrange(GoldenScript.plan_for("varied", 1, id))
		report.session.commit_week(report.session.state.plan)
		_add_sample("report_%s" % id, report.session)
		var finished: GoldenScript = _script(5)
		finished.court_and_sign(id)
		finished.manage("varied")
		_add_sample("finished_%s" % id, finished.session)
		# 只花錢不工作：第一次負債的救援期，以及破產。
		var spending: GoldenScript = _script(3)
		spending.court_and_sign(id)
		while StateAccess.debt_weeks(spending.session.state) == 0:
			spending.manage("spend", false, 1)
		_add_sample("debt_%s" % id, spending.session)
		spending.manage("spend")
		_add_sample("bankrupt_%s" % id, spending.session)
		# 只上最貴的課。江沐禾的創作一開始就接近 400，很快解鎖高階課程，因此第三週就破產。
		if id == "mu":
			var lavish: GoldenScript = GoldenScript.new(_copy(deals[GoldenBaseline.SHARES[0]].session), _base.content.story)
			lavish.seal(id)
			lavish.manage("lavish")
			if lavish.session.state.week >= 4 or not lavish.session.is_bankrupt():
				push_error("沒有提早破產")
			_add_sample("bankrupt_early_%s" % id, lavish.session)
	# 聽完開價就簽約，沒有任何提案。停在簽約的那一刻，還沒有聽到任何劇情。
	var opening: GoldenScript = _script(17)
	opening.court("mu")
	opening.session.open_talks("mu")
	opening.session.hear_terms("mu")
	opening.session.sign_artist("mu", StateAccess.talks(opening.session.state, "mu").offer())
	_add_sample("signed_at_opening", opening.session)
	# 最後一次提案被回絕，以原本的條件簽約。
	var refused: GoldenScript = _script(19)
	refused.court("yuan")
	refused.session.open_talks("yuan")
	refused.session.hear_terms("yuan")
	refused.session.propose("yuan", 85, StateAccess.talks(refused.session.state, "yuan").moves.size())
	refused.seal("yuan")
	_add_sample("signed_after_refusal", refused.session)
	# 能力即將到達上限。目前四週練不到上限，因此在開局時調低個人上限。
	var capped: GoldenScript = _script(42)
	StateAccess.potential(capped.session.state, "mu").caps["sing"] = StateAccess.potential(capped.session.state, "mu").start["sing"] + 20
	# 停在第一週之前，接著玩時才會先被上限截斷，再改為休息。
	capped.court_and_sign("mu")
	_add_sample("capped", capped.session)


## 以隨機的對話與提案談判，挑出最少幾局，合起來包含每一種談判步驟，而且最後還談得下去。已經出現在 other 樣本的步驟不必重複。
func _every_kind_of_talk(id: String, other: PackedByteArray) -> Array[GameSession]:
	var found: Array[GameSession] = []
	var missing: Dictionary[ContractTalks.Kind, bool] = {}
	for kind: ContractTalks.Kind in ContractTalks.KIND_IDS:
		missing[kind] = true
	for move: Dictionary in JSON.parse_string(other.get_string_from_utf8())["scouting"][id]["talks"]["moves"]:
		missing.erase(ContractTalks.KIND_IDS.find_key(move["kind"]))
	var routes: Array[GameSession] = []
	for route: int in 150:
		var session: GameSession = _talk_at_random(id, route)
		if StateAccess.talks(session.state, id).is_open():
			routes.append(session)
	while not missing.is_empty():
		var best: GameSession = null
		var most: int = 0
		for session: GameSession in routes:
			var kinds: Dictionary = {}
			for move: ContractTalks.Move in StateAccess.talks(session.state, id).moves:
				if missing.has(move.kind):
					kinds[move.kind] = true
			if kinds.size() > most:
				most = kinds.size()
				best = session
		if best == null:
			push_error("找不到包含 %s 的談判" % [missing.keys()])
			break
		found.append(best)
		for move: ContractTalks.Move in StateAccess.talks(best.state, id).moves:
			missing.erase(move.kind)
	return found


func _talk_at_random(id: String, route: int) -> GameSession:
	var rng: SeededRng = SeededRng.new(route)
	var journey: Playthrough = Playthrough.new(_base.content.story, _game(200 + route), id, [Playthrough.by_score(1), Playthrough.in_the_middle(), Playthrough.at_random(rng)][route % 3]).run()
	journey.policy = Playthrough.at_random(rng)
	for turn: int in 14:
		if not journey.talks().is_open():
			if journey.sit_down() != GameSession.Outcome.OK:
				journey.session.end_day()
				journey.session.visit(id)
			continue
		match rng.roll(0, 5):
			0, 1, 2:
				journey.propose(clampi(journey.talks().offer() + [-5, 5, 10, 15, 25][rng.roll(0, 4)], 50, 85))
			3:
				journey.play(Story.CONCERN)
			4:
				# 說明過培養方向之後，對方不會再先問理由，因此有一半的路線不說明。
				if route % 2:
					journey.play(Story.DIRECTION)
			5:
				journey.session.end_talks(id)
	return journey.session


## 寫出再讀回的另一局，兩邊互不影響。
func _copy(session: GameSession) -> GameSession:
	return SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session, SAVED_AT, GAME_VERSION))), _base.catalog).session


func _game(seed_value: int) -> GameSession:
	return GameSession.new_game(_base.catalog, seed_value)


func _script(seed_value: int) -> GoldenScript:
	return GoldenScript.new(_game(seed_value), _base.content.story)


## 每一種公司分成各一條真實路線，停在談妥而還沒簽約的時候。
func _deals(id: String) -> Dictionary[int, Playthrough]:
	var found: Dictionary[int, Playthrough] = {}
	var rng: SeededRng = SeededRng.new(1)
	for route: int in 250:
		if found.size() == GoldenBaseline.SHARES.size():
			break
		var choose: Callable = [Playthrough.by_score(1), Playthrough.in_the_middle()][route] if route < 2 else Playthrough.at_random(rng)
		var journey: Playthrough = Playthrough.new(_base.content.story, _game(100 + route), id, choose).run(route % 2 == 0)
		if journey.sit_down() != GameSession.Outcome.OK:
			continue
		journey.bargain()
		if journey.talks().is_open() and not found.has(journey.talks().offer()):
			found[journey.talks().offer()] = journey
	return found


func _add_sample(name: String, session: GameSession) -> void:
	_files["%s/schema_%d_%s.json" % [Golden.SAMPLES, SCHEMA, name]] = SaveEnvelope.pack(SCHEMA, SaveCodec.encode(session, SAVED_AT, GAME_VERSION))
