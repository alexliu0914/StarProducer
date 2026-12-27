class_name TraitRules
extends RefCounted
## 天賦的產生、成長倍率與揭露。除了 learn 與 reveal 以外都是純函式。

## 獨立亂數的用途，與能力、潛力、資質分開。
const TRAIT: String = "trait"
const RARITY: String = "trait_rarity"
const FULL_PERCENT: int = 100


## 一堂課的情況。
class Lesson extends RefCounted:
	var ability: String
	var value: int
	## 這週的第幾堂課，由 1 開始。
	var order: int
	var is_switched: bool
	var is_streak: bool
	var is_tired: bool


## 決定一位人物的天賦。結果只取決於傳入的內容，與名單順序、其他人物及資質無關。
## 先抽稀有度，再從該稀有度依 ID 排序的合法名單抽一次，因此不會重抽，稀有度也不受排除影響。
## 驗證器保證任何情況都至少有一個合法的選擇。
static func generate(rules: Traits, cores: Array[String], seed_value: int, artist_id: String) -> TraitSet:
	var result: TraitSet = TraitSet.new()
	result.generation = rules.generation
	result.cores = cores.duplicate()
	for draw: int in TraitSet.POSITIVES:
		var rarity: String = _pick_rarity(rules, _stream(rules, seed_value, RARITY, artist_id, "positive%d" % draw))
		result.positives.append(_pick(rules, Traits.Kind.POSITIVE, rarity, result.cores + result.positives, _stream(rules, seed_value, TRAIT, artist_id, "positive%d" % draw)))
	result.negative = _pick(rules, Traits.Kind.NEGATIVE, "", result.cores + result.positives, _stream(rules, seed_value, TRAIT, artist_id, "negative"))
	return result


## 還能抽的天賦：種類與稀有度相符、尚未擁有、也不與已有的矛盾。依 ID 排序，因此不受資料順序影響。
static func candidates(rules: Traits, kind: Traits.Kind, rarity: String, owned: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for item: Traits.Trait in rules.all.values():
		if item.kind == kind and item.rarity == rarity and not item.id in owned \
				and not owned.any(func(id: String) -> bool: return rules.are_conflicting(id, item.id)):
			result.append(item.id)
	result.sort()
	return result


## 由這週已經執行的紀錄得知這堂課的情況。
static func lesson(entries: Array[LedgerEntry], ability: String, value: int, is_tired: bool) -> Lesson:
	var result: Lesson = Lesson.new()
	result.ability = ability
	result.value = value
	result.is_tired = is_tired
	result.order = 1
	var previous: String = ""
	for entry: LedgerEntry in entries:
		if entry.stat:
			result.order += 1
			previous = entry.stat
	result.is_switched = previous != "" and previous != ability
	result.is_streak = not entries.is_empty() and entries[-1].stat == ability
	return result


## 所有效果相加後的成長倍率，限制在規則的上下限之內。
static func percent(rules: Traits, owned: TraitSet, during: Lesson) -> int:
	return clampi(_total(rules, owned, during), rules.lowest_percent, rules.highest_percent)


## 這項天賦有沒有改變這堂課的成長。正負互相抵銷時，兩邊都有改變。已經超過倍率上下限、少了它也一樣時，就沒有。
static func contributes(rules: Traits, owned: TraitSet, id: String, during: Lesson) -> bool:
	var total: int = _total(rules, owned, during)
	return clampi(total, rules.lowest_percent, rules.highest_percent) != clampi(total - bonus(rules.all[id], during), rules.lowest_percent, rules.highest_percent)


## 一項天賦在這堂課增減多少個百分點。沒有作用時為 0。
static func bonus(item: Traits.Trait, during: Lesson) -> int:
	var total: int = 0
	for effect: Traits.Effect in item.effects:
		if during.ability in effect.abilities and _holds(effect, during):
			total += effect.percent
	return total


## 記下這堂課發揮作用的天賦，次數足夠時揭露。已經知道的不再計算。
static func learn(rules: Traits, candidate: CandidateState, during: Lesson) -> void:
	for id: String in candidate.traits.ids():
		var item: Traits.Trait = rules.all[id]
		if item.reveal != Traits.Reveal.LESSONS or candidate.known_traits.has(id) or not contributes(rules, candidate.traits, id, during):
			continue
		candidate.trait_progress[id] = candidate.trait_progress.get(id, 0) + 1
		if candidate.trait_progress[id] >= item.lessons:
			candidate.trait_progress.erase(id)
			candidate.known_traits[id] = true


## 揭露在這個時機得知的天賦。重複執行沒有效果。
static func reveal(rules: Traits, candidate: CandidateState, moment: Traits.Reveal) -> void:
	for id: String in candidate.traits.ids():
		if rules.all[id].reveal == moment:
			candidate.known_traits[id] = true


static func _total(rules: Traits, owned: TraitSet, during: Lesson) -> int:
	var total: int = FULL_PERCENT
	for id: String in owned.ids():
		total += bonus(rules.all[id], during)
	return total


static func _holds(effect: Traits.Effect, during: Lesson) -> bool:
	match effect.when:
		Traits.When.LESSON_FROM:
			return during.order >= effect.amount
		Traits.When.LESSON_UNTIL:
			return during.order <= effect.amount
		Traits.When.SWITCHED:
			return during.is_switched
		Traits.When.STREAK:
			return during.is_streak
		Traits.When.TIRED:
			return during.is_tired
		Traits.When.BELOW:
			return during.value < effect.amount
		Traits.When.ABOVE:
			return during.value >= effect.amount
	return true


static func _pick_rarity(rules: Traits, rng: SeededRng) -> String:
	var ticket: int = rng.roll(1, FULL_PERCENT)
	for rarity: Traits.Rarity in rules.rarities:
		ticket -= rarity.weight
		if ticket <= 0:
			return rarity.id
	return ""


static func _pick(rules: Traits, kind: Traits.Kind, rarity: String, owned: Array[String], rng: SeededRng) -> String:
	var allowed: Array[String] = candidates(rules, kind, rarity, owned)
	return allowed[rng.roll(0, allowed.size() - 1)]


static func _stream(rules: Traits, seed_value: int, purpose: String, artist_id: String, draw: String) -> SeededRng:
	return SeededRng.derive(seed_value, ["generation", str(rules.generation), purpose, artist_id, draw])
