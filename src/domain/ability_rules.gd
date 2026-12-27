class_name AbilityRules
extends RefCounted
## 能力的產生、等級與成長。全部是純函式。

## 獨立亂數的用途。新增用途不會改變既有的結果。
const APTITUDE: String = "aptitude"
const START: String = "start"
const CAP: String = "cap"
## 1 點能力。成長等於基礎點數乘以三個百分比，因此以百萬分之一點計算就能完全精確。
const POINT: int = 1000000


## 一次訓練的結果。
class Growth extends RefCounted:
	var value: int
	## 還不足 1 點的成長，以百萬分之一點為單位，0 到 999999。
	var rest: int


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


## 一堂課的成長，以百萬分之一點為單位。四個數字全部相乘後才由 grow 換成整數，因此過程中沒有任何捨去。
static func growth_of(gain: int, stage: int, effect: int, condition: int) -> int:
	return gain * stage * effect * condition


## 加上一堂課的成長後的能力與零頭。全程使用整數，因此長期累積沒有誤差。
## 到達個人上限或 1000 時零頭歸零，不會囤積到之後使用。
static func grow(value: int, rest: int, growth: int, cap: int) -> Growth:
	var result: Growth = Growth.new()
	var total: int = rest + growth
	var limit: int = mini(cap, Abilities.MAXIMUM)
	result.value = mini(value + total / POINT, limit)
	result.rest = total % POINT if result.value < limit else 0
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
