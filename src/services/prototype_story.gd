class_name PrototypeStory
extends RefCounted
## 畫面原型的文字與地點資料。只供展示流程，不影響遊戲規則與存檔。

const PATH: String = "res://data/prototype_story.json"


class Location extends RefCounted:
	var id: String
	var name: String
	var icon: String
	var accent: Color
	var background: String
	var artist_id: String
	## 地圖與場景圖片上的比例座標。
	var map_position: Vector2
	var stand: Vector2
	## 立繪高度占畫面高度的比例，配合場景的遠近。
	var figure_height: float
	var description: String
	var observation: String
	## 每一步為一句台詞（expression、text），或一組選項（choices）。
	var dialogue: Array


class Profile extends RefCounted:
	var role: String
	var quote: String
	var dream: String


var rival: String
var prologue_background: String
var prologue_pages: Array[String] = []
var studio: Location
var locations: Dictionary[String, Location] = {}
var profiles: Dictionary[String, Profile] = {}


static func load_story(path: String = PATH) -> PrototypeStory:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var story: PrototypeStory = PrototypeStory.new()
	story.rival = data["rival"]
	story.prologue_background = data["prologue"]["background"]
	story.prologue_pages.assign(data["prologue"]["pages"])
	story.studio = _read_location(data["studio"])
	for record: Dictionary in data["locations"]:
		var location: Location = _read_location(record)
		story.locations[location.id] = location
	for record: Dictionary in data["profiles"]:
		var profile: Profile = Profile.new()
		profile.role = record["role"]
		profile.quote = record["quote"]
		profile.dream = record["dream"]
		story.profiles[record["artist_id"]] = profile
	return story


## 工作室只有名稱、圖示與地圖位置，其餘欄位留空。
static func _read_location(record: Dictionary) -> Location:
	var location: Location = Location.new()
	location.id = record.get("id", "")
	location.name = record["name"]
	location.icon = record["icon"]
	location.accent = UiTokens.ACCENTS[record.get("accent", "amber")]
	location.background = record.get("background", "")
	location.artist_id = record.get("artist_id", "")
	location.map_position = _point(record["map_position"])
	location.stand = _point(record.get("stand", [0.5, 0.9]))
	location.figure_height = record.get("figure_height", 0.7)
	location.description = record["description"]
	location.observation = record.get("observation", "")
	location.dialogue = record.get("dialogue", [])
	return location


static func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])
