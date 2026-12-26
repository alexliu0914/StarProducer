extends TestCase
## 畫面或資料出現字型缺少的字時失敗，避免手機上顯示方框。

const TEXT_ROOTS: Array[String] = ["res://data", "res://scenes", "res://src"]
const TEXT_EXTENSIONS: Array[String] = ["gd", "tscn", "json"]


func test_font_covers_all_game_text() -> void:
	var font: Font = ThemeDB.get_project_theme().default_font
	check_eq(font.resource_path, "res://assets/fonts/NotoSansTC-Regular.otf", "預設字型")
	var missing: Dictionary[String, bool] = {}
	for root: String in TEXT_ROOTS:
		for path: String in _text_files(root):
			for character: String in FileAccess.get_file_as_string(path):
				if character.unicode_at(0) > 32 and not font.has_char(character.unicode_at(0)):
					missing[character] = true
	check(missing.is_empty(), "字型缺字：%s" % "".join(missing.keys()))


func _text_files(directory: String) -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(directory):
		if file.get_extension() in TEXT_EXTENSIONS:
			files.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		files.append_array(_text_files(directory.path_join(child)))
	return files
