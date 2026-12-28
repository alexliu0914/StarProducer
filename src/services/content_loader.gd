class_name ContentLoader
extends RefCounted
## 讀取靜態內容。errors 不為空時 catalog 或 story 為 null。

const OPENING_PATH: String = "res://data/opening.json"
const ABILITIES_PATH: String = "res://data/abilities.json"
const COURSES_PATH: String = "res://data/courses.json"
const TRAITS_PATH: String = "res://data/traits.json"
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


static func load_catalog(path: String = OPENING_PATH, courses_path: String = COURSES_PATH) -> ContentLoader:
	var result: ContentLoader = ContentLoader.new()
	var data: Variant = result._read(path)
	if result.errors.is_empty():
		result.errors = ContentValidator.validate(data)
	if result.errors.is_empty():
		result._load_rules(Catalog.from_data(data), courses_path)
	return result


func _load_rules(loaded: Catalog, courses_path: String) -> void:
	var abilities: Variant = _read(ABILITIES_PATH)
	if errors.is_empty():
		errors = AbilitiesValidator.validate(abilities, loaded.artists.values().map(func(artist: Catalog.Artist) -> String: return artist.template))
	var courses: Variant = _read(courses_path)
	if errors.is_empty():
		errors = CoursesValidator.validate(courses, loaded.actions.keys())
	var traits: Variant = _read(TRAITS_PATH)
	if errors.is_empty():
		errors = TraitsValidator.validate(traits, loaded.artists.values().map(func(artist: Catalog.Artist) -> Array: return artist.core_traits))
	if errors.is_empty():
		errors = CoursesValidator.validate_names(courses, traits)
	var people: Variant = _read(PEOPLE_PATH)
	if errors.is_empty():
		errors = PeopleValidator.validate(people, loaded.artists.keys())
	if errors.is_empty():
		loaded.abilities = Abilities.from_data(abilities)
		loaded.add_courses(Courses.from_data(courses))
		loaded.traits = Traits.from_data(traits)
		loaded.people = People.from_data(people)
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
