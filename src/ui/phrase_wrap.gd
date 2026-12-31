class_name PhraseWrap
extends RefCounted
## 依標點換行。中文自動換行可能把「破產」這樣的詞拆開，或讓最後一行只剩一個字，重要的文字因此只在標點之後換行。

const BREAKS: String = "，、。？！"


## 每一行盡量放滿，但只在標點之後換行。單獨一句就放不下時保留原樣，由標籤自動換行。
static func wrap(text: String, font: Font, font_size: int, width: float) -> String:
	var lines: PackedStringArray = [""]
	for phrase: String in _phrases(text):
		if lines[-1] and font.get_string_size(lines[-1] + phrase, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			lines.append("")
		lines[-1] += phrase
	return "\n".join(lines)


static func _phrases(text: String) -> PackedStringArray:
	var result: PackedStringArray = [""]
	for index: int in text.length():
		result[-1] += text[index]
		# 金額裡的逗號是半形，不在換行的標點之中。
		if text[index] in BREAKS and index < text.length() - 1:
			result.append("")
	return result
