extends TestCase


func _opening() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.OPENING_PATH))


func _check_rejected(content: Variant, expected: String) -> void:
	var errors: String = "；".join(ContentValidator.validate(content))
	check(errors.contains(expected), "應回報「%s」，實際「%s」" % [expected, errors])


func test_opening_data_is_valid() -> void:
	var result: ContentLoader = ContentLoader.load_catalog()
	check_eq(result.errors, PackedStringArray(), "正式資料應通過")
	check_eq(result.data["artists"].size(), 2, "首月應有兩位新人")


func test_rejects_wrong_root_and_missing_lists() -> void:
	_check_rejected([], "根節點必須是物件")
	_check_rejected({}, "artists：必須是非空陣列")


func test_rejects_unsupported_version() -> void:
	var content: Dictionary = _opening()
	content["version"] = 2
	_check_rejected(content, "version 必須介於 1 到 1")


func test_rejects_fractional_and_text_money() -> void:
	var content: Dictionary = _opening()
	content["cash"] = 100.5
	content["rent"] = "8000"
	_check_rejected(content, "cash 必須是整數")
	_check_rejected(content, "rent 必須是整數")


func test_rejects_duplicate_ids_in_every_list() -> void:
	for list_name: String in ["artists", "actions", "auditions"]:
		var content: Dictionary = _opening()
		content[list_name].append(content[list_name][0].duplicate())
		_check_rejected(content, "%s：ID 重複" % list_name)


func test_rejects_ability_over_cap() -> void:
	var content: Dictionary = _opening()
	content["artists"][0]["sing"] = 901
	_check_rejected(content, "sing 超過上限")


func test_rejects_minor_artist() -> void:
	var content: Dictionary = _opening()
	content["artists"][0]["age"] = 17
	_check_rejected(content, "age 必須介於 18")


func test_rejects_unknown_stat_and_partial_training() -> void:
	var content: Dictionary = _opening()
	content["actions"][2]["stat"] = "dance"
	content["actions"][3].erase("gain")
	_check_rejected(content, "不存在的能力 dance")
	_check_rejected(content, "stat 與 gain 必須同時存在")


func test_rejects_missing_or_paid_rest() -> void:
	var content: Dictionary = _opening()
	content["actions"][0]["cost"] = 1
	_check_rejected(content, "cost 必須為 0")
	content["actions"].remove_at(0)
	_check_rejected(content, "缺少必要動作 rest")


func test_rejects_unknown_field() -> void:
	var content: Dictionary = _opening()
	content["auditions"][0]["script"] = "quit()"
	_check_rejected(content, "未知欄位 script")


func test_loader_reports_missing_and_malformed_files() -> void:
	check(not ContentLoader.load_catalog("res://data/missing.json").errors.is_empty(), "缺檔應回報錯誤")
	var malformed: ContentLoader = ContentLoader.load_catalog("res://tests/fixtures/content/malformed.json")
	check(not malformed.errors.is_empty(), "語法錯誤應回報錯誤")
	check(malformed.data.is_empty(), "失敗時不應提供資料")
