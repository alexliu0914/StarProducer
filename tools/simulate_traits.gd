extends SceneTree
## 開發用：以正式規則大量產生天賦，輸出統計。成長比較見 tools/simulate_courses.gd。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_traits.gd -- 輸出.md [每人次數]

const GENERATED: int = 100000
## 計算倍率時採用的一般情況：第 2 堂課，沒有換課、沒有連上、不疲勞、能力 320。
const USUAL: Array = [2, 320, false, false, false]
const VALUES: Array[int] = [320, 400]

var _catalog: Catalog = ContentLoader.load_catalog().catalog
var _rules: Traits = _catalog.traits
var _count: int = GENERATED
var _lessons: Dictionary[String, Array] = {}


class Tally extends RefCounted:
	var drawn: Dictionary[String, int] = {}
	var rarities: Dictionary[String, int] = {}
	var legends: Array[int] = [0, 0, 0]
	var broken: Array[int] = [0, 0, 0]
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
	var lines: PackedStringArray = ["# 天賦的統計", "",
		"由 `tools/simulate_traits.gd` 以正式規則產生，請重新執行工具而不是修改這份文件。規則見 [TRAIT_SYSTEM](TRAIT_SYSTEM.md)，全部天賦見 [TRAIT_CATALOG](TRAIT_CATALOG.md)，成長比較見 [COURSE_SIMULATION](COURSE_SIMULATION.md)。",
		"每位新人產生 %d 次（種子 1 到 %d）。" % [_count, _count], ""]
	for id: String in _catalog.artists:
		lines.append_array(_report(id))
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
		"|能力|最低|平均|最高|", "|---|---|---|---|"])
	for ability: String in Abilities.IDS:
		lines.append("|%s|%d%%|%.1f%%|%d%%|" % [Abilities.NAMES[ability], total.low[ability], total.usual[ability] / float(_count), total.high[ability]])
	lines.append_array(["", "倍率達到 180%% 上限或 60%% 下限的情況佔所有「人物、能力、上課情況」的 %.3f%%。" % (total.clamped * 100.0 / (_count * Abilities.IDS.size() * _lessons["sing"].size())), ""])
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
		var legends: int = 0
		for index: int in ids.size():
			var item: Traits.Trait = _rules.all[ids[index]]
			tally.drawn[item.id] = tally.drawn.get(item.id, 0) + 1
			if item.kind == Traits.Kind.POSITIVE:
				tally.rarities[item.rarity] = tally.rarities.get(item.rarity, 0) + 1
				legends += int(item.rarity == "legendary")
			for other: int in index:
				tally.broken[0] += int(ids[index] == ids[other])
				tally.broken[1] += int(_rules.are_conflicting(ids[index], ids[other]))
		tally.legends[legends] += 1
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
