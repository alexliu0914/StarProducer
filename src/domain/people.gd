class_name People
extends RefCounted
## 型別化的人格與關係規則。只接受已通過 PeopleValidator 的資料，格式見 docs/RELATIONSHIP_SYSTEM.md。

## 六項關係數值，範圍都是 0 到 100。wariness 越低越好，其餘越高越好。
const AXES: Array[String] = ["trust", "preference", "respect", "familiarity", "affinity", "wariness"]
const WARINESS: String = "wariness"
const AXIS_MAX: int = 100
## 分成為 0 代表暫時拒絕簽約。
const REFUSED: int = 0
## 做法的分類。promise 為承諾，breach 為違反承諾，repair 為道歉等修復行為。
const PROMISE: String = "promise"
const BREACH: String = "breach"
const REPAIR: String = "repair"
## 暫時拒絕時重新拿出誠意，不是劇情選項可以指定的做法。
const START_OVER: String = "start_over"
## 談判破裂，不是劇情選項可以指定的做法。
const OVERREACH: String = "overreach"
## 說明公司打算怎麼培養對方。談判時一次要求提高較多分成，必須先說明過。
const PLAN: String = "plan"
const TAGS: Array[String] = [PROMISE, BREACH, REPAIR, PLAN]
## 每位人物都要填寫的設定。
const PROFILE_FIELDS: Array[String] = [
	"traits", "speech", "background", "pressure", "dream", "likes", "dislikes", "priorities",
	"doubts", "bottom_lines", "trust_triggers", "wary_triggers", "contract",
]


## 評價達到 score 時，願意接受的公司分成上限。
class Band extends RefCounted:
	var score: int
	var company_share: int


## 對一種做法的反應。同一種做法可以有多種反應，使用第一個符合的。
class Reaction extends RefCounted:
	## 必須全部發生過的做法。
	var after: Array[String] = []
	## 為真時，必須有還沒修復的失望。
	var setback: bool
	var change: Dictionary[String, int] = {}


## 談合約的個性。
class TalkStyle extends RefCounted:
	## 開價比上限低多少。依評價落在該級的上、中、下三段使用，因此看到開價也推不出上限。
	var gaps: Array[int] = []
	## 這項關係數值不到 open_until 時，一律使用最後一個，也就是開得最保守。
	var open_axis: String
	var open_until: int
	## 願意折衷時，一次往上讓多少。
	var meet_step: int
	## 要求超出上限這麼多時，視為離譜。
	var greedy_over: int


class Person extends RefCounted:
	var initial: Dictionary[String, int] = {}
	## PROFILE_FIELDS 對應的文字清單。
	var profile: Dictionary[String, Array] = {}
	## 玩家可以得知的情報，ID 對應筆記文字。
	var facts: Dictionary[String, String] = {}
	var reactions: Dictionary[String, Array] = {}
	var talk_style: TalkStyle = TalkStyle.new()
	## 玩家答應這種做法之後，寫在合約上的約定。
	var promises: Dictionary[String, String] = {}


## 各項數值佔評價的百分比，總和為 100。
var weights: Dictionary[String, int] = {}
## 同一種做法第 N 次使用時，正面效果保留的百分比。超出清單後沿用最後一項。
var repeat_percent: Array[int] = []
## 離滿分（戒心為離零）不到這個距離時，正面效果開始遞減。
var taper_room: int
## 修復最多補回失去的百分之幾。
var repair_percent: int
## 一次讓信任下降這麼多，才算讓對方失望。小小的失言不必道歉，也不能靠道歉補回。
var setback_trust: int
## 對方暫時拒絕時，每天一次的誠意帶來的變化。
var start_over: Dictionary[String, int] = {}
## 每次開價後，玩家可以提出更高分成的次數。
var max_counters: int
## 談判破裂後重新接觸時，多給的次數。
var second_chance: int
## 失去的耐心累積到這裡就談判破裂。
var patience: int
## 依 score 由高到低。
var bands: Array[Band] = []
## 做法 ID 對應給開發者看的名稱。
var approaches: Dictionary[String, String] = {}
## 做法 ID 對應分類。
var tags: Dictionary[String, Array] = {}
var persons: Dictionary[String, Person] = {}


static func from_data(data: Dictionary) -> People:
	var people: People = People.new()
	people.weights = _numbers(data["score_weights"])
	people.repeat_percent.assign((data["repeat_percent"] as Array).map(func(value: float) -> int: return int(value)))
	people.taper_room = data["taper_room"]
	people.repair_percent = data["repair_percent"]
	people.setback_trust = data["setback_trust"]
	people.start_over = _numbers(data["start_over"])
	people.max_counters = data["talks"]["counters"]
	people.second_chance = data["talks"]["second_chance"]
	people.patience = data["talks"]["patience"]
	for record: Dictionary in data["share_bands"]:
		var band: Band = Band.new()
		band.score = record["score"]
		band.company_share = record["company_share"]
		people.bands.append(band)
	for record: Dictionary in data["approaches"]:
		people.approaches[record["id"]] = record["label"]
		people.tags[record["id"]] = record.get("tags", [])
	for record: Dictionary in data["people"]:
		var person: Person = Person.new()
		person.initial = _numbers(record["initial"])
		person.profile.assign(record["profile"])
		for fact: Dictionary in record["facts"]:
			person.facts[fact["id"]] = fact["text"]
		for approach: String in record["reactions"]:
			var reactions: Array[Reaction] = []
			for item: Dictionary in record["reactions"][approach]:
				var reaction: Reaction = Reaction.new()
				reaction.after.assign(item.get("after", []))
				reaction.setback = item.get("setback", false)
				reaction.change = _numbers(item["change"])
				reactions.append(reaction)
			person.reactions[approach] = reactions
		person.promises.assign(record["promises"])
		var style: Dictionary = record["talk_style"]
		person.talk_style.gaps.assign((style["gaps"] as Array).map(func(gap: float) -> int: return int(gap)))
		person.talk_style.open_axis = style["open_axis"]
		person.talk_style.open_until = style["open_until"]
		person.talk_style.meet_step = style["meet_step"]
		person.talk_style.greedy_over = style["greedy_over"]
		people.persons[record["artist"]] = person
	return people


func has_tag(approach: String, tag: String) -> bool:
	return tag in tags.get(approach, [])


static func _numbers(record: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: String in record:
		result[key] = int(record[key])
	return result
