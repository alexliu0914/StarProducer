extends TestCase
## 刻意失敗，供 tools/verify.sh 確認測試入口會回傳非零。


func test_fails() -> void:
	check_eq(1, 2, "刻意失敗")
