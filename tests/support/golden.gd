class_name Golden
extends RefCounted
## 對照基準的讀寫與比較。預期結果由重構前的正式程式凍結，見 docs/BASELINE.md。
##
## 比較只看值，不呼叫任何遊戲程式，因此重構不會同時改變兩邊。

const ROOT: String = "res://tests/fixtures/golden"
const SAVES: String = ROOT + "/saves"
const SAMPLES: String = "res://tests/fixtures/saves"
const MANIFEST: String = ROOT + "/manifest.json"
## 一次最多列出幾個不同之處。
const MOST: int = 12


## 兩邊都經過 JSON，數字與清單的型別才會一致。
static func normalized(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


## 列出所有不同之處，相同時為空。缺少、多出、型別、數值與清單順序都算不同。
static func differences(expected: Variant, actual: Variant, path: String = "") -> PackedStringArray:
	var result: PackedStringArray = []
	_compare(expected, actual, path, result)
	return result


static func _compare(expected: Variant, actual: Variant, path: String, result: PackedStringArray) -> void:
	if expected is Dictionary and actual is Dictionary:
		for key: Variant in expected:
			if not actual.has(key):
				result.append("%s/%s：缺少" % [path, key])
			else:
				_compare(expected[key], actual[key], "%s/%s" % [path, key], result)
		for key: Variant in actual:
			if not expected.has(key):
				result.append("%s/%s：多出" % [path, key])
	elif expected is Array and actual is Array:
		if expected.size() != actual.size():
			result.append("%s：預期 %d 項，實際 %d 項" % [path, expected.size(), actual.size()])
		for index: int in mini(expected.size(), actual.size()):
			_compare(expected[index], actual[index], "%s[%d]" % [path, index], result)
	elif typeof(expected) != typeof(actual) or expected != actual:
		result.append("%s：預期 %s，實際 %s" % [path, str(expected).left(120), str(actual).left(120)])


static func read(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [ROOT, name]))


## 每個案例一行、案例中的每一步一行，差異才容易閱讀。鍵依字母排序，因此重新產生會逐位元相同。
static func text_of(data: Dictionary) -> String:
	var keys: Array = data.keys()
	keys.sort()
	var cases: PackedStringArray = []
	for key: String in keys:
		var value: Variant = data[key]
		if value is Array:
			cases.append("%s:[\n%s]" % [JSON.stringify(key), ",\n".join(value.map(func(step: Variant) -> String: return JSON.stringify(step, "", true)))])
		else:
			cases.append("%s:%s" % [JSON.stringify(key), JSON.stringify(value, "", true)])
	return "{\n%s\n}\n" % ",\n".join(cases)


## 全部原始樣本的名稱，不含只供測試升級機制的第 0 版。
static func sample_names() -> Array[String]:
	var result: Array[String] = []
	for file: String in DirAccess.get_files_at(SAMPLES):
		if file.begins_with("schema_") and file.ends_with(".json") and not file.begins_with("schema_0"):
			result.append(file.get_basename())
	result.sort()
	return result


## 第 1 到 9 版的正式樣本合起來的指紋。由當時發布的程式寫出，永遠不可改變。
static func old_samples_sha256() -> String:
	var lines: PackedStringArray = []
	for name: String in sample_names():
		if not name.begins_with("schema_10"):
			lines.append("%s %s.json\n" % [sha256(sample_bytes(name)), name])
	return sha256("".join(lines).to_utf8_buffer())


static func sample_bytes(name: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes("%s/%s.json" % [SAMPLES, name])


static func sha256(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	# 引擎不接受空的內容，空內容的指紋就是沒有加入任何內容。
	if not bytes.is_empty():
		hashing.update(bytes)
	return hashing.finish().hex_encode()


## 指定的檔案與資料夾全部內容的指紋。路徑或內容有任何不同，結果就不同。
static func sha256_of_tree(root: String, paths: Array[String]) -> String:
	var files: Array[String] = []
	for path: String in paths:
		if FileAccess.file_exists(root.path_join(path)):
			files.append(path)
		else:
			_list_files(root, path, files)
	files.sort()
	var lines: PackedStringArray = []
	for file: String in files:
		lines.append("%s %s\n" % [sha256(FileAccess.get_file_as_bytes(root.path_join(file))), file])
	return sha256("".join(lines).to_utf8_buffer())


static func _list_files(root: String, path: String, files: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(root.path_join(path))
	if directory == null:
		return
	directory.include_hidden = true
	for file: String in directory.get_files():
		files.append(path.path_join(file))
	for child: String in directory.get_directories():
		_list_files(root, path.path_join(child), files)
