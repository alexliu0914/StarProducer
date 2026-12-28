class_name Traits
extends RefCounted
## 天賦與特質的規則資料。只接受已通過 TraitsValidator 的資料，格式見 docs/TRAIT_SYSTEM.md。

## core 為人物固定的核心天賦，positive 為隨機天賦，negative 為負面特質。
enum Kind { CORE, POSITIVE, NEGATIVE }
## 效果生效的時機。只使用結算當下就能判斷的事。
enum When {
	ALWAYS,
	LESSON_FROM, ## 每週第 count 堂課起
	LESSON_UNTIL, ## 每週前 count 堂課
	SWITCHED, ## 和這週上一堂課訓練的能力不同
	STREAK, ## 前一格上的是同一種課
	TIRED, ## 疲勞已經讓成長減半
	BELOW, ## 能力低於 value
	ABOVE, ## 能力達到 value
}
enum Reveal {
	AUDITION, ## 正式試演
	SIGNING, ## 正式簽約
	LESSONS, ## 在訓練中發揮作用 count 次
}

const KINDS: Dictionary[String, Kind] = {"core": Kind.CORE, "positive": Kind.POSITIVE, "negative": Kind.NEGATIVE}
const WHENS: Dictionary[String, When] = {
	"always": When.ALWAYS, "lesson_from": When.LESSON_FROM, "lesson_until": When.LESSON_UNTIL, "switched": When.SWITCHED,
	"streak": When.STREAK, "tired": When.TIRED, "below": When.BELOW, "above": When.ABOVE,
}
const REVEALS: Dictionary[String, Reveal] = {"audition": Reveal.AUDITION, "signing": Reveal.SIGNING, "lessons": Reveal.LESSONS}
const CATEGORIES: Dictionary[String, String] = {
	"voice": "聲音", "acting": "表演", "dance": "肢體", "charm": "魅力", "speech": "口語", "writing": "創作", "habit": "習慣",
}


class Rarity extends RefCounted:
	var id: String
	var name: String
	var weight: int


class Effect extends RefCounted:
	var abilities: Array[String] = []
	## 成長倍率增減多少個百分點。
	var percent: int
	var when: When
	## 第幾堂課，或能力的門檻。不需要時為 0。
	var amount: int


	func copy() -> Effect:
		var other: Effect = Effect.new()
		other.abilities = abilities.duplicate()
		other.percent = percent
		other.when = when
		other.amount = amount
		return other


class Trait extends RefCounted:
	var id: String
	var name: String
	var kind: Kind
	## 只有隨機天賦才有。
	var rarity: String
	var category: String
	var icon: String
	var text: String
	var effects: Array[Effect] = []
	var reveal: Reveal
	## 發揮作用幾次後揭露。
	var lessons: int
	## 之後的階段可以改善或克服。目前沒有取得方式，因此畫面不顯示。
	var is_improvable: bool


	## 連同每一項效果一起複製，修改副本不影響正式資料。
	func copy() -> Trait:
		var other: Trait = Trait.new()
		other.id = id
		other.name = name
		other.kind = kind
		other.rarity = rarity
		other.category = category
		other.icon = icon
		other.text = text
		for effect: Effect in effects:
			other.effects.append(effect.copy())
		other.reveal = reveal
		other.lessons = lessons
		other.is_improvable = is_improvable
		return other


## 產生規則的版本。新增、移除或改變可抽取的天賦時提高，已產生的人物不受影響。
var generation: int
var lowest_percent: int
var highest_percent: int
var rarities: Array[Rarity] = []
var all: Dictionary[String, Trait] = {}
## 不能同時擁有的天賦，雙向。
var conflicts: Dictionary[String, Array] = {}


static func from_data(data: Dictionary) -> Traits:
	var result: Traits = Traits.new()
	result.generation = data["generation"]
	result.lowest_percent = data["lowest"]
	result.highest_percent = data["highest"]
	for record: Dictionary in data["rarities"]:
		var rarity: Rarity = Rarity.new()
		rarity.id = record["id"]
		rarity.name = record["name"]
		rarity.weight = record["weight"]
		result.rarities.append(rarity)
	for record: Dictionary in data["traits"]:
		var item: Trait = Trait.new()
		item.id = record["id"]
		item.name = record["name"]
		item.kind = KINDS[record["kind"]]
		item.rarity = record["rarity"]
		item.category = record["category"]
		item.icon = record["icon"]
		item.text = record["text"]
		item.reveal = REVEALS[record["reveal"]["type"]]
		item.lessons = record["reveal"].get("count", 0)
		item.is_improvable = record["improvable"]
		for source: Dictionary in record["effects"]:
			var effect: Effect = Effect.new()
			effect.abilities.assign(source["abilities"])
			effect.percent = source["percent"]
			effect.when = WHENS[source["when"]["type"]]
			effect.amount = source["when"].get("count", source["when"].get("value", 0))
			item.effects.append(effect)
		result.all[item.id] = item
	for record: Dictionary in data["traits"]:
		for other: String in record["conflicts"]:
			result.forbid(record["id"], other)
	return result


func rarity_of(item: Trait) -> Rarity:
	for rarity: Rarity in rarities:
		if rarity.id == item.rarity:
			return rarity
	return null


func are_conflicting(first: String, second: String) -> bool:
	return conflicts.has(first) and second in conflicts[first]


## 兩項天賦不能同時擁有。
func forbid(first: String, second: String) -> void:
	for pair: Array in [[first, second], [second, first]]:
		if not conflicts.has(pair[0]):
			conflicts[pair[0]] = []
		if not pair[1] in conflicts[pair[0]]:
			conflicts[pair[0]].append(pair[1])
