extends SceneTree
## 表情回退與服裝規則的測試。由 tools/art/tests/test_expression_prototype.py 在獨立專案中執行。

const ExpressionLibrary = preload("res://expression_library.gd")

var _failures: int = 0
var _checks: int = 0
var _files: Dictionary[String, Texture2D] = {}


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://expression_sets.json"))
	var real: Array = data["sets"].duplicate(true)
	data["sets"] = [
		{"id": "shared", "patch": [64, 64, 32, 32], "patches": ["smile", "happy"], "full": {"street": ["tired"]}, "bodies": {"street": {}, "campus": {}}},
		{"id": "gala", "patch": [128, 64, 64, 32], "patches": ["smile"], "full": {}, "bodies": {"gala": {}}},
	]
	for name: String in ["street", "campus", "gala", "stage", "shared/patch_smile", "gala/patch_smile", "street/full_tired"]:
		_files[name] = ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var library: ExpressionLibrary = ExpressionLibrary.new(data, func(name: String) -> Texture2D: return _files.get(name))

	_expect(library, "street", "smile", "smile", "street", "shared/patch_smile", "使用覆蓋圖")
	_expect(library, "campus", "smile", "smile", "campus", "shared/patch_smile", "相容的服裝共用")
	_expect(library, "gala", "smile", "smile", "gala", "gala/patch_smile", "不相容的服裝使用自己的")
	_expect(library, "street", "tired", "tired", "street/full_tired", "", "頭部角度不同時使用整張立繪")
	_expect(library, "campus", "tired", "neutral", "campus", "", "整張立繪不可套用到別套服裝")
	_expect(library, "street", "happy", "neutral", "street", "", "列在設定但檔案遺失")
	_expect(library, "stage", "smile", "neutral", "stage", "", "沒有登記的服裝")
	_expect(library, "street", "no_such_expression", "neutral", "street", "", "未知的表情")
	for expression: String in ["neutral", "confident", "determined", "disappointed", "troubled", "surprised"]:
		_expect(library, "street", expression, "neutral", "street", "", "%s 尚未交付" % expression)
	_check(library.look("nobody", "smile").figure == null, "沒有立繪時不會中斷")

	var area: Rect2 = library.look("gala", "smile").area
	_check(area.is_equal_approx(Rect2(128 / 1136.0, 64 / 1704.0, 64 / 1136.0, 32 / 1704.0)), "每組使用自己的座標")
	_check(library.look("street", "smile").same_as(library.look("street", "smile")), "相同的表情")
	_check(not library.look("street", "smile").same_as(library.look("street", "neutral")), "立繪相同但表情不同，不可視為相同")
	_check(not library.look("street", "smile").same_as(library.look("campus", "smile")), "服裝不同")

	# 交付前的正式設定：九種表情都顯示原本的立繪，與目前的遊戲相同。
	data["sets"] = real
	var shipped: ExpressionLibrary = ExpressionLibrary.new(data, func(name: String) -> Texture2D: return _files["street"] if name.ends_with("_body") else null)
	_check(data["expressions"].size() == 9, "九種表情")
	for record: Dictionary in data["expressions"]:
		for body: String in ["char_mu_default_body", "char_yuan_default_body"]:
			var found: ExpressionLibrary.Look = shipped.look(body, record["id"])
			_check(found.figure == _files["street"] and found.patch == null, "%s 的 %s 顯示立繪" % [body, record["id"]])
	print("邏輯測試 %d 項，失敗 %d 項" % [_checks, _failures])
	quit(1 if _failures else 0)


func _expect(library: ExpressionLibrary, body: String, wanted: String, shown: String, figure: String, patch: String, label: String) -> void:
	var found: ExpressionLibrary.Look = library.look(body, wanted)
	_check(found.expression == shown and found.figure == _files[figure] and found.patch == _files.get(patch), "%s：%s 的 %s" % [label, body, wanted])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL %s" % label)
