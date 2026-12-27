extends SceneTree
## 開發用：以正式產生規則大量建立新人，輸出能力、潛力與資質的統計。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_abilities.gd -- 輸出.md

const GENERATED: int = 100000
## 另外建立完整的新遊戲，確認與單獨產生的結果相同。
const NEW_GAMES: int = 10000
const EXAMPLES: int = 10
const SSS: int = 950
## 前六欄為初始值，後六欄為潛力上限。
const COLUMNS: int = 12


## 一群人的加總，足以算出平均、標準差與相關係數。
class Tally extends RefCounted:
	var count: int = 0
	var low: PackedInt32Array = []
	var high: PackedInt32Array = []
	var sum: PackedFloat64Array = []
	var products: PackedFloat64Array = []

	func _init() -> void:
		low.resize(COLUMNS)
		low.fill(Abilities.MAXIMUM + 1)
		high.resize(COLUMNS)
		high.fill(-1)
		sum.resize(COLUMNS)
		products.resize(COLUMNS * COLUMNS)

	func add(row: PackedInt32Array) -> void:
		count += 1
		for first: int in COLUMNS:
			var value: int = row[first]
			low[first] = mini(low[first], value)
			high[first] = maxi(high[first], value)
			sum[first] += value
			for second: int in range(first, COLUMNS):
				products[first * COLUMNS + second] += value * row[second]

	func merge(other: Tally) -> void:
		count += other.count
		for index: int in COLUMNS:
			low[index] = mini(low[index], other.low[index])
			high[index] = maxi(high[index], other.high[index])
			sum[index] += other.sum[index]
		for index: int in products.size():
			products[index] += other.products[index]

	func mean(column: int) -> float:
		return sum[column] / count

	func covariance(first: int, second: int) -> float:
		return products[mini(first, second) * COLUMNS + maxi(first, second)] / count - mean(first) * mean(second)

	func deviation(column: int) -> float:
		return sqrt(covariance(column, column))

	func correlation(first: int, second: int) -> float:
		return covariance(first, second) / deviation(first) / deviation(second)


var _catalog: Catalog = ContentLoader.load_catalog().catalog


func _initialize() -> void:
	var lines: PackedStringArray = ["# 六維能力與混合潛力的統計", "",
		"由 `tools/simulate_abilities.gd` 以正式規則產生，請重新執行工具而不是修改這份文件。規則見 [ABILITY_SYSTEM](ABILITY_SYSTEM.md)。",
		"每位新人產生 %d 次（種子 1 到 %d），另外建立 %d 局完整的新遊戲核對結果相同。**內容包含玩家看不到的潛力與資質，只供審查。**" % [GENERATED, GENERATED, NEW_GAMES], ""]
	for id: String in _catalog.artists:
		lines.append_array(_report(id))
	for id: String in _catalog.artists:
		lines.append_array(_examples(id))
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


## 標準攻略上完 lessons 堂基礎課程後的徵選分數：主能力 + 45 排練加分 - 15 疲勞。不計算天賦。
func _standard_score(potential: Potential, ability: String, lessons: int) -> int:
	var growth: AbilityRules.Growth = AbilityRules.Growth.new()
	growth.value = potential.start[ability]
	for lesson: int in lessons:
		growth = AbilityRules.grow(growth.value, growth.rest, AbilityRules.growth_of(12, _catalog.courses.stage_percent(growth.value), 100, 100), potential.caps[ability])
	return growth.value + 30


func _report(id: String) -> PackedStringArray:
	var template: Abilities.Template = _catalog.abilities.templates[_catalog.artists[id].template]
	var groups: Dictionary[String, Tally] = {}
	for aptitude: Abilities.Aptitude in _catalog.abilities.aptitudes:
		groups[aptitude.id] = Tally.new()
	var outside: int = 0
	var drawn: Array[Dictionary] = []
	for column: int in COLUMNS:
		drawn.append({})
	var top: Dictionary[String, Array] = {}
	var surpassed: int = 0
	var highest: int = 0
	var ready: Array[int] = [0, 0]
	var main: String = template.signature[0]
	for seed_value: int in range(1, GENERATED + 1):
		var potential: Potential = _generate(id, seed_value)
		var row: PackedInt32Array = []
		var sss: int = 0
		for ability: String in Abilities.IDS:
			row.append(potential.start[ability])
		for ability: String in Abilities.IDS:
			row.append(potential.caps[ability])
			sss += int(potential.caps[ability] >= SSS)
			var span: Abilities.Span = template.spans[ability]
			outside += int(potential.start[ability] < span.start_from or potential.start[ability] > span.start_to or potential.caps[ability] < span.cap_from or potential.caps[ability] > span.cap_to or potential.start[ability] > potential.caps[ability])
		groups[potential.aptitude].add(row)
		for column: int in COLUMNS:
			drawn[column][row[column]] = true
		highest += int(Abilities.IDS.any(func(ability: String) -> bool: return potential.start[ability] > potential.start[main]))
		if not top.has(potential.aptitude):
			top[potential.aptitude] = [0, 0, 0]
		for index: int in 3:
			top[potential.aptitude][index] += int(sss >= [1, 2, 3][index])
		surpassed += int(Abilities.IDS.any(func(ability: String) -> bool: return not ability in template.signature and potential.start[ability] > potential.start[main]))
		ready[0] += int(_standard_score(potential, main, 4) > 380)
		ready[1] += int(_standard_score(potential, main, 8) > 440)
	var total: Tally = Tally.new()
	for group: Tally in groups.values():
		total.merge(group)
	var lines: PackedStringArray = ["## %s（%s）" % [_catalog.artists[id].name, template.name], "", "### 初始值與潛力上限",
		"|能力|初始 平均|最小|最大|標準差|規格|潛力 平均|最小|最大|標準差|規格|", "|---|---|---|---|---|---|---|---|---|---|---|"]
	for index: int in Abilities.IDS.size():
		var span: Abilities.Span = template.spans[Abilities.IDS[index]]
		lines.append("|%s|%.1f|%d|%d|%.1f|%d～%d|%.1f|%d|%d|%.1f|%d～%d|" % [Abilities.NAMES[Abilities.IDS[index]],
			total.mean(index), total.low[index], total.high[index], total.deviation(index), span.start_from, span.start_to,
			total.mean(index + 6), total.low[index + 6], total.high[index + 6], total.deviation(index + 6), span.cap_from, span.cap_to])
	var missing: int = 0
	for index: int in Abilities.IDS.size():
		var span: Abilities.Span = template.spans[Abilities.IDS[index]]
		missing += span.start_to - span.start_from + 1 - drawn[index].size() + span.cap_to - span.cap_from + 1 - drawn[index + 6].size()
	lines.append_array(["", "超出規格或潛力低於初始值的次數：%d。規格範圍內的每一個整數中，從未抽到的有 %d 個。" % [outside, missing], "",
		"### 資質分布與平均潛力", "|資質|規格|實際|六項平均潛力|比普通人多|至少 1 項 SSS|至少 2 項|至少 3 項|", "|---|---|---|---|---|---|---|---|"])
	var base: float = 0.0
	for aptitude: Abilities.Aptitude in _catalog.abilities.aptitudes:
		var group: Tally = groups[aptitude.id]
		var average: float = 0.0
		for index: int in 6:
			average += group.mean(index + 6) / 6.0
		if base == 0.0:
			base = average
		var shares: Array = top[aptitude.id].map(func(amount: int) -> float: return amount * 100.0 / group.count)
		lines.append("|%s|%d%%|%.2f%%|%.1f|%.1f|%.1f%%|%.1f%%|%.1f%%|" % ([aptitude.name, aptitude.weight, group.count * 100.0 / GENERATED, average, average - base] + shares))
	var everyone: Array = [0, 0, 0]
	for amounts: Array in top.values():
		for index: int in 3:
			everyone[index] += amounts[index]
	lines.append("|全部|100%%|100%%||| %.1f%%|%.1f%%|%.1f%%|" % everyone.map(func(amount: int) -> float: return amount * 100.0 / GENERATED))
	lines.append_array(["", "### 能力之間的相關性", "|比較|最大的相關係數絕對值|說明|", "|---|---|---|",
		"|不同能力的初始值|%.3f|應接近 0|" % _strongest(total, range(6), range(6)),
		"|初始值與潛力|%.3f|應接近 0，看到初始值推不出潛力|" % _strongest(total, range(6), range(6, 12)),
		"|不同能力的潛力，全部的人|%.3f|由資質造成，屬於設計|" % _strongest(total, range(6, 12), range(6, 12)),
		"|不同能力的潛力，相同資質|%.3f|應接近 0。取自人數最多的三種資質|" % ["ordinary", "promising", "rising"].map(func(name: String) -> float: return _strongest(groups[name], range(6, 12), range(6, 12))).max(),
		"", "### 其他觀察",
		"* 開局時有非招牌能力高於%s的比例：%.1f%%。連同另一項招牌能力計算為 %.1f%%。" % [Abilities.NAMES[main], surpassed * 100.0 / GENERATED, highest * 100.0 / GENERATED],
		"* 以現有的標準攻略計算，%s的初始值足以在第 2 週勝過 380 分的比例為 %.1f%%，第 4 週勝過 440 分的比例為 %.1f%%。原本的固定 320 兩次都會勝，因此 P1.5 必須重新設計對手分數。" % [Abilities.NAMES[main], ready[0] * 100.0 / GENERATED, ready[1] * 100.0 / GENERATED], ""])
	var different: int = 0
	for seed_value: int in range(1, NEW_GAMES + 1):
		var potential: Potential = GameSession.new_game(_catalog, seed_value).state.candidates[id].potential
		var expected: Potential = _generate(id, seed_value)
		different += int(potential.aptitude != expected.aptitude or potential.start != expected.start or potential.caps != expected.caps)
	lines.append_array(["完整新遊戲 %d 局中，與單獨產生結果不同的有 %d 局。" % [NEW_GAMES, different], ""])
	return lines


func _strongest(tally: Tally, first: Array, second: Array) -> float:
	var result: float = 0.0
	for a: int in first:
		for b: int in second:
			if a != b:
				result = maxf(result, absf(tally.correlation(a, b)))
	return result


func _examples(id: String) -> PackedStringArray:
	var lines: PackedStringArray = ["## %s的 %d 組不同開局" % [_catalog.artists[id].name, EXAMPLES], "", "每格為「初始值／潛力上限」。",
		"|種子|資質|%s|" % "|".join(Abilities.IDS.map(func(ability: String) -> String: return Abilities.NAMES[ability])), "|---|---|---|---|---|---|---|---|"]
	for seed_value: int in range(1, EXAMPLES + 1):
		var potential: Potential = _generate(id, seed_value)
		lines.append("|%d|%s|%s|" % [seed_value, _catalog.abilities.aptitude(potential.aptitude).name,
			"|".join(Abilities.IDS.map(func(ability: String) -> String: return "%d／%d" % [potential.start[ability], potential.caps[ability]]))])
	lines.append("")
	return lines


func _generate(id: String, seed_value: int) -> Potential:
	return AbilityRules.generate(_catalog.abilities, _catalog.artists[id].template, seed_value, id)
