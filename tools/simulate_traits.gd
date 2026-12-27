extends SceneTree
## 開發用：以正式規則大量產生天賦並比較成長，輸出統計。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_traits.gd -- 輸出.md [每人次數]

const GENERATED: int = 100000
const CHECKPOINTS: Array[int] = [4, 12, 52]
## 計算倍率時採用的一般情況：第 2 堂課，沒有換課、沒有連上、不疲勞、能力 320。
const USUAL: Array = [2, 320, false, false, false]
const VALUES: Array[int] = [320, 400]
## 每週的 [打工, 主要課程, 另一種課程] 格子，其餘休息。
const PLANS: Dictionary[String, Array] = {
	"標準：6 份打工、2 堂主要課程": [[0, 3, 6, 9, 12, 15], [1, 4], []],
	"混合：6 份打工、連續 2 堂主要課程、2 堂另一種課程": [[0, 3, 6, 9, 12, 15], [1, 2], [4, 7]],
	"密集：6 份打工、6 堂主要課程": [[0, 3, 6, 9, 12, 15], [1, 4, 7, 10, 13, 16], []],
}
const FLOOR: String = "下限 60%（目前的天賦達不到，另外指定）"
## 人物、名稱、核心、正面、負面。沒有作用的位置放只影響舞藝、魅力、口才或創作的天賦。
const CASES: Array[Array] = [
	["mu", "無天賦基準", ["writing_spark", "quick_wit"], ["ideas", "camera_ease"], "stiff"],
	["mu", "只有核心（天生好嗓）", ["born_voice", "writing_spark"], ["ideas", "camera_ease"], "stiff"],
	["mu", "普通（情感細膩、節奏感）", ["born_voice", "writing_spark"], ["sensitive", "rhythm"], "stiff"],
	["mu", "優秀（穩定音準、旋律感）", ["born_voice", "writing_spark"], ["steady_pitch", "melodic"], "stiff"],
	["mu", "稀有（絕佳樂感、聲線多變）", ["born_voice", "writing_spark"], ["musicality", "many_voices"], "stiff"],
	["mu", "史詩（絕對音感、一鏡到底）", ["born_voice", "writing_spark"], ["absolute_pitch", "one_take"], "stiff"],
	["mu", "傳奇（天籟之音、舞台王者），達到上限 180%", ["born_voice", "writing_spark"], ["heavenly_voice", "stage_king"], "stiff"],
	["mu", "正負混合（絕對音感、完美主義）", ["born_voice", "writing_spark"], ["absolute_pitch", "camera_ease"], "perfectionist"],
	["mu", "沒有正面，只有弱點（容易緊張）", ["born_voice", "writing_spark"], ["ideas", "camera_ease"], "nervous"],
	["mu", FLOOR, ["writing_spark", "quick_wit"], ["ideas", "camera_ease"], "stiff"],
	["yuan", "無天賦基準", ["writing_spark", "quick_wit"], ["ideas", "camera_ease"], "stiff"],
	["yuan", "只有核心（沉浸式演技）", ["immersion", "quick_wit"], ["ideas", "camera_ease"], "stiff"],
	["yuan", "普通（善於觀察、表情自然）", ["immersion", "quick_wit"], ["observant", "natural_face"], "stiff"],
	["yuan", "稀有（情緒掌控、即興演出）", ["immersion", "quick_wit"], ["emotion_control", "improviser"], "stiff"],
	["yuan", "史詩（過目不忘、百變演員）", ["immersion", "quick_wit"], ["photographic", "chameleon"], "stiff"],
	["yuan", "傳奇（戲魂、全能奇才），達到上限 180%", ["immersion", "quick_wit"], ["theatre_soul", "all_rounder"], "stiff"],
	["yuan", "正負混合（情緒掌控、慢熱）", ["immersion", "quick_wit"], ["emotion_control", "ideas"], "slow_starter"],
]

var _catalog: Catalog = ContentLoader.load_catalog().catalog
var _rules: Traits = _catalog.traits
var _count: int = GENERATED
var _lessons: Dictionary[String, Array] = {}


class Tally extends RefCounted:
	var drawn: Dictionary[String, int] = {}
	var rarities: Dictionary[String, int] = {}
	var legends: Array[int] = [0, 0, 0]
	var broken: Array[int] = [0, 0, 0]
	var idle: Array[int] = [0, 0, 0, 0]
	var low: Dictionary[String, int] = {}
	var high: Dictionary[String, int] = {}
	var usual: Dictionary[String, int] = {}
	var clamped: int = 0


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() > 1:
		_count = arguments[1].to_int()
	for ability: String in Abilities.IDS:
		_lessons[ability] = _every_lesson(ability)
	var lines: PackedStringArray = ["# 天賦的統計與成長比較", "",
		"由 `tools/simulate_traits.gd` 以正式規則產生，請重新執行工具而不是修改這份文件。規則見 [TRAIT_SYSTEM](TRAIT_SYSTEM.md)，全部天賦見 [TRAIT_CATALOG](TRAIT_CATALOG.md)。",
		"每位新人產生 %d 次（種子 1 到 %d）。" % [_count, _count], ""]
	for id: String in _catalog.artists:
		lines.append_array(_report(id))
	lines.append_array(_growth())
	var file: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _report(id: String) -> PackedStringArray:
	var total: Tally = _count_all(id)
	var lines: PackedStringArray = ["## %s" % _catalog.artists[id].name, "", "### 稀有度", "|稀有度|設定|實際|誤差（百分點）|", "|---|---|---|---|"]
	for rarity: Traits.Rarity in _rules.rarities:
		var share: float = total.rarities.get(rarity.id, 0) * 50.0 / _count
		lines.append("|%s|%d%%|%.3f%%|%+.3f|" % [rarity.name, rarity.weight, share, share - rarity.weight])
	lines.append_array(["", "* 至少一個傳奇：%.3f%%（理論 1.99%%）。兩個傳奇：%.3f%%（理論 0.01%%）。" % [(total.legends[1] + total.legends[2]) * 100.0 / _count, total.legends[2] * 100.0 / _count],
		"* 重複 %d 次、互斥 %d 次、無法生成 %d 次。" % total.broken,
		"* 先抽稀有度，再從該稀有度的合法天賦抽一次，因此排除互斥不會改變稀有度比例。", ""])
	lines.append_array(["### 每一項天賦的次數", "|種類|天賦|次數|佔同種類|平均分配時|", "|---|---|---|---|---|"])
	for kind: String in _groups():
		var ids: Array[String] = _groups()[kind]
		var sum: int = 0
		for item: String in ids:
			sum += total.drawn.get(item, 0)
		var possible: int = ids.filter(func(item: String) -> bool: return total.drawn.has(item)).size()
		for item: String in ids:
			lines.append("|%s|%s|%d|%.2f%%|%s|" % [kind, _rules.all[item].name, total.drawn.get(item, 0), total.drawn.get(item, 0) * 100.0 / maxi(sum, 1),
				"%.2f%%" % (100.0 / possible) if total.drawn.has(item) else "與核心天賦互斥，不會出現"])
	lines.append_array(["", "### 各能力的成長倍率", "最低與最高涵蓋所有上課情況（第幾堂、換課、連上、疲勞、能力高低）。平均為一般情況：第 2 堂課，沒有換課、沒有連上、不疲勞、能力 320。",
		"|能力|最低|平均|最高|目前有課程|", "|---|---|---|---|---|"])
	for ability: String in Abilities.IDS:
		lines.append("|%s|%d%%|%.1f%%|%d%%|%s|" % [Abilities.NAMES[ability], total.low[ability], total.usual[ability] / float(_count), total.high[ability], "有" if _catalog.has_course(ability) else "還沒有"])
	lines.append_array(["", "倍率達到 180%% 上限或 60%% 下限的情況佔所有「人物、能力、上課情況」的 %.3f%%。" % (total.clamped * 100.0 / (_count * Abilities.IDS.size() * _lessons["sing"].size())), "",
		"### 還沒有作用的隨機天賦", "目前只有歌藝與演技課程，只影響其他能力的天賦要等對應的課程開放才會作用，也才會揭露。",
		"|三項隨機天賦與特質中還沒有作用的數量|比例|", "|---|---|"])
	for amount: int in 4:
		lines.append("|%d 項|%.2f%%|" % [amount, total.idle[amount] * 100.0 / _count])
	lines.append("")
	return lines


func _count_all(id: String) -> Tally:
	var tally: Tally = Tally.new()
	var cores: Array[String] = _catalog.artists[id].core_traits.duplicate()
	for ability: String in Abilities.IDS:
		tally.low[ability] = 1000
		tally.high[ability] = 0
		tally.usual[ability] = 0
	for seed_value: int in range(1, _count + 1):
		var traits: TraitSet = TraitRules.generate(_rules, cores, seed_value, id)
		var ids: Array[String] = traits.ids()
		if ids.size() != 5 or ids.has(""):
			tally.broken[2] += 1
			continue
		var idle: int = 0
		var legends: int = 0
		for index: int in ids.size():
			var item: Traits.Trait = _rules.all[ids[index]]
			tally.drawn[item.id] = tally.drawn.get(item.id, 0) + 1
			idle += int(item.kind != Traits.Kind.CORE and not _is_active(item))
			if item.kind == Traits.Kind.POSITIVE:
				tally.rarities[item.rarity] = tally.rarities.get(item.rarity, 0) + 1
				legends += int(item.rarity == "legendary")
			for other: int in index:
				tally.broken[0] += int(ids[index] == ids[other])
				tally.broken[1] += int(_rules.are_conflicting(ids[index], ids[other]))
		tally.legends[legends] += 1
		tally.idle[idle] += 1
		for ability: String in Abilities.IDS:
			tally.usual[ability] += TraitRules.percent(_rules, traits, _lesson(ability, USUAL))
			for lesson: TraitRules.Lesson in _lessons[ability]:
				var percent: int = TraitRules.percent(_rules, traits, lesson)
				tally.low[ability] = mini(tally.low[ability], percent)
				tally.high[ability] = maxi(tally.high[ability], percent)
				tally.clamped += int(percent == _rules.lowest_percent or percent == _rules.highest_percent)
	return tally


## 依稀有度與種類分組，依 ID 排序。
func _groups() -> Dictionary[String, Array]:
	var groups: Dictionary[String, Array] = {}
	for rarity: Traits.Rarity in _rules.rarities:
		groups[rarity.name] = TraitRules.candidates(_rules, Traits.Kind.POSITIVE, rarity.id, [])
	groups["弱點"] = TraitRules.candidates(_rules, Traits.Kind.NEGATIVE, "", [])
	return groups


func _is_active(item: Traits.Trait) -> bool:
	return item.effects.any(func(effect: Traits.Effect) -> bool: return effect.abilities.any(_catalog.has_course))


## 所有可能的上課情況。第一堂課不會是換課或連上，換課與連上也不會同時成立。
func _every_lesson(ability: String) -> Array:
	var lessons: Array = []
	for order: int in [1, 2, 3]:
		for value: int in VALUES:
			for is_tired: bool in [false, true]:
				for state: Array in [[false, false], [true, false], [false, true]]:
					if order > 1 or state == [false, false]:
						lessons.append(_lesson(ability, [order, value, state[0], state[1], is_tired]))
	return lessons


func _lesson(ability: String, about: Array) -> TraitRules.Lesson:
	var lesson: TraitRules.Lesson = TraitRules.Lesson.new()
	lesson.ability = ability
	lesson.order = about[0]
	lesson.value = about[1]
	lesson.is_switched = about[2]
	lesson.is_streak = about[3]
	lesson.is_tired = about[4]
	return lesson


func _growth() -> PackedStringArray:
	var lines: PackedStringArray = ["## 四週、十二週、五十二週的成長", "",
		"以正式結算規則執行，公司分成 70%，主能力由 320 開始、上限 900。每堂課的基礎成長是 12，經濟數值、課程費用與潛力範圍都沒有改變，只在模擬中把遊戲延長到 52 週。",
		"「實際倍率」為到達上限前全部課程的平均。無天賦基準的天賦只影響目前沒有課程的能力。", ""]
	for plan: String in PLANS:
		lines.append_array(["### %s" % plan, "|人物|天賦|4 週|12 週|52 週|到達上限|比基準早|實際倍率|每週被迫休息|", "|---|---|---|---|---|---|---|---|---|"])
		var base: int = 0
		for case: Array in CASES:
			var result: Dictionary = _play(case, PLANS[plan])
			if case[1] == "無天賦基準":
				base = result["capped"]
			lines.append("|%s|%s|%d|%d|%d|%s|%s|%.1f%%|%.1f|" % ([_catalog.artists[case[0]].name, case[1]] + result["values"]
				+ ["第 %d 週" % result["capped"] if result["capped"] else "52 週內沒有", "%d 週" % (base - result["capped"]) if result["capped"] else "—", result["percent"], result["forced"]]))
		lines.append("")
	return lines


func _play(case: Array, slots: Array) -> Dictionary:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = CHECKPOINTS[-1]
	if case[1] == FLOOR:
		catalog.traits.highest_percent = catalog.traits.lowest_percent
	var session: GameSession = Baseline.new_game(catalog, 42)
	var traits: TraitSet = TraitSet.new()
	traits.generation = _rules.generation
	traits.cores.assign(case[2])
	traits.positives.assign(case[3])
	traits.negative = case[4]
	session.state.candidates[case[0]].traits = traits
	Scout.sign(session, case[0], 70)
	var main: String = "sing" if case[0] == "mu" else "act"
	var values: Array[int] = []
	var percents: Array[int] = []
	var capped: int = 0
	var forced: int = 0
	while session.state.phase != GameState.Phase.FINISHED:
		for index: int in slots.size():
			for slot: int in slots[index]:
				session.set_slot(slot, "shift" if index == 0 else ("vocal" if (index == 1) == (main == "sing") else "drama"))
		var week: int = session.state.week
		session.commit_week(session.state.plan)
		for entry: LedgerEntry in session.state.ledger[week]:
			forced += int(entry.reason in [LedgerEntry.Reason.EXHAUSTED, LedgerEntry.Reason.NO_CASH])
			if entry.stat == main and entry.ability_before < 900:
				percents.append(entry.effect)
		var value: int = session.state.artist.abilities[main]
		if capped == 0 and value == 900:
			capped = week
		if week in CHECKPOINTS:
			values.append(value)
		session.close_report()
	if session.is_bankrupt() or values.size() != CHECKPOINTS.size():
		push_error("%s 在 52 週前破產，無法比較" % case[1])
	var sum: int = 0
	for percent: int in percents:
		sum += percent
	return {"values": values, "capped": capped, "percent": sum / float(maxi(percents.size(), 1)), "forced": forced / float(CHECKPOINTS[-1])}
