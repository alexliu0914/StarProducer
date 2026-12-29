extends TestCase
## 美術清單、占位圖、缺圖備援與構圖計算。

const FIXTURE_ROOT: String = "res://tests/fixtures/art"
const MISSING_ROOT: String = "res://no_such_folder"
const SOURCES: String = "res://art_sources/p13b"
## 使用者核准的七張正式美術。
const APPROVED: Array[String] = [
	"bg_title", "bg_office", "bg_city_map", "bg_riverside", "bg_theatre", "char_mu_default_body", "char_yuan_default_body",
]
const DOCUMENTED: Array[String] = [
	"id", "category", "file", "usage", "size", "min_size", "safe_area", "ui_occlusion", "stance", "gaze", "priority", "note",
]


func _records() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(ArtLibrary.MANIFEST_PATH))["assets"]


## 沒有正式素材時，只有圖示沿用占位圖，表情與頭像由全身立繪代替，其餘一律必須交付。
func test_every_asset_is_documented_and_has_something_to_show() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var files: Dictionary[String, bool] = {}
	check_eq(library.assets.size(), _records().size(), "ID 不重複")
	for record: Dictionary in _records():
		for field: String in DOCUMENTED:
			check(record.has(field), "%s 缺少 %s" % [record["id"], field])
		check(not files.has(record["file"]), "%s 檔名重複" % record["id"])
		files[record["file"]] = true
		if record.has("placeholder"):
			var texture: Texture2D = load(library.assets[record["id"]].placeholder)
			check(texture != null, "%s 沒有占位圖" % record["id"])
			var spec: Vector2 = library.assets[record["id"]].size
			check(absf(texture.get_size().aspect() - spec.aspect()) < ArtLibrary.RATIO_TOLERANCE, "%s 占位圖比例不符" % record["id"])
		elif not record["category"] in ["character_face", "portrait"]:
			check(library.has_official(record["id"]), "%s 必須有正式素材" % record["id"])


func test_official_files_match_the_required_size() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var delivered: Array[String] = []
	for record: Dictionary in _records():
		var id: String = record["id"]
		if not library.has_official(id):
			continue
		delivered.append(id)
		var actual: Vector2 = library.texture(id).get_size()
		var spec: Vector2 = library.assets[id].size
		check(absf(actual.aspect() - spec.aspect()) < ArtLibrary.RATIO_TOLERANCE, "%s 正式素材比例為 %s，規格為 %s" % [id, actual, spec])
		check(actual.x >= record["min_size"][0] and actual.y >= record["min_size"][1], "%s 低於最低解析度 %s" % [id, actual])
	for id: String in APPROVED:
		check(id in delivered, "%s 是已核准的正式素材" % id)


## 核准的原圖不可被覆寫，也不可被 Godot 匯入或打包。
func test_approved_sources_are_untouched_and_not_packaged() -> void:
	var folder: String = ProjectSettings.globalize_path(SOURCES)
	check(FileAccess.file_exists(folder.path_join(".gdignore")), "原圖目錄不可匯入")
	var lines: PackedStringArray = FileAccess.get_file_as_string(folder.path_join("SHA256SUMS")).strip_edges().split("\n")
	for file: String in ["title", "office", "city_map", "riverside", "theatre"].map(func(name: String) -> String: return "backgrounds/%s.png" % name) \
			+ ["characters/mu/reference.png", "characters/yuan/reference.png"]:
		check(Array(lines).any(func(line: String) -> bool: return line.ends_with("  " + file)), "%s 列在校驗碼清單" % file)
	for line: String in lines:
		var parts: PackedStringArray = line.split(" ", false)
		check_eq(FileAccess.get_sha256(folder.path_join(parts[1].strip_edges())), parts[0], "%s 與核准版本相同" % parts[1])


## 背景只轉檔，不縮放、不拉伸，也不改色。
func test_backgrounds_keep_every_approved_pixel() -> void:
	for id: String in APPROVED:
		if not id.begins_with("bg_"):
			continue
		var file: String = "backgrounds/%s" % id.trim_prefix("bg_")
		var source: Image = Image.load_from_file(ProjectSettings.globalize_path(SOURCES.path_join(file + ".png")))
		var derived: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/%s.webp" % file))
		source.convert(Image.FORMAT_RGB8)
		derived.convert(Image.FORMAT_RGB8)
		check(source.get_size() == derived.get_size() and source.get_data() == derived.get_data(), "%s 與原圖逐像素相同" % id)


## 去背乾淨、主體不透明，而且頭頂、腳底與臉部都在清單記錄的位置，畫面才能只靠清單定位。
func test_official_characters_are_cut_out_and_aligned() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	for character: String in ["mu", "yuan"]:
		var asset: ArtAsset = library.assets[ArtLibrary.body_id(character, "default")]
		var image: Image = _pixels(library, asset.id)
		var size: Vector2 = image.get_size()
		var used: Rect2 = image.get_used_rect()
		check(absf(used.position.y / size.y - 0.07) < 0.01, "%s 頭頂在 %.3f" % [character, used.position.y / size.y])
		check(absf(used.end.y / size.y - asset.pivot.y) < 0.004, "%s 腳底在 %.3f" % [character, used.end.y / size.y])
		var shoes: Rect2i = Rect2i(0, int(size.y * 0.93), int(size.x), int(size.y * 0.07))
		var feet: Rect2 = image.get_region(shoes).get_used_rect()
		check(absf(feet.get_center().x / size.x - asset.pivot.x) < 0.01, "%s 雙腳中點在 %.3f" % [character, feet.get_center().x / size.x])
		var solid: int = 0
		var faint: int = 0
		var data: PackedByteArray = image.get_data()
		for index: int in range(3, data.size(), 4):
			if data[index] == 255:
				solid += 1
			elif data[index] > 0:
				faint += 1
		check(solid > 400000, "%s 主體完全不透明，共 %d 像素" % [character, solid])
		check(faint < solid * 0.05, "%s 半透明只出現在邊緣與髮絲，共 %d 像素" % [character, faint])
		var face: Rect2i = Rect2i(asset.face.position * size, asset.face.size * size)
		check(_opaque_share(image, face) > 0.95, "%s 臉部範圍在頭部之內" % character)


func test_official_art_replaces_the_placeholder_without_code_changes() -> void:
	var library: ArtLibrary = ArtLibrary.new(FIXTURE_ROOT)
	check(library.has_official("bg_title"), "已提供正式素材")
	check_eq(library.texture("bg_title").get_size(), Vector2(320, 144), "使用正式素材")
	check(not library.has_official("icon_cash"), "未提供正式素材")
	check_eq(library.texture("icon_cash").get_size(), Vector2(96, 96), "沿用占位圖")
	check(library.texture("bg_office") == null, "兩者都沒有時由程式繪製")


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
	var library: ArtLibrary = ArtLibrary.new(FIXTURE_ROOT)
	check_eq(library.figure("mu", "default", "smile"), "char_mu_default_face_smile", "指定表情")
	check_eq(library.figure("mu", "no_such_outfit", "smile"), "char_mu_default_face_smile", "沒有的服裝改用預設")
	check_eq(library.figure("mu", "default", "crying"), "char_mu_default_face_neutral", "沒有的表情改用平靜")
	check_eq(library.worn_body("mu", "no_such_outfit"), "char_mu_default_body", "定位依據為預設服裝")


## 正式全身圖已含五官。還沒交付的表情只能顯示原圖，不可出現占位五官。
func test_undelivered_expressions_show_the_painted_face() -> void:
	check_eq(ArtLibrary.new(FIXTURE_ROOT).figure("mu", "default", "determined"), "char_mu_default_face_neutral", "先用正式的平靜表情")
	var library: ArtLibrary = ArtLibrary.new()
	for character: String in ["mu", "yuan"]:
		for expression: String in ["neutral", "smile", "surprised", "troubled", "determined"]:
			var expected: String = ArtLibrary.body_id(character, "default")
			for wanted: String in ["neutral", expression]:
				if library.has_official(ArtLibrary.face_id(character, "default", wanted)):
					expected = ArtLibrary.face_id(character, "default", wanted)
			check_eq(library.figure(character, "default", expression), expected, "%s 的 %s" % [character, expression])


## 表情必須與全身圖對齊，否則換表情時人物會跳動。直接放入未處理的原圖會在這裡擋下。
func test_delivered_expressions_line_up_with_the_body() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var body: Image = _pixels(library, "char_mu_default_body")
	check(_lines_up(body, body), "同一張圖")
	var source: Image = Image.load_from_file(ProjectSettings.globalize_path(SOURCES.path_join("characters/mu/reference.png")))
	check(not _lines_up(body, source), "未處理的原圖尺寸不同")
	var shifted: Image = Image.create_empty(body.get_width(), body.get_height(), false, Image.FORMAT_RGBA8)
	for offset: Vector2i in [Vector2i(12, 0), Vector2i(0, 12)]:
		shifted.fill(Color.TRANSPARENT)
		shifted.blit_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), offset)
		check(not _lines_up(body, shifted), "位置偏移 %s" % offset)
	for asset: ArtAsset in library.assets.values():
		if asset.category == "character_face" and library.has_official(asset.id):
			var own_body: String = asset.id.get_slice("_face_", 0) + "_body"
			check(_lines_up(_pixels(library, own_body), _pixels(library, asset.id)), "%s 沒有對齊 %s" % [asset.id, own_body])


## 除了去背與平移，人物的每個可見像素都與核准的原圖相同。
func test_characters_keep_every_approved_pixel() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var offsets: Dictionary[String, Vector2i] = {"mu": Vector2i(115, 113), "yuan": Vector2i(121, 117)}
	for character: String in offsets:
		var source: Image = Image.load_from_file(ProjectSettings.globalize_path(SOURCES.path_join("characters/%s/reference.png" % character)))
		source.convert(Image.FORMAT_RGBA8)
		var area: Rect2i = Rect2i(offsets[character], source.get_size())
		# 直接讀檔。Godot 匯入時會修補近乎透明的像素，不能用來比對。
		var derived: Image = Image.load_from_file(ProjectSettings.globalize_path(library.assets[ArtLibrary.body_id(character, "default")].file))
		derived.convert(Image.FORMAT_RGBA8)
		check(area.encloses(derived.get_used_rect()), "%s 沒有多出原圖以外的內容" % character)
		derived = derived.get_region(area)
		var visible: Array[PackedByteArray] = []
		for image: Image in [source, derived]:
			var canvas: Image = Image.create_empty(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8)
			canvas.blit_rect_mask(image, derived, Rect2i(Vector2i.ZERO, source.get_size()), Vector2i.ZERO)
			canvas.convert(Image.FORMAT_RGB8)
			visible.append(canvas.get_data())
		check(visible[0] == visible[1], "%s 的顏色與原圖相同" % character)


## 人物以有損壓縮匯入。輪廓必須和原始檔逐像素相同，臉部的誤差也不可超過核准時的範圍。
func test_compressed_characters_keep_their_outline_and_face() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	for character: String in ["mu", "yuan"]:
		var asset: ArtAsset = library.assets[ArtLibrary.body_id(character, "default")]
		var source: Image = Image.load_from_file(ProjectSettings.globalize_path(asset.file))
		source.convert(Image.FORMAT_RGBA8)
		var shown: Image = _pixels(library, asset.id)
		check_eq(shown.get_size(), source.get_size(), "%s 尺寸不變" % character)
		check(_alpha(shown) == _alpha(source), "%s 的透明度逐像素相同" % character)
		var face: Rect2i = Rect2i(asset.face.position * asset.size, asset.face.size * asset.size)
		var quality: Dictionary = _on_gray(source, face).compute_image_metrics(_on_gray(shown, face), false)
		check(quality["peak_snr"] >= 40.0, "%s 臉部 PSNR %.1f dB" % [character, quality["peak_snr"]])


func test_portrait_uses_the_delivered_file_or_crops_the_body() -> void:
	var view: PortraitView = PortraitView.new()
	view.setup(ArtLibrary.new(FIXTURE_ROOT), "mu")
	check_eq(view._texture.get_size(), Vector2(32, 32), "已交付頭像")
	check_eq(view._region, Rect2(0, 0, 1, 1), "顯示整張頭像")
	var library: ArtLibrary = ArtLibrary.new()
	for character: String in ["mu", "yuan"]:
		var body: ArtAsset = library.assets[ArtLibrary.body_id(character, "default")]
		view.setup(library, character)
		check(view._texture == library.texture(body.id), "%s 改用全身立繪" % character)
		check(view._region.encloses(body.face), "%s 臉部完整" % character)
		check(Rect2(0, 0, 1, 1).encloses(view._region), "%s 裁切範圍在圖內" % character)
		check(absf((view._region.size * body.size).aspect() - 1.0) < 0.001, "%s 沒有拉伸" % character)
	view.setup(ArtLibrary.new(MISSING_ROOT, MISSING_ROOT), "mu")
	check(view._texture == null, "沒有任何圖片時畫成單色圓形")
	view.free()


func test_png_deliveries_are_accepted_like_webp() -> void:
	var library: ArtLibrary = ArtLibrary.new(FIXTURE_ROOT)
	check_eq(library.assets["char_mu_default_face_neutral"].file.get_extension(), "webp", "清單寫的是 webp")
	check_eq(library.texture("char_mu_default_face_neutral").get_size(), Vector2(64, 96), "實際交付 png 也能使用")


## 檔名打錯時遊戲會默默使用占位圖，因此在這裡擋下。
func test_every_delivered_file_belongs_to_the_manifest() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var known: Dictionary[String, bool] = {}
	for asset: ArtAsset in library.assets.values():
		known[asset.file.get_basename()] = true
	for extension: String in ["webp", "png", "jpg", "jpeg", "svg"]:
		for path: String in _files(ArtLibrary.OFFICIAL_ROOT, extension):
			check(known.has(path.get_basename()), "%s 不在清單內，請檢查檔名" % path)
	check(not known.is_empty(), "清單有內容")


func test_background_safe_areas_are_visible_on_every_screen() -> void:
	for record: Dictionary in _records():
		if record["category"] != "background":
			continue
		var image: Vector2 = Vector2(record["size"][0], record["size"][1])
		var safe: Rect2 = Rect2(record["safe_area"][0], record["safe_area"][1], record["safe_area"][2], record["safe_area"][3])
		var focus: Vector2 = Vector2(record["focus"][0], record["focus"][1])
		for view: Vector2 in [Vector2(1280, 720), Vector2(1600, 720)]:
			var shown: Rect2 = ArtView.cover(image, view, focus)
			var area: Rect2 = Rect2(shown.position + safe.position * shown.size, safe.size * shown.size)
			check(Rect2(Vector2.ZERO, view).grow(1.0).encloses(area), "%s 的安全區在 %s 被裁掉" % [record["id"], view])


func test_backgrounds_cover_every_screen_without_stretching() -> void:
	var image: Vector2 = Vector2(1672, 941)
	for view: Vector2 in [Vector2(1280, 720), Vector2(1113, 626), Vector2(1600, 720), Vector2(1544, 720), Vector2(1680, 720), Vector2(960, 720)]:
		for focus: Vector2 in [Vector2(0.5, 0.5), Vector2(0.0, 0.0), Vector2(1.0, 1.0)]:
			var rect: Rect2 = ArtView.cover(image, view, focus)
			check(absf(rect.size.aspect() - image.aspect()) < 0.001, "%s 比例不變" % view)
			check(rect.grow(0.01).encloses(Rect2(Vector2.ZERO, view)), "%s 填滿畫面" % view)


func test_world_and_story_only_refer_to_existing_content() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	var content: ContentLoader = ContentLoader.load_all()
	var world: World = World.load_world()
	check(library.assets.has(world.prologue_background), "開場背景")
	check_eq(world.locations.size(), content.catalog.artists.size(), "每位新人各有一個地點")
	for location: World.Location in world.locations.values():
		check(library.assets.has(location.background) and library.assets.has(location.icon), "%s 的素材" % location.id)
		check(content.catalog.artists.has(location.artist_id), "%s 的藝人" % location.id)
		check(world.profiles.has(location.artist_id), "%s 的人物資料" % location.id)
		check(world.location_of(location.artist_id) == location, "%s 可由藝人找回地點" % location.id)
		check(library.assets.has(ArtLibrary.portrait_id(location.artist_id)), "%s 的頭像" % location.id)
	for scene: Story.Scene in content.story.scenes.values():
		for step: Story.Step in scene.steps:
			check(library.assets.has(ArtLibrary.face_id(scene.artist, "default", step.expression)), "%s 的表情 %s" % [step.id, step.expression])


## 內文以外的字重也必須涵蓋遊戲用字，否則標題會出現方框。
func test_every_font_covers_the_game_text() -> void:
	var text: String = ""
	for path: String in ["res://data/opening.json", "res://data/story.json", "res://data/world.json"] + _scripts("res://src/ui") + _scenes("res://scenes"):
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
		for item: String in expected.get_constant_list(type):
			check_eq(actual.get_constant(item, type), expected.get_constant(item, type), "%s 的 %s" % [type, item])
		for item: String in expected.get_stylebox_list(type):
			var wanted: StyleBoxFlat = expected.get_stylebox(item, type) as StyleBoxFlat
			if wanted:
				var found: StyleBoxFlat = actual.get_stylebox(item, type) as StyleBoxFlat
				check(found != null and found.bg_color.is_equal_approx(wanted.bg_color) and found.skew.is_equal_approx(wanted.skew),
					"%s 的 %s，請重新執行 tools/build_theme.gd" % [type, item])


## 完全透明的像素仍帶有顏色，玩家看不到，因此先合成到底色再比較。
func _on_gray(image: Image, area: Rect2i) -> Image:
	var canvas: Image = Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.5, 0.5, 0.5))
	canvas.blend_rect(image, area, Vector2i.ZERO)
	return canvas


func _alpha(image: Image) -> PackedByteArray:
	var alpha: PackedByteArray = []
	var data: PackedByteArray = image.get_data()
	alpha.resize(data.size() / 4)
	for index: int in alpha.size():
		alpha[index] = data[index * 4 + 3]
	return alpha


func _pixels(library: ArtLibrary, id: String) -> Image:
	var image: Image = library.texture(id).get_image()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	return image


## 尺寸相同，而且輪廓外框相差不超過 4 像素。
func _lines_up(body: Image, face: Image) -> bool:
	if body.get_size() != face.get_size():
		return false
	var first: Rect2i = body.get_used_rect()
	var second: Rect2i = face.get_used_rect()
	for gap: Vector2i in [first.position - second.position, first.end - second.end]:
		if maxi(absi(gap.x), absi(gap.y)) > 4:
			return false
	return true


func _opaque_share(image: Image, area: Rect2i) -> float:
	var solid: int = 0
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			solid += int(image.get_pixel(x, y).a > 0.99)
	return solid / float(area.get_area())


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
