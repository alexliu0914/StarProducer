extends TestCase
## 天賦與特質：資料、抽取、成長倍率、零頭、揭露與資訊隔離。

const CORES: Dictionary[String, Array] = {"mu": ["born_voice", "writing_spark"], "yuan": ["immersion", "quick_wit"]}
## 規格的數量與機率，刻意不從資料讀取。
const POOL: Dictionary[String, int] = {"common": 12, "fine": 10, "rare": 8, "epic": 6, "legendary": 6}
const CHANCES: Dictionary[String, float] = {"common": 0.5, "fine": 0.3, "rare": 0.15, "epic": 0.04, "legendary": 0.01}
const SAMPLES: int = 10000
## Linux 與 Windows 都必須得到的結果：種子 1 到 500 的全部天賦。
const FINGERPRINT: String = "a72756f48e2df56a3ce65044fe8ad0e365562d9af3438b8d891754f0d9b24293"

var _content: ContentLoader = ContentLoader.load_all()
var _rules: Traits = _content.catalog.traits


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.TRAITS_PATH))


func _generate(id: String, seed_value: int, rules: Traits = _rules) -> TraitSet:
	return TraitRules.generate(rules, _content.catalog.artists[id].core_traits, seed_value, id)


func _describe(traits: TraitSet) -> Array:
	return [traits.generation, traits.cores, traits.positives, traits.negative]


func _lesson(ability: String, order: int = 1, value: int = 320, switched: bool = false, streak: bool = false, tired: bool = false) -> TraitRules.Lesson:
	var result: TraitRules.Lesson = TraitRules.Lesson.new()
	result.ability = ability
	result.order = order
	result.value = value
	result.is_switched = switched
	result.is_streak = streak
	result.is_tired = tired
	return result


## 指定天賦的已簽約遊戲。positives 與 negative 不影響歌藝、演技時，等同只有核心天賦。
func _signed(id: String, positives: Array[String] = ["ideas", "camera_ease"], negative: String = "stiff", cores: Array[String] = []) -> GameSession:
	var session: GameSession = Baseline.new_game(_content.catalog, 42)
	var traits: TraitSet = TraitSet.new()
	traits.generation = 1
	traits.cores = cores if not cores.is_empty() else _content.catalog.artists[id].core_traits.duplicate()
	traits.positives = positives
	traits.negative = negative
	StateAccess.set_traits(session.state, id, traits)
	Scout.sign(session, id)
	return session


func _train(session: GameSession, slots: Dictionary[int, String]) -> void:
	for slot: int in slots:
		check_eq(session.set_slot(slot, slots[slot]), GameSession.Outcome.OK, "排入 %s" % slots[slot])
	session.commit_week(session.state.plan)


func test_the_pool_has_the_agreed_size() -> void:
	for rarity: String in POOL:
		check_eq(TraitRules.candidates(_rules, Traits.Kind.POSITIVE, rarity, []).size(), POOL[rarity], "%s 的數量" % rarity)
	check_eq(TraitRules.candidates(_rules, Traits.Kind.NEGATIVE, "", []).size(), 12, "負面特質")
	var effects: Dictionary[String, String] = {}
	var icons: Dictionary[String, String] = {}
	for item: Traits.Trait in _rules.all.values():
		var words: String = "\n".join(TraitWords.effects(_content.catalog, item))
		check(not effects.has(words), "%s 與 %s 的效果完全相同" % [item.name, effects.get(words, "")])
		effects[words] = item.name
		var icon: String = "%d %s %s" % [item.kind, item.rarity, item.icon]
		check(TraitIcon.MOTIFS.has(item.icon) and not icons.has(icon), "%s 的圖示與 %s 相同或不存在" % [item.name, icons.get(icon, "")])
		icons[icon] = item.name


func test_core_traits_match_the_specification() -> void:
	for sample: Array in [["mu", "天生好嗓", "sing", 20], ["mu", "創作靈感", "create", 25], ["yuan", "沉浸式演技", "act", 25], ["yuan", "臨場反應", "speech", 20]]:
		var found: Array = _content.catalog.artists[sample[0]].core_traits.filter(func(id: String) -> bool: return _rules.all[id].name == sample[1])
		check_eq(found.size(), 1, "%s 有 %s" % [sample[0], sample[1]])
		for ability: String in Abilities.IDS:
			check_eq(TraitRules.bonus(_rules.all[found[0]], _lesson(ability)), sample[3] if ability == sample[2] else 0, "%s 對 %s" % [sample[1], ability])


## 每人兩項核心、兩項不同的正面天賦、一項負面特質，沒有任何互斥。稀有度依設定的比例，不受資質影響。
func test_ten_thousand_people_follow_the_rules() -> void:
	for id: String in CORES:
		var drawn: Dictionary[String, int] = {}
		var rarities: Dictionary[String, int] = {}
		var lucky: Array[int] = [0, 0]
		for seed_value: int in range(1, SAMPLES + 1):
			var traits: TraitSet = _generate(id, seed_value)
			var ids: Array[String] = traits.ids()
			var legends: int = 0
			check_eq(traits.cores, _content.catalog.artists[id].core_traits, "核心固定")
			if ids.size() != 5 or ids.any(func(each: String) -> bool: return ids.count(each) > 1 or ids.any(func(other: String) -> bool: return _rules.are_conflicting(each, other))):
				check(false, "%s 種子 %d 重複或互斥 %s" % [id, seed_value, ids])
			for positive: String in traits.positives:
				rarities[_rules.all[positive].rarity] = rarities.get(_rules.all[positive].rarity, 0) + 1
				legends += int(_rules.all[positive].rarity == "legendary")
			lucky[0] += int(legends > 0)
			lucky[1] += int(legends == 2)
			for each: String in ids:
				drawn[each] = drawn.get(each, 0) + 1
		for rarity: String in CHANCES:
			var share: float = rarities[rarity] / float(SAMPLES * 2)
			check(absf(share - CHANCES[rarity]) < minf(0.012, CHANCES[rarity] * 0.35), "%s 的 %s 為 %.4f" % [id, rarity, share])
		check(absf(lucky[0] / float(SAMPLES) - 0.0199) < 0.006 and lucky[1] < 8, "%s 至少一個傳奇 %d 次，兩個 %d 次" % [id, lucky[0], lucky[1]])
		for item: Traits.Trait in _rules.all.values():
			var is_possible: bool = item.id in CORES[id] or item.kind != Traits.Kind.CORE and not CORES[id].any(func(core: String) -> bool: return _rules.are_conflicting(core, item.id))
			check_eq(drawn.has(item.id), is_possible, "%s 是否會出現 %s" % [id, item.name])


func test_core_personality_is_never_contradicted() -> void:
	for sample: Array in [["mu", ["shaky_pitch", "uninspired"]], ["yuan", ["tongue_tied", "stage_fright"]]]:
		var cores: Array[String] = _content.catalog.artists[sample[0]].core_traits
		var allowed: Array[String] = TraitRules.candidates(_rules, Traits.Kind.NEGATIVE, "", cores)
		check_eq(allowed.size(), 10, "%s 還有 10 種負面特質" % sample[0])
		for id: String in sample[1]:
			check(not id in allowed, "%s 不會有 %s" % [sample[0], _rules.all[id].name])


func test_the_same_seed_gives_the_same_traits_everywhere() -> void:
	var lines: PackedStringArray = []
	for seed_value: int in range(1, 501):
		for id: String in CORES:
			lines.append("%d,%s,%s" % [seed_value, id, ",".join(_generate(id, seed_value).ids())])
	check_eq("\n".join(lines).sha256_text(), FINGERPRINT, "種子 1 到 500\n%s\n%s" % [lines[0], lines[1]])
	for seed_value: int in [0, -1, 9223372036854775807]:
		check_eq(_describe(_generate("mu", seed_value)), _describe(_generate("mu", seed_value, Traits.from_data(_data()))), "種子 %d" % seed_value)


## 資料的排列、名單順序與其他人物都不影響結果，天賦也不改變六維能力與資質。
func test_nothing_else_affects_the_draw() -> void:
	var data: Dictionary = _data()
	(data["traits"] as Array).reverse()
	var reordered: Traits = Traits.from_data(data)
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.artists = {"yuan": catalog.artists["yuan"], "mu": catalog.artists["mu"]} as Dictionary[String, Catalog.Artist]
	for seed_value: int in range(1, 201):
		for id: String in CORES:
			check_eq(_describe(_generate(id, seed_value, reordered)), _describe(_generate(id, seed_value)), "資料順序，種子 %d" % seed_value)
	var first: GameSession = GameSession.new_game(_content.catalog, 42)
	var second: GameSession = GameSession.new_game(catalog, 42)
	for id: String in CORES:
		check_eq(_describe(StateAccess.traits(second.state, id)), _describe(StateAccess.traits(first.state, id)), "%s 名單順序" % id)
		var potential: Potential = AbilityRules.generate(_content.catalog.abilities, _content.catalog.artists[id].template, 42, id)
		check_eq([StateAccess.potential(first.state, id).start, StateAccess.potential(first.state, id).caps, StateAccess.potential(first.state, id).aptitude], [potential.start, potential.caps, potential.aptitude], "%s 的能力與資質不變" % id)
	check_eq(first.rng.to_save(), SeededRng.new(42).to_save(), "不動用一般事件的亂數")


## 每一種條件都只在該生效的時候生效。
func test_every_condition() -> void:
	for sample: Array in [
		["diligent", _lesson("dance", 2), 0], ["diligent", _lesson("dance", 3), 5],
		["good_memory", _lesson("sing", 1), 10], ["good_memory", _lesson("sing", 2), 0],
		["slow_starter", _lesson("act", 2), -12], ["slow_starter", _lesson("act", 3), 0],
		["adaptable", _lesson("act", 2, 320, true), 5], ["adaptable", _lesson("act", 2), 0],
		["one_track", _lesson("act", 2, 320, true), -15], ["one_track", _lesson("act", 1), 0],
		["one_take", _lesson("sing", 2, 320, false, true), 25], ["one_take", _lesson("sing", 2), 0],
		["distracted", _lesson("sing", 1, 320, false, false, true), -20], ["distracted", _lesson("sing"), 0],
		["mimic", _lesson("sing", 1, 399), 10], ["mimic", _lesson("sing", 1, 400), 0],
		["perfectionist", _lesson("sing", 1, 399), 0], ["perfectionist", _lesson("sing", 1, 400), -10],
		["coordinated", _lesson("act"), 6], ["coordinated", _lesson("sing"), 0],
	]:
		check_eq(TraitRules.bonus(_rules.all[sample[0]], sample[1]), sample[2], "%s 第 %d 堂 %s，能力 %d" % [_rules.all[sample[0]].name, sample[1].order, sample[1].ability, sample[1].value])


## 一堂課的情況由這週已經執行的紀錄決定，休息與打工不算課。
func test_lessons_are_read_from_the_real_week() -> void:
	var session: GameSession = _signed("mu")
	_train(session, {0: "vocal", 1: "vocal", 3: "drama", 4: "shift", 6: "drama", 7: "vocal"})
	var entries: Array[LedgerEntry] = []
	var seen: Array[Array] = []
	for entry: LedgerEntry in session.state.ledger[1]:
		if entry.stat:
			var lesson: TraitRules.Lesson = TraitRules.lesson(entries, entry.stat, entry.ability_before, false)
			seen.append([lesson.order, lesson.is_switched, lesson.is_streak])
		entries.append(entry)
	check_eq(seen, [[1, false, false], [2, false, true], [3, true, false], [4, false, false], [5, true, false]] as Array[Array], "順序、換課與連續")


func test_bonuses_add_up_and_stay_within_limits() -> void:
	var traits: TraitSet = TraitSet.new()
	for sample: Array in [
		[["born_voice", "writing_spark"], ["ideas", "supple"], "camera_shy", 120],
		[["born_voice", "writing_spark"], ["steady_pitch", "sensitive"], "nervous", 115],
		[["born_voice", "writing_spark"], ["heavenly_voice", "stage_king"], "stiff", 180],
		[["born_voice", "writing_spark"], ["heavenly_voice", "absolute_pitch"], "stiff", 180],
		[["quick_wit", "writing_spark"], ["ideas", "supple"], "shaky_pitch", 85],
	]:
		traits.cores.assign(sample[0])
		traits.positives.assign(sample[1])
		traits.negative = sample[2]
		check_eq(TraitRules.percent(_rules, traits, _lesson("sing")), sample[3], "%s" % [sample.slice(0, 3)])
	var harsh: Traits = Traits.from_data(_data())
	harsh.all["shaky_pitch"].effects[0].percent = -95
	check_eq(TraitRules.percent(harsh, traits, _lesson("sing")), 60, "最低 60%")


## 12 點乘 105% 是 12.6 點：先得 12、留 0.6，下一次得 13、留 0.2。長期累積與直接相乘完全相同。
func test_small_bonuses_are_never_lost() -> void:
	var first: AbilityRules.Growth = _train_once(320, 0, 12, 105, 900)
	var second: AbilityRules.Growth = _train_once(first.value, first.rest, 12, 105, 900)
	check_eq([first.value, first.rest, second.value, second.rest], [332, 600000, 345, 200000], "規格的例子")
	for percent: int in [60, 88, 97, 100, 103, 105, 125, 180]:
		for gain: int in [6, 12]:
			var growth: AbilityRules.Growth = AbilityRules.Growth.new()
			for lesson: int in 50:
				growth = _train_once(growth.value, growth.rest, gain, percent, 1000)
			var exact: int = mini(50 * gain * percent, 100000)
			@warning_ignore("integer_division")
			check_eq([growth.value, growth.rest], [exact / 100, exact % 100 * 10000 if exact < 100000 else 0], "%d 點 %d%% 上 50 堂" % [gain, percent])


func _train_once(value: int, rest: int, gain: int, percent: int, cap: int) -> AbilityRules.Growth:
	return AbilityRules.train(value, rest, gain * percent * 100, [Vector2i(0, 100)] as Array[Vector2i], cap)


## 到達上限後零頭歸零，之後也不再囤積。
func test_no_growth_is_hoarded_at_the_cap() -> void:
	for sample: Array in [[895, 900000, 900], [899, 990000, 900], [900, 0, 900], [880, 0, 893]]:
		var growth: AbilityRules.Growth = _train_once(sample[0], sample[1], 12, 125, sample[2])
		check_eq([growth.value, growth.rest], [sample[2], 0], "由 %d、零頭 %d 開始" % [sample[0], sample[1]])
	var session: GameSession = _signed("mu")
	StateAccess.artist(session.state).abilities["sing"] = 899
	_train(session, {0: "vocal", 1: "vocal"})
	check_eq([StateAccess.artist(session.state).abilities["sing"], StateAccess.artist(session.state).rests["sing"]], [900, 0], "正式結算")


## 各能力的零頭互不影響，休息、打工、取消排程與預覽都不會產生零頭。
func test_rests_only_come_from_lessons() -> void:
	var session: GameSession = _signed("mu")
	session.set_slot(0, "vocal")
	for repeat: int in 5:
		session.preview(session.state.plan)
	session.set_slot(0, "rest")
	check_eq(StateAccess.artist(session.state).rests.values().max(), 0, "預覽與取消")
	_train(session, {0: "vocal", 1: "drama", 3: "shift", 4: "rehearse"})
	check_eq([StateAccess.artist(session.state).rests["sing"], StateAccess.artist(session.state).rests["act"]], [400000, 400000], "歌藝 320：12 × 100% × 120% = 14.4，演技 180：12 × 120% = 14.4")
	session.close_report()
	var before: Dictionary[String, int] = StateAccess.artist(session.state).rests.duplicate()
	_train(session, {0: "shift", 1: "rehearse"})
	check_eq(StateAccess.artist(session.state).rests, before, "沒有上課的一週")
	session.close_report()
	StateAccess.artist(session.state).fatigue = 90
	_train(session, {0: "vocal"})
	check_eq([session.state.ledger[3][0].action_id, session.state.ledger[3][0].effect, StateAccess.artist(session.state).rests], ["rest", 0, before], "強制休息沒有成長")


## 疲勞先讓基礎成長減半，再乘上倍率。
func test_fatigue_halves_before_the_bonus() -> void:
	for sample: Array in [[49, 334, 400000], [50, 327, 200000]]:
		var session: GameSession = _signed("mu")
		StateAccess.artist(session.state).fatigue = sample[0]
		_train(session, {0: "vocal"})
		check_eq([session.state.ledger[1][0].ability_after, session.state.ledger[1][0].rest], [sample[1], sample[2]], "疲勞 %d" % sample[0])


## 預覽不改變任何正式狀態，結果與正式結算逐欄相同，包含零頭與揭露進度的來源。
func test_preview_equals_the_real_week() -> void:
	for seed_value: int in range(1, 13):
		for id: String in CORES:
			var session: GameSession = GameSession.new_game(_content.catalog, seed_value)
			Scout.sign(session, id)
			for week: int in 3:
				for slot: int in [0, 1, 3, 4, 6, 9, 12, 13]:
					session.set_slot(slot, ["vocal", "drama", "vocal", "shift"][(slot + week) % 4])
				var before: Dictionary = SaveCodec.encode(session, 0, "")
				var preview: WeekReport = session.preview(session.state.plan)
				check_eq(SaveCodec.encode(session, 0, ""), before, "預覽不改變狀態")
				session.commit_week(session.state.plan)
				var real: WeekReport = session.report(session.state.week)
				check_eq([preview.ability_gains, preview.cash_end, preview.entries.map(_numbers)], [real.ability_gains, real.cash_end, real.entries.map(_numbers)], "種子 %d %s 第 %d 週" % [seed_value, id, week + 1])
				session.close_report()


func _numbers(entry: LedgerEntry) -> Array:
	return [entry.ability_before, entry.ability_after, entry.effect, entry.rest, entry.fatigue_after]


## 試演得知一項核心，簽約得知第二項，其餘三項要在訓練中發揮作用才會發現。
func test_traits_are_revealed_step_by_step() -> void:
	for id: String in CORES:
		var session: GameSession = GameSession.new_game(_content.catalog, 42)
		var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1))
		journey.play(Story.MEET)
		journey.play(Story.OBSERVE)
		session.end_day()
		session.visit(id)
		journey.play(Story.TALK)
		check_eq([session.known_traits(id).size(), session.unknown_trait_count(id)], [0, 5], "%s 試演前什麼都不知道" % id)
		journey.play(Story.AUDITION)
		check_eq(session.known_traits(id).map(func(item: Traits.Trait) -> String: return item.id), [CORES[id][0]], "%s 試演" % id)
		journey.play(Story.AUDITION)
		check_eq(session.known_traits(id).size(), 1, "重看試演不會多得")
		Scout.deal(session, id)
		check_eq(session.known_traits(id).map(func(item: Traits.Trait) -> String: return item.id), CORES[id], "%s 簽約" % id)
		check_eq(session.unknown_trait_count(id), 3, "其餘三項仍未知")
		check_eq(session.known_traits(session.other_artist(id)).size(), 0, "另一位的天賦沒有揭露")


func test_training_reveals_a_trait_after_it_has_worked_enough() -> void:
	var session: GameSession = _signed("mu", ["steady_pitch", "supple"], "nervous")
	_train(session, {0: "vocal", 3: "vocal"})
	var candidate: CandidateState = StateAccess.knowledge(session.state, "mu")
	check_eq([candidate.trait_progress, session.known_traits("mu").size()], [{"steady_pitch": 2, "nervous": 1} as Dictionary[String, int], 2], "穩定音準兩次，緊張只在第一堂")
	session.close_report()
	session.set_slot(0, "vocal")
	session.preview(session.state.plan)
	check_eq(StateAccess.knowledge(session.state, "mu").trait_progress["steady_pitch"], 2, "預覽不推進揭露")
	session.commit_week(session.state.plan)
	candidate = StateAccess.knowledge(session.state, "mu")
	check(candidate.known_traits.has("steady_pitch") and not candidate.trait_progress.has("steady_pitch"), "第三次發揮作用後揭露")
	check_eq(candidate.trait_progress, {"nervous": 2} as Dictionary[String, int], "其他天賦各自計算")
	check(not candidate.known_traits.has("supple"), "沒有舞蹈課就不會發現肢體柔軟")
	session.close_report()
	_train(session, {0: "vocal"})
	check_eq(session.known_traits("mu").map(func(item: Traits.Trait) -> String: return item.id), ["born_voice", "writing_spark", "steady_pitch", "nervous"], "依得知的先後排列，不重複")


## 已經到達上限時看不出天賦有沒有作用，因此不會揭露。
func test_a_capped_ability_teaches_nothing() -> void:
	var session: GameSession = _signed("mu", ["steady_pitch", "supple"], "stiff")
	StateAccess.artist(session.state).abilities["sing"] = 900
	_train(session, {0: "vocal", 1: "vocal", 3: "vocal", 4: "vocal"})
	check(StateAccess.knowledge(session.state, "mu").trait_progress.is_empty(), "沒有進度")


## 天賦還沒揭露時照常生效。
func test_hidden_traits_already_work() -> void:
	var session: GameSession = _signed("mu", ["absolute_pitch", "supple"], "stiff")
	_train(session, {0: "vocal"})
	check_eq([session.state.ledger[1][0].effect, session.unknown_trait_count("mu")], [150, 3], "倍率已包含絕對音感")


## 線索與劇情不可寫出任何天賦的名稱，否則還沒揭露就先知道。
func test_no_story_or_hint_names_a_trait() -> void:
	for path: String in ["res://data/world.json", "res://data/story.json", "res://data/people.json"]:
		var text: String = FileAccess.get_file_as_string(path)
		check(text.length() > 100, "%s 有內容" % path)
		for item: Traits.Trait in _rules.all.values():
			check(not text.contains(item.name), "%s 出現天賦名稱 %s" % [path, item.name])


func test_effect_words_match_the_rules() -> void:
	for sample: Array in [
		["born_voice", ["歌藝課程的成長 +20%"]], ["shaky_pitch", ["歌藝課程的成長 -15%"]],
		["rhythm", ["歌藝、舞藝課程的成長 +3%"]], ["dance_prodigy", ["舞藝課程的成長 +30%"]],
		["all_rounder", ["所有課程的成長 +15%"]], ["nervous", ["每週第一堂課，所有課程的成長 -20%"]], ["slow_starter", ["每週前 2 堂課，所有課程的成長 -12%"]],
		["diligent", ["每週第 3 堂課起，所有課程的成長 +5%"]], ["distracted", ["疲勞達到 50 時，所有課程的成長 -20%"]],
		["mimic", ["能力不到 400 時，所有課程的成長 +10%"]], ["perfectionist", ["能力達到 400 後，所有課程的成長 -10%"]],
		["adaptable", ["和這週上一堂課不同種類時，所有課程的成長 +5%"]], ["one_take", ["這週緊接著上同一種課時，所有課程的成長 +25%"]],
	]:
		check_eq(TraitWords.effects(_content.catalog, _rules.all[sample[0]]), Array(sample[1], TYPE_STRING, "", null), _rules.all[sample[0]].name)


func test_rejects_illegal_rules() -> void:
	var cores: Array = CORES.values()
	check_eq(TraitsValidator.validate(_data(), cores), PackedStringArray(), "正式資料")
	for sample: Array in [
		["機率不是 100", func(d: Dictionary) -> void: d["rarities"][0]["weight"] = 49.0, "100"],
		["ID 重複", func(d: Dictionary) -> void: d["traits"][5]["id"] = "diligent", "重複"],
		["沒有名稱", func(d: Dictionary) -> void: d["traits"][5]["name"] = "", "name"],
		["不存在的能力", func(d: Dictionary) -> void: d["traits"][5]["effects"][0]["abilities"] = ["luck"], "luck"],
		["沒有效果", func(d: Dictionary) -> void: d["traits"][5]["effects"] = [], "effects"],
		["正面天賦有負面效果", func(d: Dictionary) -> void: _find(d, "rhythm")["effects"][0]["percent"] = -5.0, "rhythm"],
		["負面效果太大", func(d: Dictionary) -> void: _find(d, "stiff")["effects"][0]["percent"] = -21.0, "stiff"],
		["不存在的條件", func(d: Dictionary) -> void: _find(d, "rhythm")["effects"][0]["when"] = {"type": "sunny"}, "生效條件"],
		["條件缺少數字", func(d: Dictionary) -> void: _find(d, "diligent")["effects"][0]["when"].erase("count"), "生效條件"],
		["互斥不存在", func(d: Dictionary) -> void: _find(d, "stiff")["conflicts"] = ["flying"], "flying"],
		["相反效果沒有互斥", func(d: Dictionary) -> void: _find(d, "stiff")["conflicts"].erase("supple"), "必須互斥"],
		["稀有度沒有候選", func(d: Dictionary) -> void: _keep(d, func(item: Dictionary) -> bool: return item["rarity"] != "legendary"), "傳奇"],
		["稀有度只剩一種", func(d: Dictionary) -> void: _keep(d, func(item: Dictionary) -> bool: return item["rarity"] != "legendary" or item["id"] == "born_star"), "傳奇"],
		["負面特質太少", func(d: Dictionary) -> void: _keep(d, func(item: Dictionary) -> bool: return item["kind"] != "negative" or item["id"] in ["stiff", "perfectionist"]), "負面特質"],
		["核心用訓練揭露", func(d: Dictionary) -> void: _find(d, "born_voice")["reveal"] = {"type": "lessons", "count": 3.0}, "born_voice"],
		["隨機天賦由簽約揭露", func(d: Dictionary) -> void: _find(d, "rhythm")["reveal"] = {"type": "signing"}, "rhythm"],
		["多出欄位", func(d: Dictionary) -> void: d["note"] = "", "根節點"],
	]:
		var data: Dictionary = _data()
		sample[1].call(data)
		var errors: String = "；".join(TraitsValidator.validate(data, cores))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors.left(300)])
	for id: Variant in [5.0, true, [], {}]:
		var malformed: Dictionary = _data()
		_find(malformed, "stiff")["id"] = id
		check("；".join(TraitsValidator.validate(malformed, cores)).contains("id 必須是文字"), "ID 為 %s" % [id])
	var rivals: Dictionary = _data()
	_find(rivals, "born_voice")["conflicts"] = ["writing_spark"]
	check("；".join(TraitsValidator.validate(rivals, cores)).contains("互斥"), "核心天賦彼此互斥")
	check("；".join(TraitsValidator.validate(_data(), [["born_voice", "immersion"]])).contains("試演"), "兩項核心都在試演揭露")
	for broken: Array in [["born_voice"], ["born_voice", "born_voice"], ["born_voice", "rhythm"], ["born_voice", "nobody"]]:
		check("；".join(TraitsValidator.validate(_data(), [broken])).contains("核心天賦"), "核心 %s" % [broken])
	check(not TraitsValidator.validate([], cores).is_empty(), "根節點型別")


func _find(data: Dictionary, id: String) -> Dictionary:
	for item: Dictionary in data["traits"]:
		if item["id"] == id:
			return item
	return {}


## 只留下符合條件的天賦，並移除指向其他天賦的互斥。
func _keep(data: Dictionary, wanted: Callable) -> void:
	data["traits"] = data["traits"].filter(wanted)
	var ids: Array = data["traits"].map(func(item: Dictionary) -> String: return item["id"])
	for item: Dictionary in data["traits"]:
		item["conflicts"] = item["conflicts"].filter(func(id: String) -> bool: return id in ids)


## 畫面取得的已知天賦只是副本。改動任何欄位，包含巢狀的效果與能力清單，都不影響正式資料、其他查詢、預覽與結算。
func test_changing_a_known_trait_never_reaches_the_game() -> void:
	var expected: Array = []
	for change: int in 2:
		var session: GameSession = _signed("mu", ["steady_pitch", "supple"], "nervous")
		for id: String in ["steady_pitch", "supple", "nervous"]:
			StateAccess.knowledge(session.state, "mu").known_traits[id] = true
		var official: Array = _rules.all.values().map(_describe_trait)
		var other: Array[Traits.Trait] = session.known_traits("mu")
		var before: Array = other.map(_describe_trait)
		check_eq(before, other.map(func(item: Traits.Trait) -> Array: return _describe_trait(_rules.all[item.id])), "副本的每個欄位都和正式資料相同")
		if change:
			for item: Traits.Trait in session.known_traits("mu"):
				_ruin(item)
			check_eq(_rules.all.values().map(_describe_trait), official, "正式天賦資料")
			check_eq(other.map(_describe_trait), before, "先前的查詢結果")
			check_eq(session.known_traits("mu").map(_describe_trait), before, "重新查詢")
		session.set_slot(0, "vocal")
		session.set_slot(1, "drama")
		var preview: Array = session.preview(session.state.plan).entries.map(_numbers)
		session.commit_week(session.state.plan)
		expected.append([preview, session.report(1).entries.map(_numbers), StateAccess.knowledge(session.state, "mu").trait_progress])
	check_eq(expected[1], expected[0], "預覽、結算與發現進度都不受影響")


func _describe_trait(item: Traits.Trait) -> Array:
	return [item.id, item.name, item.kind, item.rarity, item.category, item.icon, item.text, item.reveal, item.lessons, item.is_improvable,
		item.effects.map(func(effect: Traits.Effect) -> Array: return [effect.abilities.duplicate(), effect.percent, effect.when, effect.amount])]


## 改掉每一個欄位，新增欄位時也會自動涵蓋。
func _ruin(item: Object) -> void:
	for field: Dictionary in item.get_property_list():
		if not field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value: Variant = item.get(field["name"])
		if value is Array:
			for each: Variant in value:
				if each is Object:
					_ruin(each)
			(value as Array).clear()
		elif value is String:
			item.set(field["name"], "x")
		elif value is bool:
			item.set(field["name"], not value)
		else:
			item.set(field["name"], value + 1)
