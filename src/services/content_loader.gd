class_name ContentLoader
extends RefCounted
## 讀取靜態內容。errors 不為空時 catalog 或 story 為 null。

const OPENING_PATH: String = "res://data/opening.json"
const PEOPLE_PATH: String = "res://data/people.json"
const STORY_PATH: String = "res://data/story.json"

var catalog: Catalog
## 只有 load_all 會讀取。
var story: Story
var errors: PackedStringArray = []


static func load_all() -> ContentLoader:
	var result: ContentLoader = load_catalog()
	if result.catalog:
		result._load_story(STORY_PATH)
	return result


static func load_catalog(path: String = OPENING_PATH) -> ContentLoader:
	var result: ContentLoader = ContentLoader.new()
	var data: Variant = result._read(path)
	if result.errors.is_empty():
		result.errors = ContentValidator.validate(data)
	if result.errors.is_empty():
		result._load_people(Catalog.from_data(data))
	return result


func _load_people(loaded: Catalog) -> void:
	var data: Variant = _read(PEOPLE_PATH)
	if errors.is_empty():
		errors = PeopleValidator.validate(data, loaded.artists.keys())
	if errors.is_empty():
		loaded.people = People.from_data(data)
		catalog = loaded


func _load_story(path: String) -> void:
	var data: Variant = _read(path)
	if errors.is_empty():
		errors = StoryValidator.validate(data, catalog)
	if errors.is_empty():
		story = Story.from_data(data)


func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("找不到檔案 %s" % path)
		return null
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("JSON 第 %d 行錯誤：%s" % [json.get_error_line(), json.get_error_message()])
	return json.data
