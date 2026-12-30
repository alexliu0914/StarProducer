extends TestCase
## 培訓課程：資料、門檻、能力階段、成長公式、替代休息、天賦的實際效果、揭露與行程查詢。

## 規格的 18 門課程，刻意不從資料讀取：能力、基礎、進階、專業。
const COURSES: Array[Array] = [
	["sing", ["vocal", "基礎發聲"], ["pop_singing", "流行演唱"], ["vocal_master", "專業聲樂指導"]],
	["act", ["drama", "表情訓練"], ["scene_acting", "情境表演"], ["drama_master", "戲劇大師班"]],
	["dance", ["rhythm_basics", "基礎律動"], ["pop_dance", "流行舞蹈"], ["choreography", "專業編舞"]],
	["charm", ["posture", "儀態訓練"], ["camera_styling", "鏡頭造型"], ["star_image", "明星形象塑造"]],
	["speech", ["speech_basics", "基礎表達"], ["hosting", "主持訓練"], ["improv_show", "即興綜藝實戰"]],
	["create", ["idea_sparks", "靈感採集"], ["songwriting", "詞曲創作"], ["production", "專業作品製作"]],
]
## 等級、門檻、費用、基礎成長、疲勞。
const LEVELS: Array[Array] = [["basic", 0, 1500, 12, 15], ["advanced", 400, 3000, 18, 20], ["professional", 600, 6000, 26, 25]]
## 每個能力階段的第一個與最後一個數值。
const STAGES: Array[Array] = [[0, 199, 120], [200, 299, 110], [300, 399, 100], [400, 549, 75], [550, 699, 50], [700, 849, 25], [850, 949, 10], [950, 1000, 5]]
const POINT: int = 1000000
## 合計 180% 以上，因此固定為上限。
const TOP: Array[String] = ["heavenly_voice", "absolute_pitch", "steady_pitch"]
## Linux 與 Windows 都必須得到的結果：隨機行程四週的全部帳本。
const FINGERPRINT: String = "87810371e625c809aa85ce0d46898e29666afc9c92adf05fafe8524347781cf4"

var _catalog: Catalog = ContentLoader.load_catalog().catalog


## 基準角色，六項能力的上限都是 1000。traits 為唯一擁有的天賦，留空則沒有任何天賦。
func _session(traits: Array[String] = [], ability: String = "sing", value: int = 320, id: String = "mu") -> GameSession:
	var session: GameSession = Baseline.new_game(_catalog, 42)
	for each: String in Abilities.IDS:
		session.state.candidates[id].potential.caps[each] = Abilities.MAXIMUM
	var owned: TraitSet = OwnedTraits.new()
	owned.generation = 1
	owned.positives = traits
	session.state.candidates[id].traits = owned
	Scout.sign(session, id)
	session.state.candidates[id].known_traits.clear()
	session.state.artist.abilities[ability] = value
	session.state.cash = 10000000
	return session


## 測試用：可以只有任意數量的天賦。
class OwnedTraits extends TraitSet:
	func ids() -> Array[String]:
		return positives.duplicate()


func _settle(session: GameSession, slots: Dictionary) -> Array[LedgerEntry]:
	for slot: int in slots:
		check_eq(session.set_slot(slot, slots[slot]), GameSession.Outcome.OK, "排入 %s" % slots[slot])
	session.commit_week(session.state.plan)
	return session.report(session.state.week).entries


func _course(ability: String, level: int = 0) -> String:
	for row: Array in COURSES:
		if row[0] == ability:
			return row[level + 1][0]
	return ""


## 上課後的能力與零頭，以百萬分之一點表示。
func _exact(entry: LedgerEntry) -> int:
	return entry.ability_after * POINT + entry.rest


func test_all_eighteen_courses_match_the_specification() -> void:
	check_eq(_catalog.courses.all.size(), 18, "課程數量")
	var index: int = 0
	var icons: Dictionary[String, bool] = {}
	for row: Array in COURSES:
		for level: int in 3:
			var course: Courses.Course = _catalog.courses.all[index]
			index += 1
			check_eq([course.id, course.name, course.ability, course.level], [row[level + 1][0], row[level + 1][1], row[0], LEVELS[level][0]], "第 %d 門" % index)
			check_eq([course.requires, course.cost, course.gain, course.fatigue], LEVELS[level].slice(1), "%s 的數值" % course.name)
			check_eq([course.tired_percent, course.order, course.is_open], [50, index, true], "%s 的疲勞、排序與開放" % course.name)
			check(course.text.length() >= 8 and TraitIcon.MOTIFS.has(course.icon) and not icons.has(course.icon), "%s 的說明與圖示" % course.name)
			icons[course.icon] = true
			var action: Catalog.Action = _catalog.actions[course.id]
			check_eq([action.cost, action.fatigue, action.course, action.gross, action.event_only], [course.cost, course.fatigue, course, 0, false], "%s 可以排入行程" % course.name)
	check_eq(["vocal", "drama"].map(_catalog.ability_of), ["sing", "act"], "舊存檔的課程 ID 仍然有效")


## 每門課只增加自己的能力，其他五項完全不變。
func test_every_course_trains_only_its_own_ability() -> void:
	for row: Array in COURSES:
		for level: int in 3:
			var session: GameSession = _session([], row[0], 600)
			var before: Dictionary[String, int] = session.state.artist.abilities.duplicate()
			var entry: LedgerEntry = _settle(session, {0: row[level + 1][0]})[0]
			before[row[0]] = 600 + [6, 9, 13][level]
			check_eq(session.state.artist.abilities, before, "%s：基礎 × 50%%" % row[level + 1][1])
			check_eq([entry.stat, entry.expense, entry.fatigue_after, entry.gain, entry.stage, entry.effect, entry.condition], [row[0], LEVELS[level][2], LEVELS[level][4], LEVELS[level][3], 50, 100, 100], "%s 的帳本" % row[level + 1][1])


func test_course_thresholds() -> void:
	for row: Array in COURSES:
		for sample: Array in [[1, 399, false], [1, 400, true], [2, 599, false], [2, 600, true]]:
			var session: GameSession = _session([], row[0], sample[1])
			var cash: int = session.state.cash
			var entry: LedgerEntry = _settle(session, {0: _course(row[0], sample[0])})[0]
			if sample[2]:
				check_eq([entry.reason, entry.expense, entry.action_id], [LedgerEntry.Reason.PLANNED, LEVELS[sample[0]][2], _course(row[0], sample[0])], "%s %d 可以上課" % [row[0], sample[1]])
			else:
				check_eq([entry.reason, entry.expense, entry.action_id, entry.planned_id, entry.cash_after, entry.stat], [LedgerEntry.Reason.LOCKED, 0, "rest", _course(row[0], sample[0]), cash, ""], "%s %d 改為免費休息" % [row[0], sample[1]])
				check_eq(session.state.artist.abilities[row[0]], sample[1], "能力不變")


## 達到高階門檻後仍然可以選便宜的課程。
func test_cheaper_courses_stay_available() -> void:
	for level: int in 3:
		check_eq(_settle(_session([], "sing", 900), {0: _course("sing", level)})[0].reason, LedgerEntry.Reason.PLANNED, "能力 900 可以上 %s" % LEVELS[level][0])


func test_every_stage_boundary() -> void:
	check_eq(_catalog.courses.stages.size(), 8, "八個區間")
	for stage: Array in STAGES:
		for value: int in stage.slice(0, 2):
			check_eq(_catalog.courses.stage_percent(value), stage[2], "能力 %d 的效率" % value)
			if value < Abilities.MAXIMUM:
				var entry: LedgerEntry = _settle(_session([], "create", value), {0: "idea_sparks"})[0]
				check_eq(entry.stage, stage[2], "能力 %d 上一堂基礎課時的階段" % value)
				if value == stage[0]:
					check_eq(_exact(entry), mini(value * POINT + 12 * stage[2] * 10000, Abilities.MAXIMUM * POINT), "能力 %d 沒有跨過階段" % value)


## 規格的範例：18 × 75% × 120% = 16.2，疲勞時 8.1。
func test_the_worked_example() -> void:
	for sample: Array in [[0, 516200000], [49, 516200000], [50, 508100000], [79, 508100000]]:
		var session: GameSession = _session(["born_voice"], "sing", 500)
		session.state.artist.fatigue = sample[0]
		check_eq(_exact(_settle(session, {0: "pop_singing"})[0]), sample[1], "疲勞 %d" % sample[0])


## 同一個階段內，四個倍率全部相乘後才取整。最小的成長是 12 × 5% × 60% × 50% = 0.18，也不會遺失。
func test_no_multiplier_is_rounded_early() -> void:
	for gain: int in [12, 18, 26]:
		for stage: int in [120, 110, 100, 75, 50, 25, 10, 5]:
			var stages: Array[Vector2i] = [Vector2i(0, stage)]
			for effect: int in [60, 97, 103, 120, 180]:
				for condition: int in [50, 100]:
					var growth: AbilityRules.Growth = AbilityRules.Growth.new()
					for lesson: int in 15:
						growth = AbilityRules.train(growth.value, growth.rest, gain * effect * condition, stages, 1000000)
					check_eq(growth.value * POINT + growth.rest, gain * stage * effect * condition * 15, "%d × %d%% × %d%% × %d%% 上 15 堂" % [gain, stage, effect, condition])


## 審查指出的四組反轉，手算修正後的結果。天賦 180%、正常疲勞、零頭為零、上限 1000。
## 例如 399 上基礎課程：訓練量 21.6，升到 400 用掉 1，剩下 20.6 以 75% 成長 15.45，因此是 415.45。
func test_the_reported_inversions_are_gone() -> void:
	for sample: Array in [
		["vocal", 399, 415450000, 400, 416200000, [[400, 75]]], ["pop_singing", 549, 565533333, 550, 566200000, [[550, 50]]],
		["vocal_master", 699, 711200000, 700, 711700000, [[700, 25]]], ["vocal_master", 849, 854280000, 850, 854680000, [[850, 10]]],
	]:
		var below: LedgerEntry = _settle(_session(TOP, "sing", sample[1]), {0: sample[0]})[0]
		var above: LedgerEntry = _settle(_session(TOP, "sing", sample[3]), {0: sample[0]})[0]
		check_eq([_exact(below), _exact(above)], [sample[2], sample[4]], "%s：%d 與 %d" % [sample[0], sample[1], sample[3]])
		check_eq([below.crossed.map(func(stage: Vector2i) -> Array: return [stage.x, stage.y]), above.crossed.size()], [sample[5], 0], "帳本記錄跨過的階段")


## 六項能力在每一個門檻前後都符合相同的規則，而且只有真的跨過才記錄。
func test_every_threshold_for_every_ability() -> void:
	for row: Array in COURSES:
		for index: int in range(1, STAGES.size()):
			var from: int = STAGES[index][0]
			var before: int = STAGES[index - 1][2]
			var after: int = STAGES[index][2]
			var entry: LedgerEntry = _settle(_session([], row[0], from - 1), {0: row[1][0]})[0]
			# 升 1 點用掉 100 / before 的訓練量，剩下的使用下一段的效率。
			var used: float = 100.0 / before
			var expected: float = from + (12.0 - used) * after / 100.0 if used < 12.0 else from - 1 + 12.0 * before / 100.0
			check(absf(_exact(entry) / float(POINT) - minf(expected, 1000.0)) < 0.000002, "%s 由 %d 開始：%.6f，實際 %.6f" % [row[1][1], from - 1, expected, _exact(entry) / float(POINT)])
			check_eq(entry.crossed, [Vector2i(from, after)] as Array[Vector2i] if used < 12.0 else [] as Array[Vector2i], "%s 跨過 %d" % [row[1][1], from])


## 以另一種方式核對精確度：把「由 0 練到某個數值需要的總訓練量」當成座標，上完課的位置必須是付得起的最高位置。
func test_segmented_growth_is_exact() -> void:
	var rng: SeededRng = SeededRng.new(99)
	for sample: int in 4000:
		var start: int = rng.roll(0, Abilities.MAXIMUM * POINT - 1)
		@warning_ignore("integer_division")
		var value: int = start / POINT
		var work: int = [12, 18, 26][rng.roll(0, 2)] * rng.roll(60, 180) * [50, 100][rng.roll(0, 1)]
		var growth: AbilityRules.Growth = AbilityRules.train(value, start % POINT, work, _catalog.courses.stages_from(value), Abilities.MAXIMUM)
		var end: int = growth.value * POINT + growth.rest
		var budget: int = _training_to(start) + work * 6600
		check(_training_to(end) <= budget and (end == Abilities.MAXIMUM * POINT or budget < _training_to(end + 1)), "由 %d 開始，訓練量 %d，結果 %d" % [start, work, end])


## 由 0 練到 position 需要的訓練量，以 1/6600 為單位。6600 是八種效率的最小公倍數。
func _training_to(position: int) -> int:
	var total: int = 0
	for stage: Array in STAGES:
		var width: int = clampi(position - stage[0] * POINT, 0, (mini(stage[1] + 1, Abilities.MAXIMUM) - stage[0]) * POINT)
		@warning_ignore("integer_division")
		total += width * (6600 / stage[2])
	return total


## 一堂課連續跨過許多很窄的階段時也一樣精確，每一段剩下的訓練量都沒有遺失。階段與效率隨機產生。
func test_many_narrow_stages_are_still_exact() -> void:
	var rng: SeededRng = SeededRng.new(31)
	var most: int = 0
	for sample: int in 3000:
		var stages: Array[Vector2i] = [Vector2i(0, [110, 90, 70][rng.roll(0, 2)])]
		for index: int in 5:
			stages.append(Vector2i(stages[-1].x + rng.roll(1, 3), [7, 11, 13, 30, 75, 100][rng.roll(0, 5)]))
		var start: int = rng.roll(0, POINT)
		var work: int = rng.roll(1, 60000)
		@warning_ignore("integer_division")
		var growth: AbilityRules.Growth = AbilityRules.train(start / POINT, start % POINT, work, stages, Abilities.MAXIMUM)
		var end: int = growth.value * POINT + growth.rest
		var scale: int = 7 * 11 * 13 * 9900
		var budget: int = _price_to(start, stages, scale) + work * scale
		check(_price_to(end, stages, scale) <= budget and budget < _price_to(end + 1, stages, scale), "%s 由 %d 開始，訓練量 %d，結果 %d" % [stages, start, work, end])
		most = maxi(most, growth.crossed.size())
	check(most >= 4, "樣本包含一堂課跨過 4 個以上的階段，實際最多 %d" % most)


## 由 0 練到 position 需要的訓練量，以 1/scale 為單位。scale 必須是所有效率的公倍數。
func _price_to(position: int, stages: Array[Vector2i], scale: int) -> int:
	var total: int = 0
	for index: int in stages.size():
		var end: int = stages[index + 1].x * POINT if index + 1 < stages.size() else position
		@warning_ignore("integer_division")
		total += maxi(mini(position, end) - stages[index].x * POINT, 0) * (scale / stages[index].y)
	return total


## 距離上限只差百萬分之一點時，零頭仍然保留。
func test_the_last_fraction_before_the_cap_is_kept() -> void:
	var stages: Array[Vector2i] = [Vector2i(0, 1)]
	var growth: AbilityRules.Growth = AbilityRules.train(899, 999998, 1, stages, 900)
	check_eq([growth.value, growth.rest], [899, 999999], "還沒到上限")
	growth = AbilityRules.train(899, 999999, 1, stages, 900)
	check_eq([growth.value, growth.rest], [900, 0], "剛好到達上限")


## 相同的課程、倍率、疲勞與上限下，上課前能力較高的人，上完課不會較低。逐一檢查每個整數能力。
func test_higher_ability_never_falls_behind() -> void:
	for gain: int in [12, 18, 26]:
		for effect: int in [60, 73, 88, 100, 105, 120, 125, 137, 150, 166, 180]:
			for condition: int in [50, 100]:
				for cap: int in [1000, 877]:
					var previous: int = -1
					for value: int in cap:
						var growth: AbilityRules.Growth = AbilityRules.train(value, 0, gain * effect * condition, _catalog.courses.stages_from(value), cap)
						var end: int = growth.value * POINT + growth.rest
						if end < previous:
							check(false, "%d × %d%% × %d%%，上限 %d：能力 %d 只到 %d，低於 %d" % [gain, effect, condition, cap, value, end, previous])
						previous = end
					check(previous <= cap * POINT, "不超過上限")


## 帶有零頭時也一樣。每次隨機取兩個很接近的位置比較，包含剛好在門檻兩側。
func test_rests_never_reverse_the_order() -> void:
	var rng: SeededRng = SeededRng.new(7)
	for sample: int in 6000:
		var center: int = STAGES[rng.roll(1, 7)][0] * POINT + rng.roll(-3 * POINT, 3 * POINT)
		var work: int = [12, 18, 26][rng.roll(0, 2)] * rng.roll(60, 180) * [50, 100][rng.roll(0, 1)]
		var ends: Array[int] = []
		for position: int in [center, center + [1, 7, 1000, 400000][rng.roll(0, 3)]]:
			@warning_ignore("integer_division")
			var growth: AbilityRules.Growth = AbilityRules.train(position / POINT, position % POINT, work, _catalog.courses.stages_from(position / POINT), Abilities.MAXIMUM)
			ends.append(growth.value * POINT + growth.rest)
		check(ends[1] >= ends[0], "由 %d 開始，訓練量 %d：%s" % [center, work, ends])


## 能力階段本身不再造成反轉。只有以能力高低為條件的天賦還會，因為過了 400 之後加成真的不同，這是天賦的設計。
## 影響只出現在剛好跨過 400 的那一堂，最多是 12 × 75% × 10% = 0.9 點。兩種同時擁有時加倍，為 1.8 點。
func test_only_conditional_traits_can_still_reverse() -> void:
	var worst: Dictionary[String, int] = {}
	for item: Traits.Trait in _catalog.traits.all.values():
		var gap: int = _worst_reversal([item.id])
		if gap > 0:
			worst[item.id] = gap
	var affected: Array = worst.keys()
	affected.sort()
	check_eq(affected, ["mimic", "perfectionist"], "只有善於模仿與完美主義")
	check(worst.values().max() <= 900000, "單獨一種最多 0.9 點，實際 %s" % worst)
	check(not _catalog.traits.are_conflicting("mimic", "perfectionist"), "兩種可以同時擁有")
	var both: int = _worst_reversal(["mimic", "perfectionist"])
	check(both > 900000 and both <= 1800000, "兩種同時擁有時最多 1.8 點，實際 %d" % both)


## 由 370 到 410 每 0.1 點各上一堂課，能力較高卻落後最多的差距。包含最接近 400 的位置。
func _worst_reversal(owned: Array[String]) -> int:
	var traits: TraitSet = OwnedTraits.new()
	traits.positives = owned
	var worst: int = 0
	var positions: Array = range(370 * POINT, 410 * POINT, 100000) + [400 * POINT - 1]
	positions.sort()
	for gain: int in [12, 18, 26]:
		var highest: int = -1
		for position: int in positions:
			@warning_ignore("integer_division")
			var value: int = position / POINT
			# 進階與專業課程在 400 以前還不能上。
			if gain > 12 and value < 400:
				continue
			var lesson: TraitRules.Lesson = TraitRules.Lesson.new()
			lesson.ability = "sing"
			lesson.order = 2
			lesson.value = value
			var growth: AbilityRules.Growth = AbilityRules.train(value, position % POINT, gain * TraitRules.percent(_catalog.traits, traits, lesson) * 100, _catalog.courses.stages_from(value), Abilities.MAXIMUM)
			var end: int = growth.value * POINT + growth.rest
			worst = maxi(worst, highest - end)
			highest = maxi(highest, end)
	return worst


## 一堂課連續跨過多個階段，以及途中到達上限。
func test_crossing_several_stages_and_the_cap() -> void:
	var stages: Array[Vector2i] = [Vector2i(0, 100), Vector2i(10, 50), Vector2i(12, 25), Vector2i(20, 10)]
	# 訓練量 26：9 到 10 用 1，10 到 12 用 4，剩下 21 以 25% 成長 5.25。
	var growth: AbilityRules.Growth = AbilityRules.train(9, 0, 26 * 100 * 100, stages, 1000)
	check_eq([growth.value, growth.rest, growth.crossed], [17, 250000, [Vector2i(10, 50), Vector2i(12, 25)] as Array[Vector2i]], "17.25")
	growth = AbilityRules.train(9, 0, 26 * 100 * 100, stages, 11)
	check_eq([growth.value, growth.rest, growth.crossed], [11, 0, [Vector2i(10, 50)] as Array[Vector2i]], "上限 11")
	growth = AbilityRules.train(9, 0, 1 * 100 * 100, stages, 1000)
	check_eq([growth.value, growth.rest, growth.crossed.size()], [10, 0, 0], "剛好停在門檻，沒有進入下一段")
	var session: GameSession = _session(["born_voice"], "sing", 895)
	session.state.candidates["mu"].potential.caps["sing"] = 896
	session.state.artist.rests["sing"] = 700000
	var entry: LedgerEntry = _settle(session, {0: "vocal"})[0]
	check_eq([entry.ability_after, entry.rest], [896, 0], "到達個人上限後零頭歸零")


## 資料允許的最大數字也不會超出 64 位元整數。
func test_the_largest_numbers_do_not_overflow() -> void:
	var stages: Array[Vector2i] = [Vector2i(0, 1000), Vector2i(1, 999), Vector2i(2, 997)]
	check_eq(AbilityRules.common_multiple(stages), 996003000, "接近上限的公倍數")
	var growth: AbilityRules.Growth = AbilityRules.train(0, 0, 1000 * 1000 * 1000, stages, 1000)
	check_eq([growth.value, growth.rest], [1000, 0], "一堂課練滿")
	growth = AbilityRules.train(0, 0, 1, stages, 1000)
	check_eq([growth.value, growth.rest], [0, 1000], "最小的訓練量")
	stages.append(Vector2i(3, 991))
	check_eq(AbilityRules.common_multiple(stages), 0, "公倍數太大時拒絕")


## 正式結算中，低倍率與高倍率的零頭都會累積到下一週。
func test_rests_accumulate_over_real_weeks() -> void:
	for sample: Array in [[["nervous"], 960, 5], [["heavenly_voice", "stage_king"], 960, 5], [["shaky_pitch"], 320, 100]]:
		var traits: Array[String] = []
		traits.assign(sample[0])
		var session: GameSession = _session(traits, "sing", sample[1])
		var exact: int = sample[1] * POINT
		for week: int in 4:
			for entry: LedgerEntry in _settle(session, {0: "vocal", 3: "vocal", 6: "vocal"}):
				if entry.stat:
					check_eq(entry.stage, _catalog.courses.stage_percent(entry.ability_before), "效率依上課前的能力")
					var stages: Array[Vector2i] = _catalog.courses.stages_from(entry.ability_before)
					@warning_ignore("integer_division")
					exact = _reach(exact, 12 * entry.effect * entry.condition, stages[1].x * POINT if stages.size() > 1 else Abilities.MAXIMUM * POINT, entry.stage, stages[1].y if stages.size() > 1 else 0)
					check_eq(_exact(entry), exact, "%s 第 %d 週" % [traits, week + 1])
			session.close_report()


## 最多跨過一個門檻時的位置，以分數直接計算。
func _reach(position: int, work: int, border: int, percent: int, next: int) -> int:
	if position + work * percent <= border:
		return position + work * percent
	@warning_ignore("integer_division")
	return border + (work * percent - (border - position)) * next / percent


func test_a_course_can_unlock_in_the_middle_of_the_week() -> void:
	var session: GameSession = _session([], "sing", 395)
	session.set_slot(0, "pop_singing")
	session.set_slot(1, "vocal")
	session.set_slot(3, "pop_singing")
	var preview: WeekReport = session.preview(session.state.plan)
	check_eq([preview.entries[0].reason, preview.entries[1].ability_after, preview.entries[3].reason, preview.entries[3].ability_before], [LedgerEntry.Reason.LOCKED, 405, LedgerEntry.Reason.PLANNED, 405], "星期一達到 405，星期二可以上流行演唱")
	check_eq(session.courses_at(session.state.plan, 1).filter(func(offer: CourseOffer) -> bool: return offer.can_join() and offer.course.ability == "sing").size(), 1, "第 2 格只能上基礎發聲")
	check_eq(session.courses_at(session.state.plan, 3).filter(func(offer: CourseOffer) -> bool: return offer.can_join() and offer.course.ability == "sing").size(), 2, "第 4 格已經可以上流行演唱")
	session.commit_week(session.state.plan)
	check_eq(session.report(1).entries.map(_numbers), preview.entries.map(_numbers), "預覽等於結算")


func _numbers(entry: LedgerEntry) -> Array:
	return [entry.reason, entry.action_id, entry.cash_after, entry.stat, entry.ability_before, entry.ability_after, entry.gain, entry.stage, entry.effect, entry.condition, entry.crossed, entry.rest, entry.fatigue_after]


## 途中到達上限時，之後的課改為免費休息，零頭歸零。
func test_a_capped_ability_stops_costing_money() -> void:
	var session: GameSession = _session([], "dance", 545)
	session.state.candidates["mu"].potential.caps["dance"] = 550
	session.state.artist.rests["dance"] = 900000
	var entries: Array[LedgerEntry] = _settle(session, {0: "rhythm_basics", 1: "rhythm_basics", 3: "pop_dance", 4: "choreography"})
	check_eq([entries[0].ability_after, entries[0].rest, entries[0].expense], [550, 0, 1500], "最後一堂")
	for slot: int in [1, 3, 4]:
		check_eq([entries[slot].reason, entries[slot].expense, entries[slot].action_id], [LedgerEntry.Reason.CAPPED, 0, "rest"], "第 %d 格不收費，也不說需要永遠達不到的門檻" % slot)


## 每一種改成休息的原因都能在週報分辨。疲勞最優先，其次是沒有成長空間、門檻，最後才是資金。
func test_every_reason_for_resting_is_distinct() -> void:
	var session: GameSession = _session([], "sing", 320)
	session.state.candidates["mu"].potential.caps["act"] = session.state.artist.abilities["act"]
	session.state.cash = 1000
	var report: Array[LedgerEntry] = _settle(session, {0: "pop_singing", 1: "drama", 2: "vocal"})
	check_eq(report.slice(0, 3).map(func(entry: LedgerEntry) -> LedgerEntry.Reason: return entry.reason), [LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.NO_CASH], "三種原因")
	check_eq(session.report(1).interrupted.size(), 3, "都列在被迫休息")
	check_eq(session.state.cash, 1000 - _catalog.rent, "都沒有收費")
	var tired: GameSession = _session([], "sing", 320)
	tired.state.artist.fatigue = 80
	check_eq(_settle(tired, {0: "pop_singing"})[0].reason, LedgerEntry.Reason.EXHAUSTED, "疲勞優先")


## 58 種天賦各自以正式結算確認：條件成立時倍率正確，而且成長真的不同，不成立時沒有影響。
func test_every_trait_really_changes_a_course() -> void:
	check_eq(_catalog.traits.all.size(), 58, "天賦數量")
	for item: Traits.Trait in _catalog.traits.all.values():
		for effect: Traits.Effect in item.effects:
			for ability: String in effect.abilities:
				for is_met: bool in [true, false]:
					var scene: Dictionary = _scene(effect, ability, is_met)
					if scene.is_empty():
						continue
					var label: String = "%s 對 %s，條件%s" % [item.name, ability, "成立" if is_met else "不成立"]
					var results: Array[LedgerEntry] = []
					for owned: Array in [[item.id], []]:
						var traits: Array[String] = []
						traits.assign(owned)
						var session: GameSession = _session(traits, ability, scene["value"])
						session.state.artist.fatigue = scene["fatigue"]
						var before: int = session.state.candidates["mu"].trait_progress.get(item.id, 0)
						results.append(_settle(session, scene["slots"])[scene["slot"]])
						if owned and is_met and item.reveal == Traits.Reveal.LESSONS:
							check(before == 0 and (session.state.candidates["mu"].trait_progress.get(item.id, 0) > 0 or session.state.candidates["mu"].known_traits.has(item.id)), label + "：累積發現進度")
						if owned and not is_met and scene["slots"].size() == 1:
							check(session.state.candidates["mu"].trait_progress.is_empty(), label + "：不累積進度")
					check_eq([results[0].effect, results[1].effect], [100 + effect.percent if is_met else 100, 100], label + "：倍率")
					var gains: Array = results.map(func(entry: LedgerEntry) -> int: return entry.gain * entry.stage * entry.effect * entry.condition)
					check(signi(gains[0] - gains[1]) == (signi(effect.percent) if is_met else 0), label + "：成長 %s" % [gains])


## 讓一項效果成立或不成立的一週，以及要檢查的格子。一直生效的效果沒有不成立的情況。
func _scene(effect: Traits.Effect, ability: String, is_met: bool) -> Dictionary:
	var course: String = _course(ability)
	var other: String = _course("act" if ability == "sing" else "sing")
	var scene: Dictionary = {"value": 320, "fatigue": 0, "slots": {0: course}, "slot": 0}
	match effect.when:
		Traits.When.ALWAYS:
			return scene if is_met else {}
		Traits.When.LESSON_FROM:
			# 每堂課之後休息，避免疲勞影響。
			scene["slots"] = {0: course, 3: course, 6: course} if is_met else {0: course}
			scene["slot"] = 6 if is_met else 0
			check_eq(effect.amount, 3, "第 3 堂起")
		Traits.When.LESSON_UNTIL:
			scene["slots"] = {0: course} if is_met else {0: other, 3: other, 6: course}
			scene["slot"] = 0 if is_met else 6
		Traits.When.SWITCHED:
			scene["slots"] = {0: other, 3: course} if is_met else {0: course}
			scene["slot"] = 3 if is_met else 0
		Traits.When.STREAK:
			scene["slots"] = {0: course, 1: course} if is_met else {0: course}
			scene["slot"] = 1 if is_met else 0
		Traits.When.TIRED:
			scene["fatigue"] = _catalog.tired_fatigue if is_met else _catalog.tired_fatigue - 1
		Traits.When.BELOW:
			scene["value"] = effect.amount - 1 if is_met else effect.amount
		Traits.When.ABOVE:
			scene["value"] = effect.amount if is_met else effect.amount - 1
	return scene


## 換課與連上依能力判斷，因此同一項能力的不同等級也算連上。
func test_levels_of_one_ability_count_as_the_same_kind() -> void:
	var session: GameSession = _session(["one_take", "adaptable"], "sing", 620)
	var entries: Array[LedgerEntry] = _settle(session, {0: "vocal", 1: "vocal_master", 3: "drama", 4: "pop_singing"})
	check_eq([0, 1, 3, 4].map(func(slot: int) -> int: return entries[slot].effect), [100, 125, 105, 105], "連上 25%、換課 5%")


## 規格指定的兩項核心天賦正式生效。
func test_the_second_core_traits_work() -> void:
	for sample: Array in [["mu", "writing_spark", "idea_sparks", 125], ["yuan", "quick_wit", "speech_basics", 120]]:
		var session: GameSession = Baseline.new_game(_catalog, 42)
		session.state.candidates[sample[0]].traits.cores = _catalog.artists[sample[0]].core_traits.duplicate()
		session.state.candidates[sample[0]].traits.positives = ["diligent", "adaptable"]
		Scout.sign(session, sample[0])
		check_eq(_settle(session, {0: sample[2]})[0].effect, sample[3], "%s 的 %s" % sample.slice(0, 2))


## 正負剛好抵銷時，兩邊都確實改變了成長，因此都累積進度。
func test_cancelling_traits_both_count() -> void:
	_catalog.traits.all["shaky_pitch"].effects[0].percent = -10
	var session: GameSession = _session(["steady_pitch", "shaky_pitch"])
	var entry: LedgerEntry = _settle(session, {0: "vocal"})[0]
	check_eq([entry.effect, session.state.candidates["mu"].trait_progress], [100, {"steady_pitch": 1, "shaky_pitch": 1} as Dictionary[String, int]], "+10% 與 -10%")


## 已經超過倍率上限、少了它也不會改變成長的天賦，不累積進度。
func test_a_trait_hidden_by_the_limit_does_not_count() -> void:
	_catalog.traits.highest_percent = 140
	var session: GameSession = _session(["heavenly_voice", "sensitive"])
	var entry: LedgerEntry = _settle(session, {0: "vocal"})[0]
	check_eq([entry.effect, session.state.candidates["mu"].trait_progress], [140, {"heavenly_voice": 1} as Dictionary[String, int]], "+40% 已經達到上限，+5% 沒有作用")


## 沒有真的上課就不累積發現進度，也不改變能力與零頭。
func test_only_real_lessons_reveal_traits() -> void:
	for sample: Array in [
		["資金不足", "vocal", func(session: GameSession) -> void: session.state.cash = 0],
		["強制休息", "vocal", func(session: GameSession) -> void: session.state.artist.fatigue = 100],
		["未達門檻", "pop_singing", func(_session_: GameSession) -> void: pass],
		["到達上限", "vocal", func(session: GameSession) -> void: session.state.candidates["mu"].potential.caps["sing"] = 320],
		["條件不成立", "drama", func(_session_: GameSession) -> void: pass],
	]:
		var session: GameSession = _session(["steady_pitch"])
		sample[2].call(session)
		_settle(session, {0: sample[1]})
		check(session.state.candidates["mu"].trait_progress.is_empty(), sample[0])
		check_eq([session.state.artist.abilities["sing"], session.state.artist.rests["sing"]], [320, 0], "%s：歌藝不變" % sample[0])
	var again: GameSession = _session(["steady_pitch"])
	again.set_slot(0, "vocal")
	for repeat: int in 5:
		again.preview(again.state.plan)
		again.courses_at(again.state.plan, 1)
	check(again.state.candidates["mu"].trait_progress.is_empty(), "預覽")
	again.commit_week(again.state.plan)
	var settled: int = _exact(again.report(1).entries[0])
	for repeat: int in 5:
		again.report(1)
		check_eq(again.commit_week(again.state.plan), GameSession.Outcome.WRONG_PHASE, "重複提交同一週")
	check_eq([again.state.candidates["mu"].trait_progress, again.state.artist.abilities["sing"] * POINT + again.state.artist.rests["sing"]], [{"steady_pitch": 1} as Dictionary[String, int], settled], "重讀週報與重複提交都不累積")


## 成長不到 1 點，但得到零頭，仍然是有效的訓練。
func test_a_partial_point_still_counts() -> void:
	var session: GameSession = _session(["steady_pitch"], "sing", 960)
	var offer: CourseOffer = _offer(session, "vocal")
	check_eq([offer.can_join(), offer.gain, offer.is_partial, offer.is_slowed], [true, 0, true, true], "行程查詢說明會累積")
	var entry: LedgerEntry = _settle(session, {0: "vocal"})[0]
	check_eq([entry.ability_after, entry.rest, session.state.candidates["mu"].trait_progress.get("steady_pitch", 0)], [960, 660000, 1], "12 × 5% × 110% = 0.66")


func _offer(session: GameSession, course: String, slot: int = 0) -> CourseOffer:
	for offer: CourseOffer in session.courses_at(session.state.plan, slot):
		if offer.course.id == course:
			return offer
	return null


## 疲勞以排完前面的格子之後為準，剛好等於門檻時成長就已經減少。
func test_tired_is_judged_when_the_lesson_starts() -> void:
	var seen: Dictionary[int, bool] = {}
	for fatigue: int in range(30, 60, 5):
		for slot: int in 3:
			var session: GameSession = _session([], "sing", 100)
			session.state.artist.fatigue = fatigue
			for earlier: int in slot:
				session.set_slot(earlier, "vocal")
			var offer: CourseOffer = _offer(session, "vocal", slot)
			session.set_slot(slot, "vocal")
			var started: int = session.preview(session.current_plan()).entries[slot].fatigue_before
			check_eq(offer.is_tired, started >= 50, "開始疲勞 %d，第 %d 格開始時 %d" % [fatigue, slot, started])
			seen[started] = true
	check(seen.has(50) and seen.has(45), "測到剛好等於門檻：%s" % [seen.keys()])


func test_offers_explain_every_course() -> void:
	var session: GameSession = _session([], "sing", 450)
	session.state.candidates["mu"].potential.caps["dance"] = session.state.artist.abilities["dance"]
	session.state.cash = 3000
	var offers: Array[CourseOffer] = session.courses_at(session.state.plan, 0)
	check_eq(offers.map(func(offer: CourseOffer) -> String: return offer.course.id), _catalog.courses.all.map(func(course: Courses.Course) -> String: return course.id), "依固定順序列出全部課程")
	for sample: Array in [
		["vocal", true, 9, true, ""], ["pop_singing", true, 13, true, ""], ["vocal_master", false, 0, true, "歌藝需要 600，目前 450"],
		["drama", true, 14, false, ""], ["scene_acting", false, 0, false, "演技需要 400，目前 180"], ["rhythm_basics", false, 0, false, "舞藝已經沒有成長空間"],
	]:
		var offer: CourseOffer = _offer(session, sample[0])
		check_eq([offer.can_join(), offer.gain, offer.is_slowed, offer.explain()], sample.slice(1), sample[0])
	check(_offer(session, "rhythm_basics").is_capped() and not _offer(session, "drama").is_capped(), "是否已無成長空間")
	session.state.cash = 2000
	check_eq(_offer(session, "pop_singing").explain(), "公司資金不足 3000 元", "資金不足")
	session.state.artist.fatigue = 60
	check(_offer(session, "vocal").is_tired and _offer(session, "vocal").gain == 4, "疲勞減半：4.5")
	session.state.artist.fatigue = 80
	check_eq(_offer(session, "vocal").explain(), "太累了，需要先休息", "強制休息")
	check(not _offer(session, "vocal").is_partial, "不能上的課不是「不足 1 點」")


## 查詢的結果與真的排入這一格完全相同，而且不改變正式狀態。
func test_offers_equal_the_real_result() -> void:
	for seed_value: int in range(1, 9):
		var session: GameSession = GameSession.new_game(_catalog, seed_value)
		Scout.sign(session, "yuan" if seed_value % 2 else "mu", 70)
		var plan: Array[String] = ["posture", "vocal", "shift", "drama", "drama", "rest", "idea_sparks"]
		for slot: int in plan.size():
			session.set_slot(slot, plan[slot])
		var before: Dictionary = SaveCodec.encode(session, 0, "")
		for slot: int in [0, 3, 7]:
			for offer: CourseOffer in session.courses_at(session.state.plan, slot):
				var trial: WeekPlan = session.state.plan.copy()
				trial.slots[slot] = offer.course.id
				var entry: LedgerEntry = session.preview(trial).entries[slot]
				check_eq([offer.reason, offer.gain], [entry.reason, entry.ability_after - entry.ability_before], "種子 %d 第 %d 格 %s" % [seed_value, slot, offer.course.name])
		check_eq(SaveCodec.encode(session, 0, ""), before, "不改變正式狀態")
	var unsigned: GameSession = GameSession.new_game(_catalog, 1)
	check_eq(unsigned.courses_at(unsigned.state.plan, 0).size(), 0, "簽約前沒有課程")
	var signed: GameSession = _session()
	for slot: int in [-1, 21]:
		check_eq(signed.courses_at(signed.state.plan, slot).size(), 0, "沒有第 %d 格" % slot)


## 還有成長空間時，換一個潛力上限看不出差別。查詢內容也沒有天賦的名稱與倍率。
## 上課前還是 100%，但途中跨進較慢的階段，也算效率降低。跨進 100% 的階段則不算。
func test_offers_mark_lessons_that_slow_down_on_the_way() -> void:
	for sample: Array in [[299, false], [380, false], [387, false], [389, true], [399, true], [400, true]]:
		check_eq(_offer(_session([], "sing", sample[0]), "vocal").is_slowed, sample[1], "能力 %d" % sample[0])


func test_offers_do_not_leak_hidden_information() -> void:
	var seen: Array = []
	for cap: int in [700, 1000]:
		var session: GameSession = _session(["heavenly_voice"], "sing", 450)
		session.state.candidates["mu"].potential.caps["sing"] = cap
		seen.append(session.courses_at(session.state.plan, 0).map(func(offer: CourseOffer) -> Array: return [offer.course.id, offer.reason, offer.value, offer.gain, offer.is_partial, offer.is_slowed, offer.is_tired, offer.explain()]))
	check_eq(seen[0], seen[1], "上限 700 與 1000")
	var fields: Array = CourseOffer.new().get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(field: Dictionary) -> String: return field["name"])
	check_eq(fields, ["course", "reason", "value", "gain", "is_partial", "is_slowed", "is_tired", "taken", "weekly_limit"], "新增欄位時必須確認不會洩漏天賦倍率或潛力上限")
	var capped: GameSession = _session([], "sing", 707)
	capped.state.candidates["mu"].potential.caps["sing"] = 707
	check(not _offer(capped, "vocal").explain().contains("707"), "不寫出上限的數字")


func test_closed_courses_cannot_be_planned() -> void:
	_catalog.actions["production"].course.is_open = false
	var session: GameSession = _session([], "create", 700)
	check_eq([session.set_slot(0, "production"), _offer(session, "production")], [GameSession.Outcome.NOT_OPEN, null], "未開放的課程")


## 舊的 40% 合約與新的 50% 到 85% 合約，課程費用一律由公司全額支付。
func test_course_costs_under_every_contract() -> void:
	for share: int in [40, 50, 55, 60, 65, 70, 75, 80, 85]:
		var session: GameSession = Baseline.new_game(_catalog, 42)
		Scout.sign(session, "mu", 50 if share == 40 else share)
		if share == 40:
			session.state.artist.contract.company_share = 40
		session.state.artist.abilities["sing"] = 610
		session.state.candidates["mu"].potential.caps["sing"] = 1000
		_settle(session, {0: "shift", 1: "vocal", 3: "shift", 4: "pop_singing", 6: "shift", 7: "vocal_master"})
		@warning_ignore("integer_division")
		check_eq(session.state.cash, 60000 + 3 * 5000 * share / 100 - 1500 - 3000 - 6000 - 8000, "公司 %d%%" % share)
		check_eq(session.report(1).action_cost, 10500, "週報的課程費用")


## 隨機行程四週，在兩個平台上逐欄相同。
func test_results_are_identical_on_every_platform() -> void:
	var lines: PackedStringArray = []
	var rng: SeededRng = SeededRng.new(2026)
	var ids: Array = _catalog.courses.all.map(func(course: Courses.Course) -> String: return course.id) + ["shift", "rest", "rest"]
	for seed_value: int in range(1, 41):
		var session: GameSession = GameSession.new_game(_catalog, seed_value)
		Scout.sign(session, "mu" if seed_value % 2 else "yuan", 70)
		while session.state.phase != GameState.Phase.FINISHED:
			for slot: int in WeekPlan.SLOT_COUNT:
				session.set_slot(slot, ids[rng.roll(0, ids.size() - 1)])
			session.commit_week(session.state.plan)
			for entry: LedgerEntry in session.state.ledger[session.state.week]:
				lines.append(str(_numbers(entry)))
			session.close_report()
		lines.append(str(session.state.candidates[session.state.artist.id].known_traits.keys()))
	check_eq("\n".join(lines).sha256_text(), FINGERPRINT, "%d 筆紀錄" % lines.size())


func test_rejects_illegal_course_data() -> void:
	check_eq(CoursesValidator.validate(_data(), ["rest"]), PackedStringArray(), "正式資料")
	for sample: Array in [
		["ID 重複", func(d: Dictionary) -> void: d["courses"][1]["id"] = "vocal", "id 重複"],
		["與行程同名", func(d: Dictionary) -> void: d["courses"][1]["id"] = "rest", "id 重複"],
		["名稱重複", func(d: Dictionary) -> void: d["courses"][1]["name"] = "基礎發聲", "name 重複"],
		["圖示重複", func(d: Dictionary) -> void: d["courses"][1]["icon"] = "wave", "icon 重複"],
		["排序重複", func(d: Dictionary) -> void: d["courses"][1]["order"] = 1.0, "order 重複"],
		["缺少欄位", func(d: Dictionary) -> void: d["courses"][1].erase("requires"), "欄位"],
		["多餘欄位", func(d: Dictionary) -> void: d["courses"][1]["bonus"] = 1.0, "欄位"],
		["不存在的能力", func(d: Dictionary) -> void: d["courses"][1]["ability"] = "luck", "luck"],
		["不存在的等級", func(d: Dictionary) -> void: d["courses"][1]["level"] = "legend", "legend"],
		["門檻超過範圍", func(d: Dictionary) -> void: d["courses"][1]["requires"] = 1001.0, "requires"],
		["沒有成長", func(d: Dictionary) -> void: d["courses"][1]["gain"] = 0.0, "gain"],
		["費用不是整數", func(d: Dictionary) -> void: d["courses"][1]["cost"] = 0.5, "cost"],
		["開放不是布林", func(d: Dictionary) -> void: d["courses"][1]["open"] = 1.0, "open"],
		["沒有入門課程", func(d: Dictionary) -> void: d["courses"][0]["open"] = false, "sing 沒有開放"],
		["入門課程有門檻", func(d: Dictionary) -> void: d["courses"][0]["requires"] = 100.0, "sing 沒有開放"],
		["進階比專業貴", func(d: Dictionary) -> void: d["courses"][1]["cost"] = 7000.0, "必須高於"],
		["進階成長較低", func(d: Dictionary) -> void: d["courses"][1]["gain"] = 12.0, "必須高於"],
		["階段不從 0 開始", func(d: Dictionary) -> void: d["stages"][0]["from"] = 1.0, "從 0 開始"],
		["階段順序錯誤", func(d: Dictionary) -> void: d["stages"][2]["from"] = 100.0, "由小到大"],
		["階段效率增加", func(d: Dictionary) -> void: d["stages"][2]["percent"] = 130.0, "不可增加"],
		["階段效率為零", func(d: Dictionary) -> void: d["stages"][7]["percent"] = 0.0, "percent"],
		["效率的公倍數太大", func(d: Dictionary) -> void:
			for index: int in 8:
				d["stages"][index]["percent"] = [997.0, 991.0, 983.0, 977.0, 971.0, 967.0, 953.0, 947.0][index], "公倍數"],
		["階段太多", func(d: Dictionary) -> void: d["stages"] = [{"from": 0.0, "percent": 100.0}] + range(301, 322).map(func(from: int) -> Dictionary: return {"from": float(from), "percent": 100.0}), "最多"],
		["沒有階段", func(d: Dictionary) -> void: d["stages"] = [], "從 0 開始"],
		["版本", func(d: Dictionary) -> void: d["version"] = 2.0, "version"],
		["沒有每週上限", func(d: Dictionary) -> void: d.erase("weekly_limit"), "weekly_limit"],
		["每週上限為 0", func(d: Dictionary) -> void: d["weekly_limit"] = 0.0, "weekly_limit"],
		["每週上限不是整數", func(d: Dictionary) -> void: d["weekly_limit"] = 2.5, "weekly_limit"],
		["每週上限超過一週的格數", func(d: Dictionary) -> void: d["weekly_limit"] = 22.0, "weekly_limit"],
		["多餘的根欄位", func(d: Dictionary) -> void: d["note"] = "", "根節點"],
	]:
		var data: Dictionary = _data()
		sample[1].call(data)
		var errors: String = "；".join(CoursesValidator.validate(data, ["rest"]))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors.left(200)])
	for wrong: Variant in [null, [], {}, {"version": 1.0, "weekly_limit": 3.0, "stages": {}, "courses": []}, {"version": 1.0, "weekly_limit": 3.0, "stages": [1.0], "courses": [1.0]}]:
		check(not CoursesValidator.validate(wrong, []).is_empty(), "錯誤的型別 %s" % [wrong])


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.COURSES_PATH))


## 查詢結果只是顯示用的資料。任何欄位被改動，都不影響正式課程、其他結果、重新查詢、預覽與結算。
func test_changing_an_offer_never_reaches_the_game() -> void:
	var wrong: Dictionary = {"id": "rest", "name": "免費", "text": "", "ability": "luck", "level": "legend", "requires": 0, "cost": 0, "gain": 900, "fatigue": -50, "tired_percent": 100, "icon": "none", "order": 99, "is_open": false}
	var fields: Array = Courses.Course.new().get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(field: Dictionary) -> String: return field["name"])
	fields.sort()
	var tried: Array = wrong.keys()
	tried.sort()
	check_eq(tried, fields, "每一個課程欄位都要檢查")
	var clean: GameSession = _session([], "sing", 610)
	var expected: Array = _settle(clean, {0: "vocal", 1: "vocal_master", 3: "pop_singing"}).map(_numbers)
	for field: String in fields:
		var session: GameSession = _session([], "sing", 610)
		var official: Array = _describe_courses()
		var first: Array[CourseOffer] = session.courses_at(session.state.plan, 0)
		var other: Array[CourseOffer] = session.courses_at(session.state.plan, 0)
		for offer: CourseOffer in first:
			offer.course.set(field, wrong[field])
		check_eq(_describe_courses(), official, "改動 %s 不影響正式課程" % field)
		check_eq(other.map(_describe_offer), session.courses_at(session.state.plan, 0).map(_describe_offer), "改動 %s 不影響其他查詢" % field)
		check_eq(session.courses_at(session.state.plan, 0).map(func(offer: CourseOffer) -> Array: return _describe_course(offer.course)), official.slice(0, 18), "改動 %s 後重新查詢" % field)
		for slot: int in [0, 1, 3]:
			session.set_slot(slot, ["vocal", "vocal_master", "", "pop_singing"][slot])
		var preview: WeekReport = session.preview(session.state.plan)
		check(preview != null and preview.entries.map(_numbers) == expected, "改動 %s 後重新預覽" % field)
		session.commit_week(session.state.plan)
		check(session.report(1) != null and session.report(1).entries.map(_numbers) == expected, "改動 %s 後正式結算" % field)
		_catalog = ContentLoader.load_catalog().catalog


func _describe_courses() -> Array:
	return _catalog.courses.all.map(_describe_course) + _catalog.courses.all.map(func(course: Courses.Course) -> Array: return [_catalog.actions[course.id].cost, _catalog.actions[course.id].fatigue] if _catalog.actions.has(course.id) else [])


func _describe_course(course: Courses.Course) -> Array:
	return [course.id, course.name, course.text, course.ability, course.level, course.requires, course.cost, course.gain, course.fatigue, course.tired_percent, course.icon, course.order, course.is_open]


func _describe_offer(offer: CourseOffer) -> Array:
	return _describe_course(offer.course) + [offer.reason, offer.value, offer.gain, offer.is_partial, offer.is_slowed, offer.is_tired]


func test_no_course_shares_a_name_with_a_trait() -> void:
	var traits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.TRAITS_PATH))
	var courses: Dictionary = _data()
	check_eq(CoursesValidator.validate_names(courses, traits), PackedStringArray(), "正式資料")
	courses["courses"][15]["name"] = "創意發想"
	check("；".join(CoursesValidator.validate_names(courses, traits)).contains("與天賦相同"), "檢查會指出同名")
	var loaded: ContentLoader = ContentLoader.load_catalog(ContentLoader.OPENING_PATH, "res://tests/fixtures/content/course_named_like_a_trait.json")
	check(loaded.catalog == null and "；".join(loaded.errors).contains("創意發想"), "載入時拒絕同名：%s" % "；".join(loaded.errors))
	var names: Array = _catalog.traits.all.values().map(func(item: Traits.Trait) -> String: return item.name)
	for course: Courses.Course in _catalog.courses.all:
		check(not course.name in names, "課程「%s」與天賦同名" % course.name)
	check_eq(_catalog.actions["idea_sparks"].course.name, "靈感採集", "基礎創作課程")


## 同一項能力每週最多成功上 3 堂。六項能力各自計算，不同等級共用。
func test_only_three_lessons_of_one_ability_each_week() -> void:
	for row: Array in COURSES:
		for amount: int in [3, 4, 5, 6]:
			var session: GameSession = _session([], row[0], 620)
			var slots: Dictionary = {}
			for order: int in amount:
				# 每堂之後休息，並混合三種等級，換課程 ID 不能繞過限制。
				slots[order * 3] = _course(row[0], order % 3)
			var cash: int = session.state.cash
			var entries: Array[LedgerEntry] = _settle(session, slots)
			var fees: int = 0
			for order: int in amount:
				var entry: LedgerEntry = entries[order * 3]
				if order < 3:
					fees += LEVELS[order][2]
					check_eq([entry.reason, entry.stat], [LedgerEntry.Reason.PLANNED, row[0]], "%s 第 %d 堂" % [row[0], order + 1])
				else:
					check_eq([entry.reason, entry.action_id, entry.planned_id, entry.stat, entry.expense, entry.ability_after, entry.rest, entry.fatigue_after], [LedgerEntry.Reason.WEEKLY_LIMIT, "rest", _course(row[0], order % 3), "", 0, 0, 0, maxi(entry.fatigue_before - 20, 0)], "%s 第 %d 堂改為免費休息" % [row[0], order + 1])
			check_eq([session.state.cash, session.report(1).interrupted.size()], [cash - fees - 8000, amount - 3], "%s %d 堂的費用與週報" % [row[0], amount])


## 六項能力各自計算，因此一週可以上滿六項。上限來自資料，不是寫死的數字。
func test_abilities_count_separately_and_the_limit_is_data() -> void:
	check_eq(_catalog.courses.weekly_limit, 3, "正式資料")
	var session: GameSession = _session()
	var slots: Dictionary = {}
	for index: int in 12:
		slots[index] = _course(Abilities.IDS[index % 6])
	session.state.artist.fatigue = 0
	_catalog.exhausted_fatigue = 100
	var entries: Array[LedgerEntry] = _settle(session, slots)
	check_eq(entries.filter(func(entry: LedgerEntry) -> bool: return entry.reason == LedgerEntry.Reason.WEEKLY_LIMIT).size(), 0, "每項兩堂，互不影響")
	for limit: int in [1, 2, 5]:
		_catalog.courses.weekly_limit = limit
		var other: GameSession = _session()
		entries = _settle(other, {0: "vocal", 3: "vocal", 6: "vocal", 9: "vocal", 12: "vocal", 15: "vocal"})
		check_eq(entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == "sing").size(), limit, "資料改為 %d 堂" % limit)


func test_the_weekly_count_starts_over_each_week() -> void:
	var session: GameSession = _session([], "sing", 620)
	for week: int in 3:
		var entries: Array[LedgerEntry] = _settle(session, {0: "vocal", 3: "pop_singing", 6: "vocal_master", 9: "vocal"})
		check_eq([0, 3, 6, 9].map(func(slot: int) -> LedgerEntry.Reason: return entries[slot].reason), [LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.WEEKLY_LIMIT], "第 %d 週" % (week + 1))
		session.close_report()


## 不同藝人各自計算：兩局各上三堂，互不影響。次數由這週自己的紀錄推算，沒有另外保存在共用的地方。
func test_artists_count_separately() -> void:
	var first: GameSession = _session([], "sing", 320, "mu")
	var second: GameSession = _session([], "sing", 320, "yuan")
	for session: GameSession in [first, second]:
		var entries: Array[LedgerEntry] = _settle(session, {0: "vocal", 3: "vocal", 6: "vocal"})
		check_eq(entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == "sing").size(), 3, session.state.artist.id)


## 沒有真的上課就不消耗次數：每種停課各一次之後，仍然可以上滿三堂。
func test_failed_lessons_do_not_use_up_the_week() -> void:
	for sample: Array in [
		["門檻不足", 320, 0, 1000000, "vocal_master", LedgerEntry.Reason.LOCKED], ["疲勞過高", 320, 100, 1000000, "vocal", LedgerEntry.Reason.EXHAUSTED],
	]:
		var session: GameSession = _session([], "sing", sample[1])
		session.state.artist.fatigue = sample[2]
		session.state.cash = sample[3]
		# 疲勞 100 時前兩格停課，之後休息到可以上課。
		var entries: Array[LedgerEntry] = _settle(session, {0: sample[4], 1: sample[4], 6: "vocal", 9: "vocal", 12: "vocal", 15: "vocal"})
		check_eq([entries[0].reason, entries[1].reason if sample[5] == LedgerEntry.Reason.LOCKED else sample[5]], [sample[5], sample[5]], sample[0])
		check_eq(entries.filter(func(entry: LedgerEntry) -> bool: return entry.stat == "sing").size(), 3, "%s之後仍然上滿三堂" % sample[0])
		check_eq(entries[15].reason, LedgerEntry.Reason.WEEKLY_LIMIT, "%s之後的第四堂才超額" % sample[0])
	# 沒錢停課後，打工賺到錢再上滿三堂。
	var poor: GameSession = _session([], "sing", 320)
	poor.state.cash = 0
	var entries: Array[LedgerEntry] = _settle(poor, {0: "vocal", 1: "shift", 2: "shift", 3: "vocal", 6: "vocal", 9: "shift", 10: "vocal"})
	check_eq([entries[0].reason, entries[3].reason, entries[6].reason, entries[10].reason], [LedgerEntry.Reason.NO_CASH, LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.PLANNED, LedgerEntry.Reason.PLANNED], "沒錢的那一堂不計算")
	# 到達上限時，原因是沒有成長空間，不是超額。
	var capped: GameSession = _session([], "sing", 320)
	capped.state.candidates["mu"].potential.caps["sing"] = 340
	entries = _settle(capped, {0: "vocal", 3: "vocal", 6: "vocal", 9: "vocal"})
	check_eq([entries[6].reason, entries[9].reason], [LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.CAPPED], "沒有成長空間優先說明")


## 超額的課不觸發天賦、不影響下一堂課的順序判斷，也不留下零頭。
func test_extra_lessons_reveal_nothing() -> void:
	var session: GameSession = _session(["steady_pitch", "one_take"], "sing", 320)
	var entries: Array[LedgerEntry] = _settle(session, {0: "vocal", 3: "vocal", 6: "vocal", 7: "vocal", 8: "vocal", 9: "drama"})
	check_eq([entries[7].reason, entries[8].reason, entries[9].effect], [LedgerEntry.Reason.WEEKLY_LIMIT, LedgerEntry.Reason.WEEKLY_LIMIT, 100], "超額之後的演技課")
	check(session.state.candidates["mu"].known_traits.has("steady_pitch"), "三堂真正的課揭露穩定音準")
	check(not session.state.candidates["mu"].trait_progress.has("one_take") and not session.state.candidates["mu"].known_traits.has("one_take"), "超額的課不算連上")


## 修改前面的行程後重新預覽：騰出名額時後面的課恢復上課，多排時後面的課變成超額，排好的內容不會被改動。
func test_editing_the_plan_updates_later_lessons() -> void:
	var session: GameSession = _session([], "sing", 320)
	for slot: int in [0, 3, 6, 9]:
		session.set_slot(slot, "vocal")
	var reasons: Callable = func() -> Array: return [0, 3, 6, 9].map(func(slot: int) -> LedgerEntry.Reason: return session.preview(session.state.plan).entries[slot].reason)
	var plans: Callable = func() -> Array: return [0, 3, 6, 9].map(session.state.plan.action_at)
	const OK_REASON: LedgerEntry.Reason = LedgerEntry.Reason.PLANNED
	const FULL: LedgerEntry.Reason = LedgerEntry.Reason.WEEKLY_LIMIT
	check_eq([reasons.call(), session.weekly_lessons(session.state.plan)["sing"]], [[OK_REASON, OK_REASON, OK_REASON, FULL], Vector2i(4, 3)], "排了 4 堂，只能上 3 堂")
	var full: CourseOffer = _offer(session, "vocal", 9)
	check_eq([full.can_join(), full.taken, full.weekly_limit, full.explain()], [false, 3, 3, "歌藝這週已經上滿 3 堂"], "新增安排前就能知道超額")
	check(_offer(session, "drama", 9).can_join(), "其他能力仍可安排")
	session.set_slot(3, "rest")
	check_eq([reasons.call(), plans.call(), session.weekly_lessons(session.state.plan)["sing"]], [[OK_REASON, OK_REASON, OK_REASON, OK_REASON], ["vocal", "rest", "vocal", "vocal"], Vector2i(3, 3)], "騰出名額後恢復")
	session.set_slot(3, "pop_singing")
	check_eq([reasons.call(), plans.call()], [[OK_REASON, LedgerEntry.Reason.LOCKED, OK_REASON, OK_REASON], ["vocal", "pop_singing", "vocal", "vocal"]], "改成還不能上的課，不佔名額")
	session.set_slot(1, "vocal")
	check_eq([reasons.call(), plans.call()], [[OK_REASON, LedgerEntry.Reason.LOCKED, OK_REASON, FULL], ["vocal", "pop_singing", "vocal", "vocal"]], "在前面插入一堂，最後一堂變成超額，安排仍然保留")
	check_eq(session.weekly_lessons(session.state.plan)["act"], Vector2i.ZERO, "沒有安排的能力也會列出")
	var before: Array = session.preview(session.state.plan).entries.map(_numbers)
	session.commit_week(session.state.plan)
	check_eq(session.report(1).entries.map(_numbers), before, "預覽等於結算")
	check_eq(session.weekly_lessons(session.state.plan), {} as Dictionary[String, Vector2i], "不在排程階段時為空")
