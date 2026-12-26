class_name DialogueHistory
extends RefCounted
## 最近看過的台詞，只供回顧。不存檔，也不影響遊戲狀態。

const LIMIT: int = 120


class Line extends RefCounted:
	## 旁白為空字串。
	var speaker: String
	var text: String


var lines: Array[Line] = []


func add(speaker: String, text: String) -> void:
	var line: Line = Line.new()
	line.speaker = speaker
	line.text = text
	lines.append(line)
	if lines.size() > LIMIT:
		lines.pop_front()


func clear() -> void:
	lines.clear()
