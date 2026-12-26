extends SceneTree
## 以正式規則走完三種相處方式，列出統計與實際對話，供審稿與平衡檢查。
## 用法：godot --headless --script res://tools/story_routes.gd -- 輸出.md

const ROUTES: Array[String] = ["用心相處", "普通相處", "一再冒犯"]
const RANDOM_ROUTES: int = 500

var _content: ContentLoader = ContentLoader.load_all()


func _initialize() -> void:
	var lines: PackedStringArray = ["# 三種相處方式的實際對話", "",
		"由 `tools/story_routes.gd` 以正式規則與正式劇本產生，請修改劇本而不是這份文件。",
		"數值只給審稿者看，遊戲內不會顯示。三條路線都每天拜訪一次、每次都順便觀察，差別只有回答。", ""]
	for artist_id: String in _content.catalog.artists:
		var journeys: Array[Playthrough] = []
		for policy: Callable in [Playthrough.by_score(1), Playthrough.in_the_middle(), Playthrough.by_score(-1)]:
			journeys.append(_play(artist_id, policy))
		_summarise(lines, artist_id, journeys)
		for index: int in ROUTES.size():
			_transcript(lines, "%s：%s" % [_name(artist_id), ROUTES[index]], journeys[index])
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _play(artist_id: String, policy: Callable, watch: bool = true, gap: int = 1) -> Playthrough:
	return Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 42), artist_id, policy).run(watch, gap)


func _name(artist_id: String) -> String:
	return _content.catalog.artists[artist_id].name


func _share(value: int) -> String:
	return "暫時拒絕" if value == People.REFUSED else "%d%%" % value


func _summarise(lines: PackedStringArray, artist_id: String, journeys: Array[Playthrough]) -> void:
	lines.append_array(["## %s" % _name(artist_id), "", "|相處方式|準備期天數|有影響的回答|讀到的字數|評價|公司分成上限|得知的情報|最後的印象|", "|---|---|---|---|---|---|---|---|"])
	for index: int in ROUTES.size():
		var journey: Playthrough = journeys[index]
		lines.append("|%s|%d|%d|%d|%d|%s|%d|%s|" % [ROUTES[index], journey.session.state.prep_day, journey.effective_choices(), journey.characters(), journey.score(),
			_share(journey.session.share_ceiling(artist_id)), journey.session.state.candidates[artist_id].facts.size(), _content.story.impression_of(journey.session, artist_id)])
	var rng: SeededRng = SeededRng.new(1)
	var shares: Dictionary[int, int] = {}
	var scenes: Dictionary[String, int] = {}
	for route: int in RANDOM_ROUTES:
		var journey: Playthrough = _play(artist_id, Playthrough.at_random(rng), rng.roll(0, 1) == 1, rng.roll(1, 3))
		var share: int = journey.session.share_ceiling(artist_id)
		shares[share] = shares.get(share, 0) + 1
		for chapter: Playthrough.Chapter in journey.chapters:
			if _content.story.scenes[chapter.scene].is_daily or chapter.scene in ["mu_studio", "yuan_matinee"]:
				scenes[chapter.scene] = scenes.get(chapter.scene, 0) + 1
	shares.sort()
	lines.append_array(["", "隨意回答 %d 次的結果：%s。" % [RANDOM_ROUTES, "、".join(shares.keys().map(func(share: int) -> String: return "%s 占 %d%%" % [_share(share), roundi(100.0 * shares[share] / RANDOM_ROUTES)]))], "",
		"隨意回答時各段劇情的出現機率：%s。" % "、".join(scenes.keys().map(func(id: String) -> String: return "`%s` %d%%" % [id, roundi(100.0 * scenes[id] / RANDOM_ROUTES)])), ""])


func _transcript(lines: PackedStringArray, title: String, journey: Playthrough) -> void:
	var artist: Catalog.Artist = _content.catalog.artists[journey.artist_id]
	var values: Dictionary = {"age": artist.age, "sing": artist.abilities["sing"], "act": artist.abilities["act"], "rival": World.load_world().rival,
		"other": _name(journey.session.other_artist(journey.artist_id))}
	lines.append_array(["### %s" % title, ""])
	for chapter: Playthrough.Chapter in journey.chapters:
		# 平常的觀察沒有內容差異，不重複列出。
		if chapter.scene.ends_with("_observe_again"):
			continue
		lines.append_array(["**準備期第 %d 天　`%s`**" % [chapter.day, chapter.scene], ""])
		var picks: Array[String] = chapter.labels.duplicate()
		for index: int in chapter.lines.size():
			var step: Story.Step = chapter.lines[index]
			var speaker: String = {Story.NARRATOR: "", Story.PLAYER: "你：", Story.GUEST: step.guest_name + "："}.get(step.speaker, "%s：" % _name(journey.artist_id))
			var text: String = chapter.texts[index].format(values)
			lines.append_array([speaker + text if speaker else "*%s*" % text, ""])
			if not step.options.is_empty():
				lines.append_array(["> 你選擇：%s" % picks.pop_front(), ""])
