class_name BaselineCase
extends TestCase
## 與凍結結果比較的共用步驟。預期結果只能讀取，測試不可寫入，見 docs/BASELINE.md。


## 兩邊的案例必須完全相同，不可多也不可少，數量也必須等於 count。
func compare(name: String, actual: Dictionary, count: int) -> void:
	var expected: Variant = Golden.read(name)
	if not expected is Dictionary:
		check(false, "讀不到凍結的結果 %s" % name)
		return
	check_eq([expected.size(), actual.size()], [count, count], "%s 的案例數量" % name)
	for key: String in expected:
		check(actual.has(key), "%s 沒有執行 %s" % [name, key])
	for key: String in actual:
		if check_that(expected.has(key), "%s 沒有凍結 %s" % [name, key]):
			same(expected[key], actual[key], "%s 的 %s" % [name, key])


func same(expected: Variant, actual: Variant, label: String) -> void:
	var found: PackedStringArray = Golden.differences(expected, Golden.normalized(actual))
	check(found.is_empty(), "%s 有 %d 處不同\n       %s" % [label, found.size(), "\n       ".join(found.slice(0, Golden.MOST))])


func check_that(condition: bool, message: String) -> bool:
	check(condition, message)
	return condition


## 每個案例中所有的步驟，依步驟的種類取出。
func steps_of(data: Dictionary, kind: String) -> Array:
	var result: Array = []
	for key: String in data:
		for step: Dictionary in data[key]:
			if step["do"] == kind:
				result.append(step)
	return result
