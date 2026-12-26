class_name StoryWalker
extends RefCounted
## 測試與開發工具用：載入劇情草稿，並走訪一段劇情的所有選擇組合。


class Route extends RefCounted:
	var picks: Array[String] = []
	var labels: Array[String] = []
	var seen: Array[String] = []
	## 途中顯示的字數，不含選項。
	var characters: int = 0
	var session: GameSession


## 把草稿場景放在正式劇情之前，再以正式的規則檢查與載入。
static func load_draft(path: String, catalog: Catalog, errors: PackedStringArray) -> Story:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ContentLoader.STORY_PATH))
	var draft: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data["scenes"] = draft["scenes"] + data["scenes"]
	errors.append_array(StoryValidator.validate(data, catalog))
	return Story.from_data(data) if errors.is_empty() else null


## 從同一個起點走完每一種選擇組合。start 每次回傳全新的遊戲。
static func routes(story: Story, start: Callable, artist_id: String, action: String) -> Array[Route]:
	var result: Array[Route] = []
	var pending: Array[Array] = [[]]
	while not pending.is_empty():
		var picks: Array = pending.pop_back()
		var route: Route = Route.new()
		route.session = start.call()
		var player: StoryPlayer = StoryPlayer.new(story, route.session, story.scene_for(route.session, artist_id, action))
		var complete: bool = true
		while player.step:
			route.seen.append(player.step.id)
			route.characters += player.step.text.length()
			if not player.is_waiting_for_choice():
				player.advance()
			elif route.picks.size() < picks.size():
				var picked: Story.Option = player.step.options[picks[route.picks.size()]]
				route.picks.append(picked.id)
				route.labels.append(picked.label)
				player.choose(picked.id)
			else:
				for index: int in range(player.step.options.size() - 1, -1, -1):
					pending.append(picks + [index])
				complete = false
				break
		if complete:
			result.append(route)
	return result
