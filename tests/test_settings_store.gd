extends TestCase

const PATH: String = "user://test_settings_store.json"


func _load_from(text: String) -> SettingsStore:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var store: SettingsStore = SettingsStore.new(PATH)
	store.load_settings()
	DirAccess.remove_absolute(PATH)
	return store


func test_round_trip() -> void:
	var store: SettingsStore = SettingsStore.new(PATH)
	store.large_text = true
	check_eq(store.save_settings(), OK, "寫入結果")
	var loaded: SettingsStore = SettingsStore.new(PATH)
	loaded.load_settings()
	DirAccess.remove_absolute(PATH)
	check_eq(loaded.large_text, true, "大字模式")
	check_eq(loaded.fullscreen, false, "全螢幕")


func test_damaged_file_uses_defaults() -> void:
	for text: String in ["", "{", "[]", '{"large_text": "yes"}']:
		check_eq(_load_from(text).large_text, false, "內容 %s" % text)
