extends BaselineCase
## 每一份正式樣本升級到第 10 版的結果，以及少見與不合法內容的判定，都必須與重構前的程式相同。

## 第 1 到 9 版的樣本由當時發布的程式寫出，第 10 版由凍結基準寫出。
const OLD_SAMPLES: int = 63
const NEW_SAMPLES: int = 55
## 凍結之後不可改變。重新凍結必須刻意修改這裡，審查時才看得到。
const MANIFEST_SHA256: String = "a98a3d99e1ef3c71eca07368291ca8c2fb5ae8a611ca527c58630f7a8ba68b97"
## 產生來源，見 tools/freeze_baseline.gd。
const SOURCE: Dictionary = {
	"formal_commit": "e5a391d10fcb05bb8c9b0c783ddaad1aacf72f50",
	"formal_sha256": "9e0bbf3e4162e51b4ff38bc51b539019a8cb378d4bc6ec02e37de524f2e57ce2",
	"formal_paths": ["data", "project.godot", "scenes", "src"],
	"old_samples_sha256": "d9d113ca77bd4530cd5b74e8e1b0c5a675006207dfae81ebd86ca9491b379d6e",
	"engine": "4.7.2-stable (official) ed1daf0bf",
	"schema": 10.0,
	"tool": "tools/freeze_baseline.gd",
}
const DIRECTORY: String = "user://test_baseline_saves"

var _base: GoldenBaseline = GoldenBaseline.new()


func tear_down() -> void:
	if DirAccess.dir_exists_absolute(DIRECTORY):
		for file: String in DirAccess.get_files_at(DIRECTORY):
			DirAccess.remove_absolute(DIRECTORY.path_join(file))
		DirAccess.remove_absolute(DIRECTORY)


## 清單、原始樣本與凍結結果必須一一對應，任何一個檔案被改寫、增加或刪除都會發現。
func test_every_file_matches_the_manifest() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Golden.MANIFEST))
	var names: Array[String] = Golden.sample_names()
	check_eq(names.filter(func(name: String) -> bool: return not name.begins_with("schema_10")).size(), OLD_SAMPLES, "第 1 到 9 版的樣本")
	check_eq(names.size(), OLD_SAMPLES + NEW_SAMPLES, "全部樣本")
	var listed: Array = manifest["samples"].keys()
	listed.sort()
	check_eq(listed, names, "清單與資料夾的樣本相同")
	for name: String in names:
		check_eq(Golden.sha256(Golden.sample_bytes(name)), manifest["samples"][name]["source_sha256"], "%s 的原始樣本沒有改變" % name)
		check_eq(Golden.sha256(FileAccess.get_file_as_bytes(Golden.SAVES.path_join(name + ".json"))), manifest["samples"][name]["expected_sha256"], "%s 的預期結果沒有改變" % name)
	check_eq(Array(DirAccess.get_files_at(Golden.SAVES)).size(), names.size(), "沒有多出來的預期結果")
	var files: Array = Array(DirAccess.get_files_at(Golden.ROOT)).filter(func(file: String) -> bool: return file != "manifest.json")
	files.sort()
	var recorded: Array = manifest["files"].keys()
	recorded.sort()
	check_eq(files, recorded, "清單與資料夾的凍結結果相同")
	for file: String in recorded:
		check_eq(Golden.sha256(FileAccess.get_file_as_bytes(Golden.ROOT.path_join(file))), manifest["files"][file], "%s 沒有改變" % file)
	check_eq(Golden.sha256(FileAccess.get_file_as_bytes(Golden.MANIFEST)), MANIFEST_SHA256, "清單沒有改變")
	var source: Dictionary = manifest["source"].duplicate()
	check_eq((source["tool_commit"] as String).length(), 40, "產生工具的提交")
	source.erase("tool_commit")
	same(SOURCE, source, "產生來源")
	check_eq(Golden.old_samples_sha256(), SOURCE["old_samples_sha256"], "第 1 到 9 版的正式樣本沒有改變")
	var different: Dictionary = {}
	for name: String in names:
		different[manifest["samples"][name]["source_sha256"]] = true
	check_eq(different.size(), names.size(), "沒有內容相同的樣本")


## 升級步驟的直接輸出，以及讀檔之後再寫出的內容，都與凍結結果逐欄相同。
func test_every_sample_upgrades_to_the_frozen_result() -> void:
	var versions: Dictionary[int, int] = {}
	for name: String in Golden.sample_names():
		var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(Golden.SAVES.path_join(name + ".json")))
		var envelope: SaveEnvelope = SaveEnvelope.unpack(Golden.sample_bytes(name), SaveMigrations.CURRENT_SCHEMA)
		if not check_that(expected is Dictionary and expected.size() == 16 and envelope.status == LoadResult.Status.LOADED, "%s 讀得到" % name):
			continue
		versions[envelope.schema] = versions.get(envelope.schema, 0) + 1
		same(expected, _base.upgrade(envelope.body, envelope.schema), "%s 升級後" % name)
		var loaded: LoadResult = _base.load_sample(name)
		if check_that(loaded.session != null, "%s 通過完整檢查 %s" % [name, loaded.errors]):
			same(expected, _base.written_v10(loaded), "%s 讀檔再寫出" % name)
	check_eq(versions, {1: 6, 2: 1, 3: 4, 4: 15, 5: 7, 6: 8, 7: 8, 8: 7, 9: 7, 10: NEW_SAMPLES} as Dictionary[int, int], "每一版的樣本數量")


## 經由正式的存檔槽讀取檔案，再存成目前的版本並讀回。
func test_every_sample_loads_from_a_slot() -> void:
	var store: SaveStore = SaveStore.new(DIRECTORY)
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	for name: String in Golden.sample_names():
		var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(Golden.SAVES.path_join(name + ".json")))
		var file: FileAccess = FileAccess.open(store.path(SaveStore.Slot.MANUAL_1), FileAccess.WRITE)
		file.store_buffer(Golden.sample_bytes(name))
		file.close()
		var loaded: LoadResult = store.load_slot(SaveStore.Slot.MANUAL_1, _base.catalog)
		if not check_that(loaded.status == LoadResult.Status.LOADED and loaded.schema == int(name.get_slice("_", 1)), "%s 由存檔槽讀取" % name):
			continue
		check_eq(store.save(SaveStore.Slot.MANUAL_2, loaded.session).status, SaveResult.Status.SAVED, "%s 存檔" % name)
		var again: Dictionary = _base.written_v10(store.load_slot(SaveStore.Slot.MANUAL_2, _base.catalog))
		again["saved_at"] = expected["saved_at"]
		again["game_version"] = expected["game_version"]
		same(expected, again, "%s 存檔再讀回" % name)


func test_unusual_and_illegal_content_gets_the_same_verdict() -> void:
	var actual: Dictionary = _base.judge_cases()
	compare("cases", actual, GoldenCases.all().size())
	var kinds: Dictionary[String, Array] = {GoldenCases.RARE: [], GoldenCases.ILLEGAL: [], GoldenCases.TOLERATED: [], GoldenCases.GAP: []}
	var statuses: Dictionary[String, bool] = {}
	for name: String in actual:
		var status: String = actual[name]["status"]
		statuses[status] = true
		kinds[actual[name]["kind"]].append(status == "LOADED")
	# 性質由人判斷，與程式的判定互相核對。已知缺口目前都接受，日後要改變必須另外決定。
	check_eq([kinds[GoldenCases.RARE].count(false), kinds[GoldenCases.ILLEGAL].count(true), kinds[GoldenCases.TOLERATED].count(false), kinds[GoldenCases.GAP].count(false)], [0, 0, 0, 0], "只有不合法的內容被拒絕")
	check_eq(kinds.values().map(func(list: Array) -> int: return list.size()), [30, 91, 4, 12], "每一種性質的案例數量")
	# 拒絕的方式決定玩家的原檔會不會被保護，因此分別記錄。
	check(statuses.has_all(["LOADED", "DAMAGED", "MIGRATION_FAILED", "INCOMPATIBLE_CATALOG"]) and statuses.size() == 4, "涵蓋的結果 %s" % [statuses.keys()])


## 對手保有完整了解的樣本真的有內容，否則升級時遺失也看不出來。
func test_the_rival_samples_are_not_empty() -> void:
	for sample: Array in [["schema_10_rival_known_mu", "yuan", "broke"], ["schema_10_rival_known_yuan", "mu", "broke"], ["schema_10_rival_open_mu", "yuan", ""], ["schema_10_rival_open_yuan", "mu", ""]]:
		var body: Dictionary = JSON.parse_string(Golden.sample_bytes(sample[0]).get_string_from_utf8())
		var rival: Dictionary = body["scouting"][sample[1]]
		check_eq(body["rival_id"], sample[1], "%s 的對手" % sample[0])
		check("auditioned" in rival["marks"] and not rival["revealed"].is_empty() and not rival["facts"].is_empty() and rival["relationship"]["events"].size() > 2 and rival["visits"].size() > 1, "%s 有完整的探索紀錄" % sample[0])
		check(rival["talks"]["moves"].size() > 2 and (sample[2].is_empty() or rival["talks"]["moves"][-1]["kind"] == sample[2]), "%s 有談判紀錄" % sample[0])


## 第 10 版樣本涵蓋每一種談判步驟，而且談判中的人物與對手都有。只在初次見面之後認識的對手也有。
func test_the_new_samples_cover_every_state() -> void:
	var kinds: Dictionary[String, Dictionary] = {"talking": {}, "rival": {}}
	var phases: Dictionary = {}
	var met_only: Dictionary = {}
	for name: String in Golden.sample_names():
		if not name.begins_with("schema_10"):
			continue
		var body: Dictionary = JSON.parse_string(Golden.sample_bytes(name).get_string_from_utf8())
		phases["%s %s" % [body["phase"], body["roster"][0]["id"] if body["roster"] else ""]] = true
		for id: String in body["scouting"]:
			var person: Dictionary = body["scouting"][id]
			for move: Dictionary in person["talks"]["moves"]:
				kinds["rival" if body["rival_id"] == id else "talking"][move["kind"]] = true
			if body["rival_id"] == id and person["marks"] == ["met"] and person["visits"].is_empty():
				met_only[id] = true
	check_eq([kinds["talking"].size(), kinds["rival"].size()], [ContractTalks.KIND_IDS.size(), ContractTalks.KIND_IDS.size()], "每一種談判步驟：%s" % [kinds])
	check(phases.has_all(["scouting ", "planning mu", "planning yuan", "report mu", "report yuan", "finished mu", "finished yuan"]), "兩位人物的每個階段 %s" % [phases.keys()])
	check_eq(met_only.size(), 2, "兩位都有只在簽約後才初次見面的情況")
