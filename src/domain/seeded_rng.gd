class_name SeededRng
extends RefCounted
## 可存檔、可重現的亂數來源。規則層只能透過它取得隨機值。

## 64 位元整數不含負號的最大位數。
const MAX_DIGITS: int = 19

var _generator: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_generator.seed = seed_value


## 由遊戲種子與一組名稱推導出獨立的亂數來源。同樣的內容一定得到同樣的結果，也不會動用其他來源。
## 以 SHA-256 計算，因此不受平台或引擎的雜湊實作影響。
static func derive(seed_value: int, names: Array[String]) -> SeededRng:
	return SeededRng.new(("%d/%s" % [seed_value, "/".join(names)]).sha256_buffer().decode_s64(0))


## 回傳含兩端的整數。
func roll(minimum: int, maximum: int) -> int:
	return _generator.randi_range(minimum, maximum)


## JSON 數字會遺失 64 位元精度，因此以十進位字串輸出。
func to_save() -> Dictionary[String, String]:
	return {"seed": str(_generator.seed), "rng_state": str(_generator.state)}


## 內容不合法時回傳 null。
static func from_save(saved: Dictionary) -> SeededRng:
	for key: String in ["seed", "rng_state"]:
		var text: Variant = saved.get(key)
		# 來回轉換一致才接受，藉此擋下超出 64 位元的字串。過長的文字會讓引擎報錯，因此先擋下。
		if not text is String or (text as String).trim_prefix("-").length() > MAX_DIGITS or str((text as String).to_int()) != text:
			return null
	var rng: SeededRng = SeededRng.new((saved["seed"] as String).to_int())
	rng._generator.state = (saved["rng_state"] as String).to_int()
	return rng
