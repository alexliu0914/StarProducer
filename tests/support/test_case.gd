class_name TestCase
extends RefCounted
## 測試基底。以 test_ 開頭的方法由 run_tests.gd 執行，可使用 await。

var tree: SceneTree
var checks: int = 0
var failures: PackedStringArray = []


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s：預期 %s，實際 %s" % [message, expected, actual])
