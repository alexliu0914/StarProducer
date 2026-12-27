class_name Abilities
extends RefCounted
## 六維能力的規則資料：等級門檻、隱藏資質與各種專業方向的能力模板。只接受已通過 AbilitiesValidator 的資料。
## 與新人對玩家的六項關係數值無關，見 People。

## 雷達圖由正上方開始順時針的順序，也是所有畫面列出能力的順序。
const IDS: Array[String] = ["sing", "act", "dance", "charm", "speech", "create"]
const NAMES: Dictionary[String, String] = {
	"sing": "歌藝", "act": "演技", "dance": "舞藝", "charm": "魅力", "speech": "口才", "create": "創作",
}
const MAXIMUM: int = 1000
const LOWEST: String = "lowest"
const HIGHEST: String = "highest"


class Grade extends RefCounted:
	var id: String
	var from: int


## 隱藏資質。每項潛力在自己的範圍內抽 rolls 次，保留最低或最高的一次。
## 因此資質只改變接近上緣的機會，不會讓數值超出範圍，也不會一律加上固定數字。
class Aptitude extends RefCounted:
	var id: String
	var name: String
	var weight: int
	var rolls: int
	var keeps_highest: bool


## 一項能力的範圍，含兩端。
class Span extends RefCounted:
	var start_from: int
	var start_to: int
	var cap_from: int
	var cap_to: int


## 一種專業方向。人物只指定模板，因此新增人物不必修改程式。
class Template extends RefCounted:
	var id: String
	var name: String
	## 招牌能力。驗證器保證它們的下限不低於其他能力。
	var signature: Array[String] = []
	var spans: Dictionary[String, Span] = {}


## 產生規則的版本。改變範圍、資質或演算法時提高，已產生的人物不受影響。
var generation: int
## 由低到高。
var grades: Array[Grade] = []
## 依資料中的順序，權重合計 100。
var aptitudes: Array[Aptitude] = []
var templates: Dictionary[String, Template] = {}


static func from_data(data: Dictionary) -> Abilities:
	var result: Abilities = Abilities.new()
	result.generation = data["generation"]
	for record: Dictionary in data["grades"]:
		var grade: Grade = Grade.new()
		grade.id = record["id"]
		grade.from = record["from"]
		result.grades.append(grade)
	for record: Dictionary in data["aptitudes"]:
		var aptitude: Aptitude = Aptitude.new()
		aptitude.id = record["id"]
		aptitude.name = record["name"]
		aptitude.weight = record["weight"]
		aptitude.rolls = record["rolls"]
		aptitude.keeps_highest = record["keep"] == HIGHEST
		result.aptitudes.append(aptitude)
	for record: Dictionary in data["templates"]:
		var template: Template = Template.new()
		template.id = record["id"]
		template.name = record["name"]
		template.signature.assign(record["signature"])
		for ability: String in IDS:
			var span: Span = Span.new()
			var limits: Dictionary = record["ranges"][ability]
			span.start_from = limits["start"][0]
			span.start_to = limits["start"][1]
			span.cap_from = limits["cap"][0]
			span.cap_to = limits["cap"][1]
			template.spans[ability] = span
		result.templates[template.id] = template
	return result


## 找不到時回傳 null。
func aptitude(id: String) -> Aptitude:
	for each: Aptitude in aptitudes:
		if each.id == id:
			return each
	return null
