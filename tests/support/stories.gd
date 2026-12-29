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


## 把 story 交給這一局，再播放其中一個場景。測試以此明確注入自己的劇情，正式流程由 GameService 指定。
static func play(story: Story, session: GameSession, scene_id: String) -> StoryPlayer:
	session.use_story(story)
	return StoryPlayer.new(session, scene_id)


## 新人目前對這種行動的回應。沒有可以播放的場景時會出錯，等同測試失敗。
static func respond(story: Story, session: GameSession, artist_id: String, action: String) -> StoryPlayer:
	return play(story, session, story.scene_for(session, artist_id, action).id)


## 沒有經過 StoryValidator 檢查的單一場景劇情。只有測試可以略過檢查。
static func unchecked(nodes: Array, artist_id: String = "mu", action: String = Story.TALK) -> Story:
	return Story.from_data({"scenes": [{"id": "test_scene", "artist": artist_id, "action": action, "nodes": nodes}]})


## unchecked 使用的節點，只有必要的欄位，extra 補上其他欄位。
static func node(id: String, extra: Dictionary = {}) -> Dictionary:
	return {"id": id, "speaker": Story.NARRATOR, "expression": "neutral", "text": id}.merged(extra, true)
