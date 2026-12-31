extends TestCase
## 版本識別：標題、APK 的 versionName 與 versionCode 都來自 project.godot 的版本，commit 由建置腳本寫入。

const PATH: String = "user://test_build_info.json"
const PRESETS: String = "res://export_presets.cfg"


func tear_down() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _read(content: String) -> BuildInfo:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(content)
	file.close()
	return BuildInfo.read(PATH)


func _version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func test_the_title_shows_the_version_and_commit() -> void:
	var shown: String = _read('{"commit": "45ffa4f"}').title()
	check_eq(shown, "首月試玩版　P1.4D-3 Alpha\n版本 %s（45ffa4f）" % _version(), "標題")


## 沒有建置資訊、內容損壞或不是 commit 時，照實說是開發環境，不顯示來路不明的文字。
func test_a_development_run_says_so() -> void:
	var expected: String = "首月試玩版　P1.4D-3 Alpha\n版本 %s（開發環境）" % _version()
	check_eq(BuildInfo.read("user://no_such_file.json").title(), expected, "沒有檔案")
	for content: String in ["", "[]", "{}", '{"commit": 1}', '{"commit": ""}', '{"commit": "main"}', '{"commit": "45ffa4"}', '{"commit": "45ffa4f\\n假的"}', '{"commit": "45FFA4F"}']:
		check_eq(_read(content).title(), expected, content)


## 版本每增加一級，versionCode 一定變大。手機以它判斷能不能覆蓋安裝。
func test_every_newer_version_has_a_larger_code() -> void:
	var last: int = 1
	for version: String in ["0.1.0", "0.1.1", "0.1.99", "0.2.0", "0.99.99", "1.0.0", "1.0.1", "12.34.56"]:
		var code: int = BuildInfo.version_code(version)
		check(code > last, "%s：%d 大於 %d" % [version, code, last])
		last = code
	check_eq(BuildInfo.version_code("0.1.0"), 100, "第一個試玩版大於先前固定的 1")
	for wrong: String in ["", "0.1", "0.1.0.1", "0.1.100", "0.100.0", "a.b.c", "0.1.-1", "0.0.0", "01.1.0", "300000.0.0"]:
		check_eq(BuildInfo.version_code(wrong), 0, "不接受 %s" % wrong)


## APK 的設定與遊戲顯示的版本一致，套件名稱不變。
func test_the_android_preset_matches_the_game() -> void:
	var presets: ConfigFile = ConfigFile.new()
	check_eq(presets.load(PRESETS), OK, "讀取")
	check_eq(presets.get_value("preset.0.options", "version/code"), BuildInfo.version_code(_version()), "versionCode 由版本換算")
	check_eq(presets.get_value("preset.0.options", "version/name"), "", "versionName 沿用遊戲版本，不另外填寫")
	check_eq(presets.get_value("preset.0.options", "package/unique_name"), "com.starproducer.game", "套件名稱")
	check_eq(presets.get_value("preset.0.options", "user_data_backup/allow"), false, "不備份存檔")


## 建置資訊只在建置時存在，不可提交。
func test_the_build_stamp_is_never_committed() -> void:
	check(FileAccess.get_file_as_string("res://.gitignore").contains("/data/build_info.json"), "列在 .gitignore")
	check(BuildInfo.PATH.ends_with("/data/build_info.json") and not FileAccess.file_exists(BuildInfo.PATH), "開發環境沒有這個檔案")
