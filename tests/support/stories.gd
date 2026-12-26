class_name Stories
extends RefCounted
## 只供測試播放機制使用的固定劇本，因此改寫正式劇情時不必一起修改這些測試。

## 每位新人各 13 個短場景，全部可以重選。
const CLASSIC: String = "res://tests/fixtures/story/classic.json"
## 兩段會留下記憶的相遇與再訪，接在 CLASSIC 之前使用。
const MEETINGS: String = "res://tests/fixtures/story/meetings.json"


static func data(path: String = CLASSIC) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func classic() -> Story:
	return Story.from_data(data())
