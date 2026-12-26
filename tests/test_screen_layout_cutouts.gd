extends LayoutCase
## 大字模式，左右兩側都有前鏡頭。


## S23 Ultra 的前鏡頭在橫向時位於左側或右側中央。
func test_large_text_with_cutouts_on_both_sides() -> void:
	await _check_all_screens(UiTokens.LARGE_TEXT_SCALE, Vector4(56, 0, 56, 0))
