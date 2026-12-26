extends SceneTree
## 開發用：走訪草稿劇情第一次見面的每一種選擇，以 Markdown 列出結果。
## 用法：godot --headless --script res://tools/walk_story.gd -- 草稿路徑


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	var errors: PackedStringArray = []
	var story: Story = StoryWalker.load_draft(arguments[0], catalog, errors) if not arguments.is_empty() else null
	if story == null:
		print("無法載入草稿：%s" % "；".join(errors))
		quit(1)
		return
	for artist_id: String in catalog.artists:
		print("### %s\n|選擇|句數|字數|評價|此時的公司上限|\n|---|---|---|---|---|" % catalog.artists[artist_id].name)
		for route: StoryWalker.Route in StoryWalker.routes(story, GameSession.new_game.bind(catalog, 42), artist_id, Story.MEET):
			var ceiling: int = route.session.share_ceiling(artist_id)
			print("|%s|%d|%d|%d|%s|" % [" → ".join(route.labels), route.seen.size(), route.characters, route.session.contract_score(artist_id),
				"暫時拒絕" if ceiling == People.REFUSED else "%d%%" % ceiling])
	quit()
