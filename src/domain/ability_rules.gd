class_name AbilityRules
extends RefCounted
## 能力的產生、等級與成長。全部是純函式。

## 獨立亂數的用途。新增用途不會改變既有的結果。
const APTITUDE: String = "aptitude"
const START: String = "start"
const CAP: String = "cap"
## 1 點能力。成長等於基礎點數乘以三個百分比，因此以百萬分之一點計算就能完全精確。
const POINT: int = 1000000
## 訓練量最大為 1000 × 1000% × 1000%，乘上這個數字仍在 64 位元整數的範圍內。
const COMMON_LIMIT: int = 1000000000


## 一次訓練的結果。
class Growth extends RefCounted:
	var value: int
	## 還不足 1 點的成長，以百萬分之一點為單位，0 到 999999。
	var rest: int
	## 途中跨進的階段，每一筆為 (起點, 效率百分比)。沒有跨階段時為空。
	var crossed: Array[Vector2i] = []


## 決定一位人物的初始能力、潛力上限與資質。結果只取決於傳入的內容，與呼叫順序及其他人物無關。
static func generate(rules: Abilities, template_id: String, seed_value: int, artist_id: String) -> Potential:
	var template: Abilities.Template = rules.templates[template_id]
	var aptitude: Abilities.Aptitude = _pick_aptitude(rules, _stream(rules, seed_value, APTITUDE, artist_id))
	var potential: Potential = Potential.new()
	potential.generation = rules.generation
	potential.aptitude = aptitude.id
	for ability: String in template.spans:
		var span: Abilities.Span = template.spans[ability]
		potential.start[ability] = _stream(rules, seed_value, START, artist_id, ability).roll(span.start_from, span.start_to)
		var rng: SeededRng = _stream(rules, seed_value, CAP, artist_id, ability)
		var cap: int = rng.roll(span.cap_from, span.cap_to)
		for extra: int in aptitude.rolls - 1:
			var next: int = rng.roll(span.cap_from, span.cap_to)
			cap = maxi(cap, next) if aptitude.keeps_highest else mini(cap, next)
		potential.caps[ability] = cap
	return potential


## 能力等級一律即時計算，不寫入存檔。
static func grade_of(rules: Abilities, value: int) -> String:
	var result: String = rules.grades[0].id
	for grade: Abilities.Grade in rules.grades:
		if value >= grade.from:
			result = grade.id
	return result


## 一堂課的成長。訓練量依序花在實際經過的能力階段：每個階段升 1 點需要的訓練量不同，跨過門檻後，剩下的訓練量改用下一段的效率。
##
## work 為訓練量，等於基礎成長 × 天賦 × 疲勞，乘上效率百分比就是百萬分之一點的成長。只供試算的規則可以用 parts 把訓練量再細分。
## stages 為目前與之後的階段，每一筆為 (起點, 效率百分比)，見 Courses.stages_from。
##
## 訓練量先乘上所有效率的公倍數，因此每個階段的單價都是整數，跨過門檻時沒有任何捨去。
## 只在最後不足百萬分之一點時捨去一次，所以相同條件下，能力較高的人上完課不會反而較低。
## 到達個人上限或 1000 時停止，零頭歸零，不會囤積到之後使用。
static func train(value: int, rest: int, work: int, stages: Array[Vector2i], cap: int, parts: int = 1) -> Growth:
	var growth: Growth = Growth.new()
	var common: int = common_multiple(stages)
	var left: int = work * common
	var position: int = value * POINT + rest
	var limit: int = mini(cap, Abilities.MAXIMUM) * POINT
	for index: int in stages.size():
		if index > 0:
			growth.crossed.append(stages[index])
		var price: int = common * parts / stages[index].y
		var end: int = mini(limit, stages[index + 1].x * POINT) if index + 1 < stages.size() else limit
		var gained: int = mini(left / price, end - position)
		position += gained
		left -= gained * price
		if position < end or position == limit or left == 0:
			break
	growth.value = position / POINT
	growth.rest = position % POINT if position < limit else 0
	return growth


## 所有階段效率的最小公倍數。超過 COMMON_LIMIT 時回傳 0，因為訓練量乘上它可能超過 64 位元整數。
static func common_multiple(stages: Array[Vector2i]) -> int:
	var result: int = 1
	for stage: Vector2i in stages:
		var divisor: int = result
		var remainder: int = stage.y
		while remainder:
			var next: int = divisor % remainder
			divisor = remainder
			remainder = next
		result = result / divisor * stage.y
		if result > COMMON_LIMIT:
			return 0
	return result


static func _pick_aptitude(rules: Abilities, rng: SeededRng) -> Abilities.Aptitude:
	var total: int = 0
	for aptitude: Abilities.Aptitude in rules.aptitudes:
		total += aptitude.weight
	var ticket: int = rng.roll(1, total)
	for aptitude: Abilities.Aptitude in rules.aptitudes:
		ticket -= aptitude.weight
		if ticket <= 0:
			return aptitude
	return null


static func _stream(rules: Abilities, seed_value: int, purpose: String, artist_id: String, ability: String = "") -> SeededRng:
	return SeededRng.derive(seed_value, ["generation", str(rules.generation), purpose, artist_id, ability])
