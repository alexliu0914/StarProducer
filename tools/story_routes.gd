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
		_list_shares(lines, artist_id, _summarise(lines, artist_id, journeys))
		_list_recovery(lines, artist_id)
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


## 回傳每一種分成上限第一次出現的路線。
func _summarise(lines: PackedStringArray, artist_id: String, journeys: Array[Playthrough]) -> Dictionary[int, Playthrough]:
	lines.append_array(["## %s" % _name(artist_id), "", "|相處方式|準備期天數|有影響的回答|讀到的字數|評價|公司分成上限|得知的情報|最後的印象|", "|---|---|---|---|---|---|---|---|"])
	for index: int in ROUTES.size():
		var journey: Playthrough = journeys[index]
		lines.append("|%s|%d|%d|%d|%d|%s|%d|%s|" % [ROUTES[index], journey.session.state.prep_day, journey.effective_choices(), journey.characters(), journey.score(),
			_share(journey.session.share_ceiling(artist_id)), journey.session.state.candidates[artist_id].facts.size(), _content.story.impression_of(journey.session, artist_id)])
	var rng: SeededRng = SeededRng.new(1)
	var shares: Dictionary[int, int] = {}
	var scenes: Dictionary[String, int] = {}
	var found: Dictionary[int, Playthrough] = {journeys[0].session.share_ceiling(artist_id): journeys[0]}
	for route: int in RANDOM_ROUTES:
		var journey: Playthrough = _play(artist_id, Playthrough.at_random(rng), rng.roll(0, 1) == 1, rng.roll(1, 3))
		var share: int = journey.session.share_ceiling(artist_id)
		shares[share] = shares.get(share, 0) + 1
		if not found.has(share):
			found[share] = journey
		for chapter: Playthrough.Chapter in journey.chapters:
			if _content.story.scenes[chapter.scene].is_daily or chapter.scene in ["mu_studio", "yuan_matinee"]:
				scenes[chapter.scene] = scenes.get(chapter.scene, 0) + 1
	shares.sort()
	lines.append_array(["", "隨意回答 %d 次的結果：%s。" % [RANDOM_ROUTES, "、".join(shares.keys().map(func(share: int) -> String: return "%s 占 %d%%" % [_share(share), roundi(100.0 * shares[share] / RANDOM_ROUTES)]))], "",
		"隨意回答時各段劇情的出現機率：%s。" % "、".join(scenes.keys().map(func(id: String) -> String: return "`%s` %d%%" % [id, roundi(100.0 * scenes[id] / RANDOM_ROUTES)])), ""])
	return found


## 八種分成上限各找出一條實際走得到的路線。
func _list_shares(lines: PackedStringArray, artist_id: String, found: Dictionary[int, Playthrough]) -> void:
	lines.append_array(["### %s：每一種分成上限的路線" % _name(artist_id), "", "|公司分成上限|評價|準備期天數|每一段的回答|", "|---|---|---|---|"])
	for share: int in range(25, 65, 5):
		if not found.has(share):
			lines.append("|%d%%|找不到|||" % share)
			continue
		var journey: Playthrough = found[share]
		var answers: Array[String] = []
		for chapter: Playthrough.Chapter in journey.chapters:
			if not chapter.labels.is_empty() and _content.story.scenes[chapter.scene].is_remembered:
				answers.append("第 %d 天 %s" % [chapter.day, " → ".join(chapter.labels)])
		lines.append("|%d%%|%d|%d|%s|" % [share, journey.score(), journey.session.state.prep_day, "<br>".join(answers)])
	lines.append("")


## 冒犯到底、評價不到 20 時會被拒絕。所有劇情都看完之後，每天拿出一次誠意仍然回得來。
func _list_recovery(lines: PackedStringArray, artist_id: String) -> void:
	var journey: Playthrough = _play(artist_id, Playthrough.by_score(-1))
	lines.append_array(["### %s：冒犯到底之後的修復" % _name(artist_id), "", "|時間|評價|公司分成上限|", "|---|---|---|"])
	lines.append("|所有劇情看完|%d|%s|" % [journey.score(), _share(journey.session.share_ceiling(artist_id))])
	for day: int in 10:
		if not journey.session.is_refused(artist_id):
			break
		journey.start_over(1)
		lines.append("|重新來過第 %d 天|%d|%s|" % [day + 1, journey.score(), _share(journey.session.share_ceiling(artist_id))])
	lines.append("")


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
