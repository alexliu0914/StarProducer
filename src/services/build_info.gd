class_name BuildInfo
extends RefCounted
## 這一份遊戲是哪個版本、由哪個 commit 建置。回報問題時才能對應到同一份內容。
##
## 版本只寫在 project.godot，APK 的 versionName 沿用它，versionCode 由它換算。commit 由建置腳本寫入 PATH，
## 直接由專案執行時沒有這個檔案。

const PATH: String = "res://data/build_info.json"
const EDITION: String = "首月試玩版"
const STAGE: String = "P1.4D-3 Alpha"
const DEVELOPMENT: String = "開發環境"
## 次版本與修訂版本的上限，再大就會進位到上一級的 versionCode。
const PART_LIMIT: int = 100
## Google Play 接受的最大 versionCode。
const MAX_CODE: int = 2100000000

var version: String = ProjectSettings.get_setting("application/config/version")
## 短 commit。不是由建置腳本產生時為空字串。
var commit: String


static func read(path: String = PATH) -> BuildInfo:
	var info: BuildInfo = BuildInfo.new()
	if not FileAccess.file_exists(path):
		return info
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
		var found: Variant = (json.data as Dictionary).get("commit")
		var is_commit: RegEx = RegEx.create_from_string("\\A[0-9a-f]{7,40}\\z")
		if found is String and is_commit.search(found):
			info.commit = found
	return info


## 標題畫面的兩行文字。
func title() -> String:
	return "%s　%s\n版本 %s（%s）" % [EDITION, STAGE, version, commit if commit else DEVELOPMENT]


## Android 以這個數字判斷新舊，只有較大或相同的才能覆蓋安裝。1.2.3 為 10203。不合格式時為 0。
static func version_code(text: String) -> int:
	if RegEx.create_from_string("\\A(0|[1-9][0-9]*)\\.(0|[1-9][0-9]?)\\.(0|[1-9][0-9]?)\\z").search(text) == null:
		return 0
	var parts: PackedStringArray = text.split(".")
	var code: int = (parts[0].to_int() * PART_LIMIT + parts[1].to_int()) * PART_LIMIT + parts[2].to_int()
	return code if code <= MAX_CODE else 0
