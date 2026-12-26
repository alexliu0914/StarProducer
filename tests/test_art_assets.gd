extends TestCase
## 美術清單、占位圖、缺圖備援與構圖計算。

const FIXTURE_ROOT: String = "res://tests/fixtures/art"
const MISSING_ROOT: String = "res://no_such_folder"
const DOCUMENTED: Array[String] = [
	"id", "category", "file", "placeholder", "usage", "size", "min_size", "safe_area", "ui_occlusion", "stance", "gaze", "priority", "note",
]


func _records() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(ArtLibrary.MANIFEST_PATH))["assets"]


func test_every_asset_is_documented_and_has_a_matching_placeholder() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var files: Dictionary[String, bool] = {}
	check_eq(library.assets.size(), _records().size(), "ID 不重複")
	for record: Dictionary in _records():
		for field: String in DOCUMENTED:
			check(record.has(field), "%s 缺少 %s" % [record["id"], field])
		check(not files.has(record["file"]), "%s 檔名重複" % record["id"])
		files[record["file"]] = true
		var texture: Texture2D = load(library.assets[record["id"]].placeholder)
		check(texture != null, "%s 沒有占位圖" % record["id"])
		var spec: Vector2 = library.assets[record["id"]].size
		var actual: Vector2 = texture.get_size()
		check(absf(actual.x / actual.y - spec.x / spec.y) < ArtLibrary.RATIO_TOLERANCE, "%s 占位圖比例不符" % record["id"])


func test_official_files_match_the_required_ratio() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	for id: String in library.assets:
		if library.has_official(id):
			var actual: Vector2 = library.texture(id).get_size()
			var spec: Vector2 = library.assets[id].size
			check(absf(actual.x / actual.y - spec.x / spec.y) < ArtLibrary.RATIO_TOLERANCE, "%s 正式素材比例為 %s，規格為 %s" % [id, actual, spec])
	check(true, "尚無正式素材時視為通過")


func test_official_art_replaces_the_placeholder_without_code_changes() -> void:
	var library: ArtLibrary = ArtLibrary.new(FIXTURE_ROOT)
	check(library.has_official("bg_title"), "已提供正式素材")
	check_eq(library.texture("bg_title").get_size(), Vector2(320, 144), "使用正式素材")
	check(not library.has_official("bg_office"), "未提供正式素材")
	check_eq(library.texture("bg_office").get_size(), Vector2(3200, 1440), "其餘仍使用占位圖")


func test_missing_art_returns_null_and_keeps_the_same_framing() -> void:
	var placeholder: ArtLibrary = ArtLibrary.new()
	var missing: ArtLibrary = ArtLibrary.new(MISSING_ROOT, MISSING_ROOT)
	check(missing.texture("bg_title") == null, "兩處都沒有圖片")
	check(missing.texture("not_in_manifest") == null, "清單沒有的 ID")
	var rects: Array[Rect2] = []
	for library: ArtLibrary in [placeholder, missing]:
		var background: ArtView = ArtView.new()
		background.size = Vector2(1600, 720)
		background.library = library
		background.asset_id = "bg_riverside"
		var character: CharacterView = CharacterView.new()
		character.size = Vector2(1600, 720)
		character.library = library
		character.show_character("mu")
		rects.append_array([background.image_rect(), character.figure_rect(), character.face_rect()])
		background.free()
		character.free()
	check_eq(rects.slice(0, 3), rects.slice(3), "缺圖時背景、人物與臉部位置不變")


func test_unknown_outfit_or_expression_falls_back() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	check_eq(library.character_layers("mu", "default", "smile"),
		["char_mu_default_body", "char_mu_default_face_smile"] as Array[String], "指定表情")
	check_eq(library.character_layers("mu", "stage", "smile"),
		["char_mu_default_body", "char_mu_default_face_smile"] as Array[String], "沒有的服裝改用預設")
	check_eq(library.character_layers("mu", "default", "crying"),
		["char_mu_default_body", "char_mu_default_face_neutral"] as Array[String], "沒有的表情改用平靜")


func test_backgrounds_cover_every_screen_without_stretching() -> void:
	var image: Vector2 = Vector2(3200, 1440)
	for view: Vector2 in [Vector2(1280, 720), Vector2(1113, 626), Vector2(1600, 720), Vector2(1544, 720), Vector2(1680, 720), Vector2(960, 720)]:
		for focus: Vector2 in [Vector2(0.5, 0.5), Vector2(0.0, 0.0), Vector2(1.0, 1.0)]:
			var rect: Rect2 = ArtView.cover(image, view, focus)
			check(absf(rect.size.aspect() - image.aspect()) < 0.001, "%s 比例不變" % view)
			check(rect.grow(0.01).encloses(Rect2(Vector2.ZERO, view)), "%s 填滿畫面" % view)


func test_story_only_refers_to_existing_content() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	var story: PrototypeStory = PrototypeStory.load_story()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PrototypeStory.PATH))
	check_eq(data["prototype"], true, "資料標明為原型")
	check(library.assets.has(story.prologue_background), "開場背景")
	check_eq(story.locations.size(), catalog.artists.size(), "每位新人各有一個地點")
	for location: PrototypeStory.Location in story.locations.values():
		check(library.assets.has(location.background) and library.assets.has(location.icon), "%s 的素材" % location.id)
		check(catalog.artists.has(location.artist_id), "%s 的藝人" % location.id)
		check(story.profiles.has(location.artist_id), "%s 的人物資料" % location.id)
		check(library.assets.has(ArtLibrary.portrait_id(location.artist_id)), "%s 的頭像" % location.id)
		for step: Dictionary in location.dialogue:
			var lines: Array = [step]
			if step.has("choices"):
				lines = []
				for choice: Dictionary in step["choices"]:
					lines.append_array(choice["lines"])
			for line: Dictionary in lines:
				check(library.assets.has(ArtLibrary.face_id(location.artist_id, "default", line["expression"])), "%s 的表情 %s" % [location.id, line["expression"]])


## 內文以外的字重也必須涵蓋遊戲用字，否則標題會出現方框。
func test_every_font_covers_the_game_text() -> void:
	var text: String = ""
	for path: String in ["res://data/opening.json", "res://data/prototype_story.json"] + _scripts("res://src/ui") + _scenes("res://scenes"):
		text += FileAccess.get_file_as_string(path)
	for font_path: String in [ThemeBuilder.BOLD, ThemeBuilder.DISPLAY]:
		var font: Font = load(font_path)
		var missing: Dictionary[String, bool] = {}
		for character: String in text:
			if character.unicode_at(0) > 32 and not font.has_char(character.unicode_at(0)):
				missing[character] = true
		check(missing.is_empty(), "%s 缺字：%s" % [font_path.get_file(), "".join(missing.keys())])


func test_theme_file_matches_the_design_tokens() -> void:
	var expected: Theme = ThemeBuilder.build()
	var actual: Theme = load("res://assets/theme.tres")
	for type: String in expected.get_type_list():
		check_eq(actual.get_type_variation_base(type), expected.get_type_variation_base(type), "%s 的基礎類型" % type)
		for item: String in expected.get_color_list(type):
			check(actual.get_color(item, type).is_equal_approx(expected.get_color(item, type)), "%s 的 %s" % [type, item])
		for item: String in expected.get_font_size_list(type):
			check_eq(actual.get_font_size(item, type), expected.get_font_size(item, type), "%s 的 %s" % [type, item])
		for item: String in expected.get_stylebox_list(type):
			var wanted: StyleBoxFlat = expected.get_stylebox(item, type) as StyleBoxFlat
			if wanted:
				var found: StyleBoxFlat = actual.get_stylebox(item, type) as StyleBoxFlat
				check(found != null and found.bg_color.is_equal_approx(wanted.bg_color) and found.skew.is_equal_approx(wanted.skew),
					"%s 的 %s，請重新執行 tools/build_theme.gd" % [type, item])


func _scripts(directory: String) -> Array[String]:
	return _files(directory, "gd")


func _scenes(directory: String) -> Array[String]:
	return _files(directory, "tscn")


func _files(directory: String, extension: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.get_extension() == extension:
			found.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		found.append_array(_files(directory.path_join(child), extension))
	return found
