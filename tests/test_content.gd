extends TestCase


func _opening() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.OPENING_PATH))


func _check_rejected(content: Variant, expected: String) -> void:
	var errors: String = "；".join(ContentValidator.validate(content))
	check(errors.contains(expected), "應回報「%s」，實際「%s」" % [expected, errors])


func test_opening_data_is_valid() -> void:
	var result: ContentLoader = ContentLoader.load_catalog()
	check_eq(result.errors, PackedStringArray(), "正式資料應通過")
	check_eq(result.catalog.artists.size(), 2, "首月應有兩位新人")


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
	for list_name: String in ["artists", "actions", "auditions", "events"]:
		var content: Dictionary = _opening()
		content[list_name].append(content[list_name][0].duplicate())
		_check_rejected(content, "%s：ID 重複" % list_name)


## 能力由每一局產生，人物資料只指定模板。
func test_rejects_fixed_abilities_and_missing_template() -> void:
	var content: Dictionary = _opening()
	content["artists"][0]["sing"] = 320
	content["artists"][1].erase("template")
	_check_rejected(content, "未知欄位 sing")
	_check_rejected(content, "template 必須是非空字串")


func test_rejects_minor_artist() -> void:
	var content: Dictionary = _opening()
	content["artists"][0]["age"] = 17
	_check_rejected(content, "age 必須介於 18")


## 訓練內容只能寫在課程資料，見 test_courses.gd。
func test_rejects_training_outside_the_course_data() -> void:
	var content: Dictionary = _opening()
	content["actions"][2]["stat"] = "sing"
	content["actions"][2]["gain"] = 12
	_check_rejected(content, "未知欄位 stat")
	_check_rejected(content, "未知欄位 gain")


func test_rejects_missing_or_paid_rest() -> void:
	var content: Dictionary = _opening()
	content["actions"][0]["cost"] = 1
	_check_rejected(content, "cost 必須為 0")
	content["actions"].remove_at(0)
	_check_rejected(content, "缺少必要動作 rest")


## 玩家看得到的名稱與能不能新排入，都寫在資料裡。
func test_actions_need_a_name_and_a_valid_offered_flag() -> void:
	var content: Dictionary = _opening()
	content["actions"][1].erase("name")
	content["actions"][2]["offered"] = "no"
	content["actions"][3]["event_only"] = 1
	content["actions"][0]["offered"] = false
	_check_rejected(content, "actions[shift]：name 必須是非空字串")
	_check_rejected(content, "actions[rehearse]：offered 必須是布林值")
	_check_rejected(content, "actions[joint]：event_only 必須是布林值")
	_check_rejected(content, "actions[rest]：不可設定 offered")


func test_rejects_rest_that_cannot_break_exhaustion() -> void:
	for fatigue: int in [0, 5]:
		var content: Dictionary = _opening()
		content["actions"][0]["fatigue"] = fatigue
		_check_rejected(content, "actions[rest]：fatigue 必須小於 0")
	for field: String in ["gross", "weekly_limit"]:
		var content: Dictionary = _opening()
		content["actions"][0][field] = 1
		_check_rejected(content, "actions[rest]：不可設定 %s" % field)


func test_rejects_missing_or_invalid_rules() -> void:
	var content: Dictionary = _opening()
	content["rules"]["exhausted_fatigue"] = 101
	content["rules"]["audition"]["fatigue_divisor"] = 0
	content["rules"]["audition"]["prep_action"] = "nap"
	_check_rejected(content, "exhausted_fatigue 必須介於")
	_check_rejected(content, "fatigue_divisor 必須介於")
	_check_rejected(content, "prep_action 指向不存在的動作 nap")
	content.erase("rules")
	_check_rejected(content, "rules：必須是物件")


func test_rejects_unsafe_events() -> void:
	var content: Dictionary = _opening()
	var event: Dictionary = content["events"][0]
	event["trigger"] = "anytime"
	event["conditions"]["week"] = 0
	event["choices"][0]["effects"][0]["slots"] = [0, 0]
	event["choices"][0]["effects"][1]["action"] = "duet"
	event["choices"][1]["effects"] = [{"type": "run_script"}]
	_check_rejected(content, "不支援的 trigger anytime")
	_check_rejected(content, "week 必須介於")
	_check_rejected(content, "slots 必須是 0 到 20 的不重複格子")
	_check_rejected(content, "指向不存在的動作 duet")
	_check_rejected(content, "不支援的效果")


func test_reports_wrong_types_without_crashing() -> void:
	for wrong: Variant in ["0", 5, true, [], {}, null]:
		var content: Dictionary = _opening()
		content["actions"][0]["cost"] = wrong
		content["actions"][0]["fatigue"] = 5
		content["actions"][1]["weekly_limit"] = wrong if not wrong is int else 0
		content["events"][0]["trigger"] = wrong
		content["events"][0]["choices"][0]["effects"][0]["type"] = wrong
		_check_rejected(content, "actions[rest]：fatigue 必須小於 0")
		_check_rejected(content, "actions[shift]：weekly_limit 必須")
		_check_rejected(content, "不支援的 trigger")
		_check_rejected(content, "不支援的效果")


func test_rejects_unknown_field() -> void:
	var content: Dictionary = _opening()
	content["auditions"][0]["script"] = "quit()"
	_check_rejected(content, "未知欄位 script")


func test_loader_reports_missing_and_malformed_files() -> void:
	check(not ContentLoader.load_catalog("res://data/missing.json").errors.is_empty(), "缺檔應回報錯誤")
	var malformed: ContentLoader = ContentLoader.load_catalog("res://tests/fixtures/content/malformed.json")
	check(not malformed.errors.is_empty(), "語法錯誤應回報錯誤")
	check(malformed.catalog == null, "失敗時不應提供資料")
