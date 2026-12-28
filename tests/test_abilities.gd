extends TestCase
## 六維能力：資料、等級、混合潛力的產生、隱藏資質與重現性。

const SAMPLES: int = 10000
const SIGNATURE: Dictionary[String, Array] = {"mu": ["sing", "create"], "yuan": ["act", "speech"]}
## 規格的範圍：初始值與潛力上限，順序同 Abilities.IDS。刻意不從資料讀取。
const RANGES: Dictionary[String, Array] = {
	"mu": [[300, 340, 880, 1000], [80, 200, 550, 850], [100, 220, 600, 880], [220, 320, 750, 980], [120, 240, 600, 900], [310, 390, 900, 1000]],
	"yuan": [[80, 220, 550, 880], [300, 340, 900, 1000], [100, 250, 600, 900], [240, 340, 800, 990], [240, 340, 800, 990], [150, 280, 650, 950]],
}
## 規格的資質機率。
const CHANCES: Dictionary[String, float] = {"ordinary": 0.45, "promising": 0.30, "rising": 0.15, "genius": 0.08, "legend": 0.02}
## 潛力落在範圍內的平均位置，0 為下緣、1 為上緣，由低資質到高資質。
const POSITIONS: Dictionary[String, float] = {"ordinary": 1.0 / 3.0, "promising": 0.5, "rising": 2.0 / 3.0, "genius": 0.8, "legend": 0.9}
## Linux 與 Windows 都必須得到的結果：種子 1 到 500 的全部內容。
const FINGERPRINT: String = "ed275c8fcd807be58dfea15935ae01a3dbee26d8e3f0f2c277c10745b1203fab"

var _content: ContentLoader = ContentLoader.load_all()
var _rules: Abilities = _content.catalog.abilities


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.ABILITIES_PATH))


func _generate(id: String, seed_value: int, rules: Abilities = _rules) -> Potential:
	return AbilityRules.generate(rules, _content.catalog.artists[id].template, seed_value, id)


func _describe(potential: Potential) -> Array:
	return [potential.generation, potential.aptitude, potential.start, potential.caps]


func test_six_abilities_in_the_radar_order() -> void:
	check_eq(Abilities.IDS, ["sing", "act", "dance", "charm", "speech", "create"] as Array[String], "順序與代號")
	check_eq(Abilities.IDS.map(func(id: String) -> String: return Abilities.NAMES[id]), ["歌藝", "演技", "舞藝", "魅力", "口才", "創作"], "名稱")
	for id: String in RANGES:
		var candidate: CandidateState = GameSession.new_game(_content.catalog, 7).state.candidates[id]
		check_eq([candidate.potential.start.keys(), candidate.potential.caps.keys()], [Abilities.IDS, Abilities.IDS], "%s 六項齊全" % id)


func test_every_grade_boundary() -> void:
	var expected: Dictionary[String, Array] = {
		"F": [0, 99], "E": [100, 199], "D": [200, 299], "C": [300, 399], "B": [400, 549],
		"A": [550, 699], "S": [700, 849], "SS": [850, 949], "SSS": [950, 1000],
	}
	for grade: String in expected:
		for value: int in expected[grade]:
			check_eq(AbilityRules.grade_of(_rules, value), grade, "能力 %d" % value)


## 六項並列時每格只有幾個像素寬，仍要畫得出來。
func test_meter_cells_are_drawable_at_any_width() -> void:
	for width: float in [60.0, 110.0, 180.0, 520.0]:
		for index: int in StatMeter.CELLS:
			var corners: PackedVector2Array = StatMeter.cell(index, Vector2(width, 28))
			check(corners[1].x - corners[0].x > width / StatMeter.CELLS * 0.3 and corners[2].x - corners[3].x > width / StatMeter.CELLS * 0.3, "寬 %d 的第 %d 格" % [width, index])


func test_training_never_passes_either_limit() -> void:
	for sample: Array in [[320, 12, 900, 100, 332], [895, 12, 900, 100, 900], [900, 12, 900, 100, 900], [995, 12, 1200, 100, 1000],
			[320, 12, 900, 150, 338], [320, 13, 900, 50, 326], [320, 12, 900, 0, 320]]:
		check_eq(AbilityRules.train(sample[0], 0, sample[1] * sample[3] * 100, [Vector2i(0, 100)] as Array[Vector2i], sample[2]).value, sample[4], "%d 加 %d，上限 %d，倍率 %d%%" % sample.slice(0, 4))


## 每一項都在規格範圍內，而且兩端都抽得到，沒有無法產生的區間。同時檢查資質比例與各資質的平均潛力。
func test_ten_thousand_new_people_follow_the_specification() -> void:
	for id: String in RANGES:
		var low: Array[int] = []
		var high: Array[int] = []
		low.resize(12)
		low.fill(Abilities.MAXIMUM + 1)
		high.resize(12)
		high.fill(-1)
		var counts: Dictionary[String, int] = {}
		var positions: Dictionary[String, float] = {}
		for seed_value: int in range(1, SAMPLES + 1):
			var potential: Potential = _generate(id, seed_value)
			var position: float = 0.0
			for index: int in Abilities.IDS.size():
				var start: int = potential.start[Abilities.IDS[index]]
				var cap: int = potential.caps[Abilities.IDS[index]]
				low[index * 2] = mini(low[index * 2], start)
				high[index * 2] = maxi(high[index * 2], start)
				low[index * 2 + 1] = mini(low[index * 2 + 1], cap)
				high[index * 2 + 1] = maxi(high[index * 2 + 1], cap)
				position += float(cap - RANGES[id][index][2]) / (RANGES[id][index][3] - RANGES[id][index][2]) / Abilities.IDS.size()
			counts[potential.aptitude] = counts.get(potential.aptitude, 0) + 1
			positions[potential.aptitude] = positions.get(potential.aptitude, 0.0) + position
		for index: int in Abilities.IDS.size():
			check_eq([low[index * 2], high[index * 2], low[index * 2 + 1], high[index * 2 + 1]], RANGES[id][index], "%s 的 %s 抽到的最小與最大值" % [id, Abilities.IDS[index]])
		check_eq(counts.size(), 5, "五種資質都出現")
		for aptitude: String in CHANCES:
			# 標準差最大約 0.5%，因此容許 2%。罕見的資質另外要求不超過一半的誤差。
			var share: float = counts[aptitude] / float(SAMPLES)
			check(absf(share - CHANCES[aptitude]) < minf(0.02, CHANCES[aptitude] / 2.0), "%s 的 %s 比例為 %.3f" % [id, aptitude, share])
			check(absf(positions[aptitude] / counts[aptitude] - POSITIONS[aptitude]) < 0.03, "%s 的 %s 平均潛力位置為 %.3f" % [id, aptitude, positions[aptitude] / counts[aptitude]])


## 不論資質高低，招牌能力都至少有 SS 或接近的潛力，初始值也明顯高於弱項。
func test_nobody_loses_what_they_are_known_for() -> void:
	for id: String in SIGNATURE:
		check_eq(_rules.templates[_content.catalog.artists[id].template].signature, Array(SIGNATURE[id], TYPE_STRING, "", null), "%s 的招牌能力" % id)
	for seed_value: int in range(1, 2001):
		var mu: Potential = _generate("mu", seed_value)
		var yuan: Potential = _generate("yuan", seed_value)
		check(mu.caps["sing"] >= 880 and mu.caps["create"] >= 900 and yuan.caps["act"] >= 900 and yuan.caps["speech"] >= 800, "種子 %d 的招牌潛力" % seed_value)
		check(mu.start["sing"] > mu.start["act"] and mu.start["create"] > mu.start["speech"] and yuan.start["act"] > yuan.start["sing"], "種子 %d 的招牌初始值" % seed_value)


func test_the_same_seed_always_gives_the_same_people() -> void:
	for seed_value: int in [0, 1, 42, -1, 1798000000000, 9223372036854775807]:
		var first: GameSession = GameSession.new_game(_content.catalog, seed_value)
		var second: GameSession = GameSession.new_game(ContentLoader.load_catalog().catalog, seed_value)
		for id: String in RANGES:
			check_eq(_describe(StateAccess.potential(first.state, id)), _describe(StateAccess.potential(second.state, id)), "種子 %d 的 %s" % [seed_value, id])


func test_different_seeds_give_different_people() -> void:
	for id: String in RANGES:
		var seen: Dictionary[int, bool] = {}
		for seed_value: int in 1000:
			var potential: Potential = _generate(id, seed_value)
			seen[hash([potential.start, potential.caps])] = true
		check_eq(seen.size(), 1000, "%s 的 1000 個相鄰種子" % id)


## 名單順序、其他人物與新增的人物，都不影響既有人物的結果。
func test_other_people_do_not_affect_the_result() -> void:
	var expected: GameSession = GameSession.new_game(_content.catalog, 42)
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	var extra: Catalog.Artist = Catalog.Artist.new()
	extra.id = "newcomer"
	extra.name = "測試用"
	extra.age = 20
	extra.template = "stage_actor"
	catalog.people.persons["newcomer"] = catalog.people.persons["mu"]
	catalog.artists = {"newcomer": extra, "yuan": catalog.artists["yuan"], "mu": catalog.artists["mu"]} as Dictionary[String, Catalog.Artist]
	var session: GameSession = GameSession.new_game(catalog, 42)
	for id: String in RANGES:
		check_eq(_describe(StateAccess.potential(session.state, id)), _describe(StateAccess.potential(expected.state, id)), id)
	check(_describe(StateAccess.potential(session.state, "newcomer")) != _describe(StateAccess.potential(expected.state, "yuan")), "同一種模板的兩個人各自產生")
	check_eq(session.rng.to_save(), expected.rng.to_save(), "不動用一般事件的亂數")


## 每一項各自抽取，因此其他能力的範圍或順序改變時，這一項的結果不變。
func test_each_ability_is_drawn_on_its_own() -> void:
	var data: Dictionary = _data()
	for template: Dictionary in data["templates"]:
		template["ranges"]["dance"] = {"start": [0, 500], "cap": [500, 1000]}
	var changed: Abilities = Abilities.from_data(data)
	for template: Abilities.Template in changed.templates.values():
		var spans: Dictionary[String, Abilities.Span] = {}
		for index: int in range(Abilities.IDS.size() - 1, -1, -1):
			spans[Abilities.IDS[index]] = template.spans[Abilities.IDS[index]]
		template.spans = spans
	for seed_value: int in 50:
		var before: Potential = _generate("mu", seed_value)
		var after: Potential = _generate("mu", seed_value, changed)
		check_eq(after.aptitude, before.aptitude, "資質")
		for ability: String in Abilities.IDS:
			if ability != "dance":
				check_eq([after.start[ability], after.caps[ability]], [before.start[ability], before.caps[ability]], "種子 %d 的 %s" % [seed_value, ability])


## 提高版本後新遊戲會不同，但同一局已決定的結果保存在狀態裡，不會重新計算。
func test_a_new_generation_only_affects_new_games() -> void:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	var session: GameSession = GameSession.new_game(catalog, 42)
	var before: Array = _describe(StateAccess.potential(session.state, "mu"))
	var text: String = JSON.stringify(SaveCodec.encode(session, 0, ""))
	catalog.abilities.generation = 2
	catalog.abilities.templates["songwriter"].spans["sing"].start_from = 1
	check(_describe(StateAccess.potential(GameSession.new_game(catalog, 42).state, "mu")) != before, "新遊戲使用新的規則")
	check_eq(_describe(StateAccess.potential(session.state, "mu")), before, "進行中的遊戲不變")
	check_eq(_describe(StateAccess.potential(SaveCodec.decode(JSON.parse_string(text), catalog).session.state, "mu")), before, "讀檔使用存檔的數值，不重新產生")


## 走完探索、試演、拜訪、換日、簽約與結算，先天條件都不變，也不修改共用的人物資料。
func test_nothing_in_the_game_draws_again() -> void:
	for id: String in RANGES:
		var session: GameSession = GameSession.new_game(_content.catalog, 42)
		var before: Dictionary = {}
		for each: String in RANGES:
			before[each] = _describe(StateAccess.potential(session.state, each)).duplicate(true)
		var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1)).run()
		journey.sit_down()
		check_eq(journey.sign(), GameSession.Outcome.OK, "簽約")
		check_eq(StateAccess.artist(session.state).abilities, StateAccess.potential(session.state, id).start, "簽約後的六項能力等於初始值")
		session.set_slot(0, "vocal")
		session.set_slot(1, "drama")
		var preview: WeekReport = session.preview(session.state.plan)
		session.commit_week(session.state.plan)
		check_eq([session.report(1).ability_gains, session.report(1).cash_end], [preview.ability_gains, preview.cash_end], "預覽等於結算")
		for each: String in RANGES:
			check_eq(_describe(StateAccess.potential(session.state, each)), before[each], "%s 的先天條件" % each)
			check_eq(_describe(StateAccess.potential(GameSession.new_game(_content.catalog, 42).state, each)), before[each], "共用資料沒有被改動")


func test_growth_stops_at_this_persons_cap() -> void:
	var session: GameSession = GameSession.new_game(_content.catalog, 42)
	Scout.sign(session, "mu")
	var cap: int = StateAccess.potential(session.state, "mu").caps["sing"]
	StateAccess.artist(session.state).abilities["sing"] = cap - 1
	for slot: int in [0, 1, 3]:
		session.set_slot(slot, "vocal")
	session.commit_week(session.state.plan)
	check_eq([StateAccess.artist(session.state).abilities["sing"], StateAccess.artist(session.state).rests["sing"]], [cap, 0], "停在這一局的上限")
	check_eq(session.state.ledger[1][3].reason, LedgerEntry.Reason.CAPPED, "之後的課改為免費休息")


## 固定的結果，用來發現引擎、平台或演算法造成的改變。刻意改變規則時必須提高 generation。
func test_results_are_identical_on_every_platform() -> void:
	var lines: PackedStringArray = []
	for seed_value: int in range(1, 501):
		for id: String in RANGES:
			var potential: Potential = _generate(id, seed_value)
			lines.append("%d,%s,%s,%s,%s" % [seed_value, id, potential.aptitude, ",".join(potential.start.values()), ",".join(potential.caps.values())])
	check_eq("\n".join(lines).sha256_text(), FINGERPRINT, "種子 1 到 500\n%s\n%s" % [lines[0], lines[1]])


func test_rejects_illegal_rules() -> void:
	check_eq(AbilitiesValidator.validate(_data(), ["songwriter", "stage_actor"]), PackedStringArray(), "正式資料")
	for sample: Array in [
		["機率不是 100", func(d: Dictionary) -> void: d["aptitudes"][0]["weight"] = 44.0, "100"],
		["資質重複", func(d: Dictionary) -> void: d["aptitudes"][1]["id"] = "ordinary", "重複"],
		["沒有抽取", func(d: Dictionary) -> void: d["aptitudes"][0]["rolls"] = 0.0, "rolls"],
		["抽取方式", func(d: Dictionary) -> void: d["aptitudes"][0]["keep"] = "middle", "keep"],
		["等級不從 0 開始", func(d: Dictionary) -> void: d["grades"][0]["from"] = 1.0, "由 0 開始"],
		["等級順序", func(d: Dictionary) -> void: d["grades"][2]["from"] = 50.0, "遞增"],
		["缺少一項能力", func(d: Dictionary) -> void: d["templates"][0]["ranges"].erase("dance"), "ranges"],
		["多出能力", func(d: Dictionary) -> void: d["templates"][0]["ranges"]["luck"] = {}, "ranges"],
		["範圍顛倒", func(d: Dictionary) -> void: d["templates"][0]["ranges"]["sing"]["start"] = [340.0, 300.0], "顛倒"],
		["超過最大值", func(d: Dictionary) -> void: d["templates"][0]["ranges"]["sing"]["cap"] = [880.0, 1001.0], "1000"],
		["初始值可能超過上限", func(d: Dictionary) -> void: d["templates"][0]["ranges"]["dance"]["start"] = [100.0, 601.0], "超過潛力上限"],
		["招牌能力不存在", func(d: Dictionary) -> void: d["templates"][0]["signature"] = ["luck"], "luck"],
		["招牌能力不夠突出", func(d: Dictionary) -> void: d["templates"][0]["signature"] = ["dance"], "保證不了"],
		["版本", func(d: Dictionary) -> void: d["generation"] = 0.0, "generation"],
		["缺少模板", func(d: Dictionary) -> void: d["templates"].remove_at(1), "stage_actor"],
		["多出欄位", func(d: Dictionary) -> void: d["note"] = "", "根節點"],
	]:
		var data: Dictionary = _data()
		sample[1].call(data)
		var errors: String = "；".join(AbilitiesValidator.validate(data, ["songwriter", "stage_actor"]))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors])
	check(not AbilitiesValidator.validate([], []).is_empty(), "根節點型別")
