extends LayoutCase
## 大字模式。


func test_large_text() -> void:
	await _check_all_screens(UiTokens.LARGE_TEXT_SCALE, Vector4.ZERO)
