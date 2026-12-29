class_name CoursesValidator
extends RefCounted
## 檢查 data/courses.json：每門課程完整、ID 唯一、等級的門檻與費用合理，而且每項能力隨時都有課可上。

const VERSION: int = 1
const COURSE_TEXTS: Array[String] = ["id", "name", "text", "ability", "level", "icon"]
const COURSE_INTS: Dictionary[String, Array] = {
	"requires": [0, Abilities.MAXIMUM], "cost": [0, ContentValidator.MONEY_MAX], "gain": [1, Abilities.MAXIMUM],
	"fatigue": [0, 100], "tired_percent": [1, 100], "order": [1, 1000],
}

var _errors: PackedStringArray = []


## 回傳所有錯誤，空陣列代表通過。actions 為 opening.json 已經使用的動作 ID。
static func validate(content: Variant, actions: Array) -> PackedStringArray:
	var validator: CoursesValidator = CoursesValidator.new()
	if validator._check(content is Dictionary and content.has_all(["version", "weekly_limit", "stages", "courses"]) and content.size() == 4, "courses：根節點必須只有 version、weekly_limit、stages 與 courses") \
			and validator._check(content["stages"] is Array and content["courses"] is Array, "courses：stages 與 courses 必須是清單"):
		validator._check_int(content["version"], VERSION, VERSION, "version")
		validator._check_int(content["weekly_limit"], 1, WeekPlan.SLOT_COUNT, "weekly_limit")
		validator._check_stages(content["stages"])
		validator._check_courses(content["courses"], actions)
	return validator._errors


## 課程與天賦都會顯示給玩家，因此名稱不可相同。兩份資料都必須已經通過檢查。
static func validate_names(courses: Dictionary, traits: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	var names: Array = traits["traits"].map(func(item: Dictionary) -> String: return item["name"])
	for course: Dictionary in courses["courses"]:
		if course["name"] in names:
			errors.append("courses[%s]：名稱「%s」與天賦相同" % [course["id"], course["name"]])
	return errors


func _check_stages(stages: Array) -> void:
	var previous: int = -1
	var percent: int = Abilities.MAXIMUM
	for stage: Variant in stages:
		if not _check(stage is Dictionary and stage.has_all(["from", "percent"]) and stage.size() == 2, "stages：每一筆必須只有 from 與 percent"):
			return
		if not _check_int(stage["from"], 0, Abilities.MAXIMUM, "stages 的 from") or not _check_int(stage["percent"], 1, Abilities.MAXIMUM, "stages 的 percent"):
			return
		_check(stage["from"] > previous, "stages：from 必須由小到大")
		_check(stage["percent"] <= percent, "stages：能力越高，效率不可增加")
		previous = stage["from"]
		percent = stage["percent"]
	var steps: Array[Vector2i] = []
	for stage: Dictionary in stages:
		steps.append(Vector2i(int(stage["from"]), int(stage["percent"])))
	_check(stages.size() <= LedgerAudit.MAX_CROSSED + 1, "stages：最多 %d 個階段，否則存檔記不下一堂課跨過的階段" % (LedgerAudit.MAX_CROSSED + 1))
	_check(AbilityRules.common_multiple(steps) > 0, "stages：效率的公倍數太大，成長計算可能超出範圍")
	_check(not stages.is_empty() and stages[0] is Dictionary and stages[0].get("from") == 0, "stages：必須從 0 開始")


func _check_courses(courses: Array, actions: Array) -> void:
	var seen: Dictionary[String, Array] = {"id": actions.duplicate(), "name": [], "icon": [], "order": []}
	var valid: Array[Dictionary] = []
	for course: Variant in courses:
		if not _check(course is Dictionary and course.has_all(COURSE_TEXTS + COURSE_INTS.keys() + ["open"]) and course.size() == COURSE_TEXTS.size() + COURSE_INTS.size() + 1, "courses：欄位不完整或有多餘的欄位 %s" % str(course).left(80)):
			continue
		var label: String = "courses[%s]" % str(course["id"])
		var before: int = _errors.size()
		for field: String in COURSE_TEXTS:
			_check(course[field] is String and course[field].strip_edges(), "%s：%s 必須是文字" % [label, field])
		for field: String in COURSE_INTS:
			_check_int(course[field], COURSE_INTS[field][0], COURSE_INTS[field][1], "%s：%s" % [label, field])
		_check(course["open"] is bool, "%s：open 必須是布林值" % label)
		if _errors.size() != before:
			continue
		_check(course["ability"] in Abilities.IDS, "%s：沒有 %s 這項能力" % [label, course["ability"]])
		_check(Courses.LEVELS.has(course["level"]), "%s：沒有 %s 這個等級" % [label, course["level"]])
		for field: String in seen:
			_check(not course[field] in seen[field], "%s：%s 重複 %s" % [label, field, str(course[field])])
			seen[field].append(course[field])
		if _errors.size() == before:
			valid.append(course)
	for ability: String in Abilities.IDS:
		var levels: Array = valid.filter(func(course: Dictionary) -> bool: return course["ability"] == ability)
		_check(levels.any(func(course: Dictionary) -> bool: return course["open"] and course["requires"] == 0), "%s 沒有開放而且不需要門檻的課程" % ability)
		for first: Dictionary in levels:
			for second: Dictionary in levels:
				if Courses.LEVELS.keys().find(first["level"]) < Courses.LEVELS.keys().find(second["level"]):
					_check(first["requires"] < second["requires"] and first["cost"] < second["cost"] and first["gain"] < second["gain"], "%s 的門檻、費用與成長必須高於 %s" % [second["id"], first["id"]])


func _check_int(value: Variant, minimum: int, maximum: int, label: String) -> bool:
	return _check((value is int or value is float and value == floorf(value)) and value >= minimum and value <= maximum, "%s 必須是 %d 到 %d 的整數" % [label, minimum, maximum])


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_errors.append(message)
	return condition
