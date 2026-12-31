class_name Catalog
extends RefCounted
## 型別化的靜態內容。只接受已通過 ContentValidator 的資料。

## 強制休息與空格都會使用這個動作。
const REST: String = "rest"


class Artist extends RefCounted:
	var id: String
	var name: String
	var age: int
	## 能力模板的 ID，見 Abilities。每一局的實際數值在 CandidateState.potential。
	var template: String
	## 固定的核心天賦，不參與抽取。
	var core_traits: Array[String] = []


class Action extends RefCounted:
	## 排入行程時課程以外的類別，供 GameSession.plan_counts 使用。
	const COURSE: String = "course"

	var id: String
	var name: String
	var cost: int
	var gross: int
	var fatigue: int
	## 0 代表不限次數。
	var weekly_limit: int
	var event_only: bool
	## 可以由玩家新排入行程。為 false 時只是不列為選項，已經排入的照常執行。
	var is_offered: bool = true
	## 培訓課程的內容，不是課程時為 null。
	var course: Courses.Course


## 內容版本。存檔只能搭配相同版本讀取。
var version: int
var starting_cash: int
var rent: int
## 原始規則的基準分成。新合約由談判決定，見 Contract，這裡只供對照與測試。
var share_percent: int
var final_week: int
var debt_grace_weeks: int
## 動作前疲勞達到此值就強制休息。
var exhausted_fatigue: int
## 訓練前疲勞達到此值，成長就乘上課程的 tired_percent。
var tired_fatigue: int
var artists: Dictionary[String, Artist] = {}
## 一般行程與每一門課程，課程由 add_courses 加入。
var actions: Dictionary[String, Action] = {}
var courses: Courses
## 六維能力規則，由 ContentLoader 填入。
var abilities: Abilities
## 天賦規則，由 ContentLoader 填入。
var traits: Traits
## 人格與關係規則，由 ContentLoader 填入。
var people: People


static func from_data(data: Dictionary) -> Catalog:
	var catalog: Catalog = Catalog.new()
	var rules: Dictionary = data["rules"]
	catalog.version = data["version"]
	catalog.starting_cash = data["cash"]
	catalog.rent = data["rent"]
	catalog.share_percent = data["share_percent"]
	catalog.final_week = rules["final_week"]
	catalog.debt_grace_weeks = rules["debt_grace_weeks"]
	catalog.exhausted_fatigue = rules["exhausted_fatigue"]
	catalog.tired_fatigue = rules["tired_fatigue"]
	for record: Dictionary in data["artists"]:
		var artist: Artist = Artist.new()
		artist.id = record["id"]
		artist.name = record["name"]
		artist.age = record["age"]
		artist.template = record["template"]
		artist.core_traits.assign(record["core_traits"])
		catalog.artists[artist.id] = artist
	for record: Dictionary in data["actions"]:
		var action: Action = Action.new()
		action.id = record["id"]
		action.name = record["name"]
		action.cost = record["cost"]
		action.gross = record.get("gross", 0)
		action.fatigue = record["fatigue"]
		action.weekly_limit = record.get("weekly_limit", 0)
		action.event_only = record.get("event_only", false)
		action.is_offered = record.get("offered", true)
		catalog.actions[action.id] = action
	return catalog


## 每一門課程都是可以排入行程的動作，ID 相同。
func add_courses(loaded: Courses) -> void:
	courses = loaded
	for course: Courses.Course in loaded.all:
		var action: Action = Action.new()
		action.id = course.id
		action.name = course.name
		action.cost = course.cost
		action.fatigue = course.fatigue
		action.course = course
		actions[action.id] = action


## 這個動作訓練的能力，沒有訓練時為空字串。
func ability_of(action_id: String) -> String:
	var action: Action = actions.get(action_id)
	return action.course.ability if action and action.course else ""


## 行程顯示給玩家的名稱。已經不存在的行程為空字串。
func name_of(action_id: String) -> String:
	return actions[action_id].name if actions.has(action_id) else ""
