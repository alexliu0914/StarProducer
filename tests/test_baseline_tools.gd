extends BaselineCase
## 對照工具本身可信：任何一處不同都會被發現，而且不能由不符合基準的程式產生預期結果。

const FOLDER: String = "user://test_baseline_tools"
const FILES: Array[String] = ["cases", "continuations", "damaged", "new_games", "runs", "screens"]

var _base: GoldenBaseline = GoldenBaseline.new()


func tear_down() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		_remove(FOLDER)


func _remove(path: String) -> void:
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for child: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(child))
	DirAccess.remove_absolute(path)


func test_each_kind_of_difference_is_reported() -> void:
	var original: Dictionary = {"a": [1.0, 2.0, {"b": "x", "c": null}], "d": {}, "e": true}
	check(Golden.differences(original, original.duplicate(true)).is_empty(), "相同")
	for sample: Array in [
		["缺少欄位", {"a": [1.0, 2.0, {"b": "x"}], "d": {}, "e": true}, "/a[2]/c：缺少"],
		["多出欄位", {"a": [1.0, 2.0, {"b": "x", "c": null}], "d": {"new": 1.0}, "e": true}, "/d/new：多出"],
		["數值", {"a": [1.0, 3.0, {"b": "x", "c": null}], "d": {}, "e": true}, "/a[1]："],
		["清單順序", {"a": [2.0, 1.0, {"b": "x", "c": null}], "d": {}, "e": true}, "/a[0]："],
		["清單長度", {"a": [1.0, 2.0], "d": {}, "e": true}, "/a：預期 3 項，實際 2 項"],
		["型別", {"a": ["1", 2.0, {"b": "x", "c": null}], "d": {}, "e": true}, "/a[0]："],
		["空物件與空清單", {"a": [1.0, 2.0, {"b": "x", "c": null}], "d": [], "e": true}, "/d："],
		["null 與 0", {"a": [1.0, 2.0, {"b": "x", "c": 0.0}], "d": {}, "e": true}, "/a[2]/c："],
		["布林與數字", {"a": [1.0, 2.0, {"b": "x", "c": null}], "d": {}, "e": 1.0}, "/e："],
	]:
		var found: PackedStringArray = Golden.differences(original, sample[1])
		check(not found.is_empty() and found[0].begins_with(sample[2]), "%s：%s" % [sample[0], found])
	check(not Golden.differences(null, {}).is_empty() and not Golden.differences({}, null).is_empty(), "讀不到內容時也不同")


## 在每一種凍結結果與每一份存檔中隨機挑選位置改動，每一次都必須被發現。
func test_any_changed_leaf_in_the_frozen_results_is_noticed() -> void:
	var rng: SeededRng = SeededRng.new(77)
	for name: String in FILES:
		_check_changes(Golden.read(name), rng, 150, name)
	for name: String in Golden.sample_names():
		_check_changes(JSON.parse_string(FileAccess.get_file_as_string(Golden.SAVES.path_join(name + ".json"))), rng, 4, name)


func _check_changes(data: Variant, rng: SeededRng, times: int, label: String) -> void:
	var missed: PackedStringArray = []
	for time: int in times:
		# 由最上層隨機往下走，在途中停下來改動。只複製走過的這一支，因此不必複製整份資料。
		var keys: Array = data.keys()
		var top: Variant = keys[rng.roll(0, keys.size() - 1)]
		var expected: Variant = data[top]
		var holder: Dictionary = {"value": expected.duplicate(true) if expected is Dictionary or expected is Array else expected}
		var parent: Variant = holder
		var key: Variant = "value"
		var path: String = str(top)
		while (parent[key] is Dictionary or parent[key] is Array) and not parent[key].is_empty() and rng.roll(0, 9) > 0:
			parent = parent[key]
			key = parent.keys()[rng.roll(0, parent.size() - 1)] if parent is Dictionary else rng.roll(0, parent.size() - 1)
			path += "/%s" % key
		var old: Variant = parent[key]
		var way: int = rng.roll(0, 2)
		if way == 0 and parent is Dictionary and parent.size() > 1:
			parent.erase(key)
		elif way == 1 and parent is Array and parent.size() > 1 and not Golden.differences(old, parent[(key + 1) % parent.size()]).is_empty():
			parent[key] = parent[(key + 1) % parent.size()]
			parent[(key + 1) % parent.size()] = old
		elif old is float:
			parent[key] = old + 1.0
		elif old is String:
			parent[key] = old + "!"
		elif old is bool:
			parent[key] = not old
		else:
			parent[key] = "changed"
		if Golden.differences({"value": expected}, holder).is_empty():
			missed.append(path)
	check(missed.is_empty(), "%s 沒有發現 %s" % [label, missed])


## 直接改動讀回的遊戲，確認擷取的內容真的來自遊戲，而且改變的部分都會被發現。
func test_changes_to_the_game_are_noticed() -> void:
	var name: String = "schema_10_rival_known_mu"
	var frozen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Golden.SAVES.path_join(name + ".json")))
	var outline: Dictionary = Golden.read("continuations")[name][0]["after"]
	var untouched: GameSession = _base.load_sample(name).session
	check(Golden.differences(outline, Golden.normalized(GoldenCapture.outline(untouched))).is_empty(), "沒有改動時相同")
	for change: Array in [
		["對手的標記遺失", func(session: GameSession) -> void: StateAccess.knowledge(session.state, "yuan").marks.clear()],
		["對手的情報遺失", func(session: GameSession) -> void: StateAccess.knowledge(session.state, "yuan").facts.clear()],
		["對手的事件遺失", func(session: GameSession) -> void: StateAccess.relationship(session.state, "yuan").events.clear()],
		["對手的談判遺失", func(session: GameSession) -> void: StateAccess.talks(session.state, "yuan").moves.clear()],
		["對手的拜訪遺失", func(session: GameSession) -> void: StateAccess.knowledge(session.state, "yuan").visits.clear()],
		["對手的揭露遺失", func(session: GameSession) -> void: StateAccess.knowledge(session.state, "yuan").revealed.clear()],
		["對手的天賦遺失", func(session: GameSession) -> void: StateAccess.knowledge(session.state, "yuan").known_traits.clear()],
		["對手的上限改變", func(session: GameSession) -> void: _raise_cap(session, "yuan")],
		["旗下的上限改變", func(session: GameSession) -> void: _raise_cap(session, "mu")],
		["忠誠度改變", func(session: GameSession) -> void: StateAccess.artist(session.state).loyalty += 1],
		["現金改變", func(session: GameSession) -> void: StateAccess.set_cash(session.state, StateAccess.cash(session.state) + 1)],
		["能力改變", func(session: GameSession) -> void: StateAccess.artist(session.state).abilities["dance"] += 1],
		["零頭改變", func(session: GameSession) -> void: StateAccess.artist(session.state).rests["dance"] += 1],
		["劇情遺失", func(session: GameSession) -> void: session.state.story.read.erase(session.state.story.read.keys()[0])],
		["事件順序改變", func(session: GameSession) -> void: StateAccess.relationship(session.state, "yuan").events.reverse()],
		["亂數前進一次", func(session: GameSession) -> void: session.rng.roll(1, 2)],
	]:
		var loaded: LoadResult = _base.load_sample(name)
		change[1].call(loaded.session)
		check(not Golden.differences(outline, Golden.normalized(GoldenCapture.outline(loaded.session))).is_empty(), "接續遊玩的對照發現%s" % change[0])
		check(not Golden.differences(frozen, _base.written_v10(loaded)).is_empty(), "存檔的對照發現%s" % change[0])


static func _raise_cap(session: GameSession, id: String) -> void:
	var changed: Potential = Potential.new()
	var original: Potential = StateAccess.potential(session.state, id)
	changed.generation = original.generation
	changed.aptitude = original.aptitude
	changed.start = original.start.duplicate()
	changed.caps = original.caps.duplicate()
	changed.caps["sing"] += 1
	StateAccess.set_potential(session.state, id, changed)


## 帳本的每一欄都有記錄，改動任何一欄都會被發現。
func test_every_ledger_column_is_compared() -> void:
	var names: Array = LedgerEntry.new().get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(field: Dictionary) -> String: return field["name"])
	var columns: Array = GoldenCapture.COLUMNS.duplicate()
	columns.sort()
	names.sort()
	check_eq(columns, names, "沒有遺漏的欄位")
	for column: String in GoldenCapture.COLUMNS:
		var session: GameSession = _base.load_sample("schema_10_report_mu").session
		var before: Dictionary = GoldenCapture.full(session)["ledger"]
		var entry: LedgerEntry = session.state.ledger[1][1]
		var value: Variant = entry.get(column)
		match column:
			"crossed":
				entry.crossed.append(Vector2i(1, 1))
			"formula":
				entry.formula = LedgerEntry.Formula.LEGACY
			_:
				entry.set(column, value + "x" if value is String else value + 1)
		check(GoldenCapture.full(session)["ledger"] != before, "發現 %s" % column)


## 讀檔時忘了還原主亂數的狀態、改用種子重建，正式流程看不出來，因此要有不在初始狀態的樣本。
func test_a_lost_random_state_is_noticed() -> void:
	for name: String in ["schema_10_random_moved_scouting_mu", "schema_10_random_moved_planning_yuan"]:
		var loaded: LoadResult = _base.load_sample(name)
		loaded.session.rng = SeededRng.new((loaded.session.rng.to_save()["seed"] as String).to_int())
		var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Golden.SAVES.path_join(name + ".json")))
		var found: PackedStringArray = Golden.differences(expected, _base.written_v10(loaded))
		check(found.size() == 1 and found[0].begins_with("/rng_state"), "%s：%s" % [name, found])


## 凍結的輸入本身有足夠的內容，不會因為案例是空的而通過。
func test_the_frozen_results_are_complete() -> void:
	var runs: Dictionary = Golden.read("runs")
	for id: String in GoldenBaseline.PEOPLE:
		for share: int in GoldenBaseline.SHARES:
			for style: String in GoldenScript.PLANS:
				var steps: Array = runs["%s_%d_%s" % [id, share, style]]
				var signed: Dictionary = steps.filter(func(step: Dictionary) -> bool: return step["do"] == "signed")[0]["after"]["signed"]
				check_eq([signed["id"], signed["contract"]["company_share"]], [id, float(share)], "簽下 %s，公司 %d%%" % [id, share])
				for step: Dictionary in steps:
					if step["do"] == "week":
						check(step["report"]["entries"].size() == 22 and step["report"]["entries"].all(func(row: String) -> bool: return row.count("|") == GoldenCapture.COLUMNS.size() - 1), "每週 22 筆、每筆欄位齊全")


func test_only_the_baseline_program_can_freeze() -> void:
	var tool: GDScript = load("res://tools/freeze_baseline.gd")
	var root: String = ProjectSettings.globalize_path("res://")
	check(tool.refusal(root, "4.7.3-stable (official) abc", 10).contains("引擎"), "其他引擎")
	check(tool.refusal(root, tool.ENGINE, 11).contains("存檔版本"), "其他存檔版本")
	check_eq([tool.BASELINE, tool.SCHEMA], ["e5a391d10fcb05bb8c9b0c783ddaad1aacf72f50", 10], "基準寫死在工具中")
	# 小型的假專案：與基準內容不同，因此拒絕。
	_write("src/a.gd", "1")
	_write("data/b.json", "2")
	_write("project.godot", "3")
	check(tool.refusal(FOLDER, tool.ENGINE, 10).contains("不同"), "其他正式程式")
	var paths: Array[String] = ["data", "project.godot", "scenes", "src"]
	var before: String = Golden.sha256_of_tree(FOLDER, paths)
	check_eq(Golden.sha256_of_tree(FOLDER, paths), before, "相同內容得到相同指紋")
	for change: Array in [["src/a.gd", "1 "], ["src/deep/new.gd", ""], ["data/b.json", "22"], ["scenes/c.tscn", "x"], ["src/.hidden", "x"]]:
		var path: String = FOLDER.path_join(change[0])
		var old: Variant = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else null
		_write(change[0], change[1])
		check(Golden.sha256_of_tree(FOLDER, paths) != before, "改變 %s" % change[0])
		if old == null:
			DirAccess.remove_absolute(path)
		else:
			_write(change[0], old)
		check_eq(Golden.sha256_of_tree(FOLDER, paths), before, "還原 %s" % change[0])
	_write("tests/other.gd", "x")
	check_eq(Golden.sha256_of_tree(FOLDER, paths), before, "其他資料夾不影響")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join(path).get_base_dir())
	var file: FileAccess = FileAccess.open(FOLDER.path_join(path), FileAccess.WRITE)
	file.store_string(text)
	file.close()
