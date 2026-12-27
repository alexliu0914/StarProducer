extends TestCase
## 培訓課程：資料、門檻、能力階段、成長公式、替代休息、天賦的實際效果、揭露與行程查詢。

## 規格的 18 門課程，刻意不從資料讀取：能力、基礎、進階、專業。
const COURSES: Array[Array] = [
	["sing", ["vocal", "基礎發聲"], ["pop_singing", "流行演唱"], ["vocal_master", "專業聲樂指導"]],
	["act", ["drama", "表情訓練"], ["scene_acting", "情境表演"], ["drama_master", "戲劇大師班"]],
	["dance", ["rhythm_basics", "基礎律動"], ["pop_dance", "流行舞蹈"], ["choreography", "專業編舞"]],
	["charm", ["posture", "儀態訓練"], ["camera_styling", "鏡頭造型"], ["star_image", "明星形象塑造"]],
	["speech", ["speech_basics", "基礎表達"], ["hosting", "主持訓練"], ["improv_show", "即興綜藝實戰"]],
	["create", ["idea_sparks", "創意發想"], ["songwriting", "詞曲創作"], ["production", "專業作品製作"]],
]
## 等級、門檻、費用、基礎成長、疲勞。
const LEVELS: Array[Array] = [["basic", 0, 1500, 12, 15], ["advanced", 400, 3000, 18, 20], ["professional", 600, 6000, 26, 25]]
## 每個能力階段的第一個與最後一個數值。
const STAGES: Array[Array] = [[0, 199, 120], [200, 299, 110], [300, 399, 100], [400, 549, 75], [550, 699, 50], [700, 849, 25], [850, 949, 10], [950, 1000, 5]]
const POINT: int = 1000000
## Linux 與 Windows 都必須得到的結果：隨機行程四週的全部帳本。
const FINGERPRINT: String = "0317eae6ee7e8067392671976db59928e7f0f062f50169be1451561cba79712b"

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
				check_eq([entry.stage, _exact(entry)], [stage[2], mini(value * POINT + 12 * stage[2] * 10000, Abilities.MAXIMUM * POINT)], "能力 %d 上一堂基礎課" % value)


## 規格的範例：18 × 75% × 120% = 16.2，疲勞時 8.1。
func test_the_worked_example() -> void:
	for sample: Array in [[0, 516200000], [49, 516200000], [50, 508100000], [79, 508100000]]:
		var session: GameSession = _session(["born_voice"], "sing", 500)
		session.state.artist.fatigue = sample[0]
		check_eq(_exact(_settle(session, {0: "pop_singing"})[0]), sample[1], "疲勞 %d" % sample[0])


## 四個倍率全部相乘後才取整。最小的成長是 12 × 5% × 60% × 50% = 0.18，也不會遺失。
func test_no_multiplier_is_rounded_early() -> void:
	for gain: int in [12, 18, 26]:
		for stage: int in [120, 110, 100, 75, 50, 25, 10, 5]:
			for effect: int in [60, 97, 103, 120, 180]:
				for condition: int in [50, 100]:
					var each: int = gain * stage * effect * condition
					check_eq(AbilityRules.growth_of(gain, stage, effect, condition), each, "乘積")
					var growth: AbilityRules.Growth = AbilityRules.Growth.new()
					for lesson: int in 15:
						growth = AbilityRules.grow(growth.value, growth.rest, each, 1000000)
					check_eq(growth.value * POINT + growth.rest, each * 15, "%d × %d%% × %d%% × %d%% 上 15 堂" % [gain, stage, effect, condition])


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
					exact += 12 * entry.stage * entry.effect * entry.condition
					check_eq(_exact(entry), exact, "%s 第 %d 週" % [traits, week + 1])
			session.close_report()


func test_a_course_can_unlock_in_the_middle_of_the_week() -> void:
	var session: GameSession = _session([], "sing", 395)
	session.set_slot(0, "pop_singing")
	session.set_slot(1, "vocal")
	session.set_slot(3, "pop_singing")
	var preview: WeekReport = session.preview(session.state.plan)
	check_eq([preview.entries[0].reason, preview.entries[1].ability_after, preview.entries[3].reason, preview.entries[3].ability_before], [LedgerEntry.Reason.LOCKED, 407, LedgerEntry.Reason.PLANNED, 407], "星期一達到 407，星期二可以上流行演唱")
	check_eq(session.courses_at(session.state.plan, 1).filter(func(offer: CourseOffer) -> bool: return offer.can_join() and offer.course.ability == "sing").size(), 1, "第 2 格只能上基礎發聲")
	check_eq(session.courses_at(session.state.plan, 3).filter(func(offer: CourseOffer) -> bool: return offer.can_join() and offer.course.ability == "sing").size(), 2, "第 4 格已經可以上流行演唱")
	session.commit_week(session.state.plan)
	check_eq(session.report(1).entries.map(_numbers), preview.entries.map(_numbers), "預覽等於結算")


func _numbers(entry: LedgerEntry) -> Array:
	return [entry.reason, entry.action_id, entry.cash_after, entry.stat, entry.ability_before, entry.ability_after, entry.gain, entry.stage, entry.effect, entry.condition, entry.rest, entry.fatigue_after]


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
func test_offers_do_not_leak_hidden_information() -> void:
	var seen: Array = []
	for cap: int in [700, 1000]:
		var session: GameSession = _session(["heavenly_voice"], "sing", 450)
		session.state.candidates["mu"].potential.caps["sing"] = cap
		seen.append(session.courses_at(session.state.plan, 0).map(func(offer: CourseOffer) -> Array: return [offer.course.id, offer.reason, offer.value, offer.gain, offer.is_partial, offer.is_slowed, offer.is_tired, offer.explain()]))
	check_eq(seen[0], seen[1], "上限 700 與 1000")
	var fields: Array = CourseOffer.new().get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(field: Dictionary) -> String: return field["name"])
	check_eq(fields, ["course", "reason", "value", "gain", "is_partial", "is_slowed", "is_tired"], "新增欄位時必須確認不會洩漏天賦倍率或潛力上限")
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
		["沒有階段", func(d: Dictionary) -> void: d["stages"] = [], "從 0 開始"],
		["版本", func(d: Dictionary) -> void: d["version"] = 2.0, "version"],
		["多餘的根欄位", func(d: Dictionary) -> void: d["note"] = "", "根節點"],
	]:
		var data: Dictionary = _data()
		sample[1].call(data)
		var errors: String = "；".join(CoursesValidator.validate(data, ["rest"]))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors.left(200)])
	for wrong: Variant in [null, [], {}, {"version": 1.0, "stages": {}, "courses": []}, {"version": 1.0, "stages": [1.0], "courses": [1.0]}]:
		check(not CoursesValidator.validate(wrong, []).is_empty(), "錯誤的型別 %s" % [wrong])


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.COURSES_PATH))
