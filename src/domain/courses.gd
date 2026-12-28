class_name Courses
extends RefCounted
## 培訓課程與能力階段效率的規則資料。只接受已通過 CoursesValidator 的資料，格式見 docs/COURSE_SYSTEM.md。

## 課程等級，由低到高。
const LEVELS: Dictionary[String, String] = {"basic": "基礎", "advanced": "進階", "professional": "專業"}


class Course extends RefCounted:
	var id: String
	var name: String
	var text: String
	## 培養的能力，也是課程的類別。
	var ability: String
	var level: String
	## 上課前能力必須達到的數值。
	var requires: int
	var cost: int
	## 各項倍率都是 100% 時的成長點數。
	var gain: int
	var fatigue: int
	## 疲勞達到 Catalog.tired_fatigue 時的成長百分比。
	var tired_percent: int
	var icon: String
	var order: int
	var is_open: bool


	func copy() -> Course:
		var other: Course = Course.new()
		other.id = id
		other.name = name
		other.text = text
		other.ability = ability
		other.level = level
		other.requires = requires
		other.cost = cost
		other.gain = gain
		other.fatigue = fatigue
		other.tired_percent = tired_percent
		other.icon = icon
		other.order = order
		other.is_open = is_open
		return other


## 能力達到 from 之後的學習效率。
class Stage extends RefCounted:
	var from: int
	var percent: int


## 同一位藝人的同一項能力，每週最多成功上幾堂。不同等級共用。
var weekly_limit: int
## 由低到高。
var stages: Array[Stage] = []
## 依 order 排列。
var all: Array[Course] = []


static func from_data(data: Dictionary) -> Courses:
	var result: Courses = Courses.new()
	result.weekly_limit = data["weekly_limit"]
	for record: Dictionary in data["stages"]:
		var stage: Stage = Stage.new()
		stage.from = record["from"]
		stage.percent = record["percent"]
		result.stages.append(stage)
	for record: Dictionary in data["courses"]:
		var course: Course = Course.new()
		course.id = record["id"]
		course.name = record["name"]
		course.text = record["text"]
		course.ability = record["ability"]
		course.level = record["level"]
		course.requires = record["requires"]
		course.cost = record["cost"]
		course.gain = record["gain"]
		course.fatigue = record["fatigue"]
		course.tired_percent = record["tired_percent"]
		course.icon = record["icon"]
		course.order = record["order"]
		course.is_open = record["open"]
		result.all.append(course)
	result.all.sort_custom(func(first: Course, second: Course) -> bool: return first.order < second.order)
	return result


## 這項能力目前的學習效率。
func stage_percent(value: int) -> int:
	return stages_from(value)[0].y


## 由目前的階段開始，依序列出之後會跨過的階段。每一筆為 (起點, 效率百分比)。
func stages_from(value: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for stage: Stage in stages:
		if value >= stage.from:
			result.clear()
		result.append(Vector2i(stage.from, stage.percent))
	return result
