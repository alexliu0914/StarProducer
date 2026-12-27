class_name World
extends RefCounted
## 地點、人物介紹與開場文字。只供顯示，不影響規則與存檔。對話在 data/story.json。

const PATH: String = "res://data/world.json"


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
	## 新人已簽到玩家旗下，或已加入競爭公司時的描述。
	var absent: String
	var rival: String


class Profile extends RefCounted:
	var role: String
	## 遇見就看得到的外在特徵。
	var look: String
	## 觀察後得到的能力線索，不含數值。
	var hint: String
	## 試演後的潛力線索，不含上限數值。
	var potential: String


## 玩家的公司，寫在合約上。
var company: String
var rival: String
var prologue_background: String
var prologue_pages: Array[String] = []
var studio: Location
var locations: Dictionary[String, Location] = {}
var profiles: Dictionary[String, Profile] = {}


static func load_world(path: String = PATH) -> World:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var world: World = World.new()
	world.company = data["company"]
	world.rival = data["rival"]
	world.prologue_background = data["prologue"]["background"]
	world.prologue_pages.assign(data["prologue"]["pages"])
	world.studio = _read_location(data["studio"])
	for record: Dictionary in data["locations"]:
		var location: Location = _read_location(record)
		world.locations[location.id] = location
	for record: Dictionary in data["profiles"]:
		var profile: Profile = Profile.new()
		profile.role = record["role"]
		for field: String in ["look", "hint", "potential"]:
			profile.set(field, record[field])
		world.profiles[record["artist_id"]] = profile
	return world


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
	location.absent = record.get("absent", "")
	location.rival = record.get("rival", "")
	return location


func location_of(artist_id: String) -> Location:
	for location: Location in locations.values():
		if location.artist_id == artist_id:
			return location
	return null


static func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])
