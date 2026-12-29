extends RefCounted
## 表情顯示原型：決定某套服裝的某個表情要畫哪些圖。只供技術驗證，正式遊戲沒有使用。
##
## 不宣告 class_name，避免登記到遊戲的全域類別。圖片路徑由 textures 提供，因此可以用假資料測試。

const NEUTRAL: String = "neutral"


## 要畫的內容。patch 與整張立繪不會同時出現。
class Look extends RefCounted:
	## 實際顯示的表情。與要求的不同時，代表使用了回退。
	var expression: String = NEUTRAL
	var figure: Texture2D
	var patch: Texture2D
	## 覆蓋圖在立繪上的範圍，以立繪尺寸的比例表示。
	var area: Rect2

	## 兩個畫面看起來是否相同。只比較立繪會漏掉表情，換場時就不會淡化。
	func same_as(other: Look) -> bool:
		return figure == other.figure and patch == other.patch and area == other.area


var _fallbacks: Dictionary[String, String] = {}
## 服裝 ID 對應所屬的組。
var _sets: Dictionary[String, Dictionary] = {}
var _canvas: Vector2
## 傳入檔案名稱，回傳貼圖或 null。名稱為「服裝 ID」、「組別 ID/patch_表情」或「服裝 ID/full_表情」。
var _textures: Callable


func _init(data: Dictionary, textures: Callable) -> void:
	_textures = textures
	_canvas = Vector2(data["canvas"][0], data["canvas"][1])
	for record: Dictionary in data["expressions"]:
		_fallbacks[record["id"]] = record["fallback"] if record["fallback"] else ""
	for record: Dictionary in data["sets"]:
		for body: String in record["bodies"]:
			_sets[body] = record


## 找不到指定表情時，依設定的回退順序尋找，最後一定顯示普通的立繪。
func look(body: String, expression: String) -> Look:
	var wanted: String = expression if _fallbacks.has(expression) else NEUTRAL
	while wanted:
		var found: Look = _delivered(body, wanted)
		if found:
			return found
		wanted = _fallbacks[wanted]
	var plain: Look = Look.new()
	plain.figure = _textures.call(body)
	return plain


func _delivered(body: String, expression: String) -> Look:
	var record: Dictionary = _sets.get(body, {})
	if record.is_empty():
		return null
	var found: Look = Look.new()
	found.expression = expression
	# 整張立繪包含衣服，只能用在它自己的服裝。
	if expression in record["full"].get(body, []):
		found.figure = _textures.call("%s/full_%s" % [body, expression])
		return found if found.figure else null
	if expression in record["patches"]:
		found.figure = _textures.call(body)
		found.patch = _textures.call("%s/patch_%s" % [record["id"], expression])
		var area: Array = record["patch"]
		found.area = Rect2(Vector2(area[0], area[1]) / _canvas, Vector2(area[2], area[3]) / _canvas)
		return found if found.figure and found.patch else null
	return null
