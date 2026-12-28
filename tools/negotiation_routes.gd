extends SceneTree
## 以正式規則與正式劇本談合約，列出八種分成的實際成交路線、忠誠度、談到 85% 的四種回答，以及高、中、低三種關係的完整對話。
## 用法：godot --headless --script res://tools/negotiation_routes.gd -- 輸出.md

const SHARES: Array[int] = [50, 55, 60, 65, 70, 75, 80, 85]

var _content: ContentLoader = ContentLoader.load_all()
var _rival: String = World.load_world().rival


func _initialize() -> void:
	var lines: PackedStringArray = ["# 合約談判的實際路線", "",
		"由 `tools/negotiation_routes.gd` 以正式規則與正式劇本產生，請修改劇本或規則而不是這份文件。",
		"評價與上限只給審稿者看，遊戲內不會顯示。", ""]
	for artist_id: String in _content.catalog.artists:
		lines.append_array(["## %s" % _name(artist_id), ""])
		_list_deals(lines, artist_id)
		_list_loyalty(lines, artist_id)
		_list_talks(lines, artist_id)
		_list_answers(lines, artist_id)
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _name(artist_id: String) -> String:
	return _content.catalog.artists[artist_id].name


## 每一種分成都真的簽約，再以打工一次與排滿一週驗證收入。
func _list_deals(lines: PackedStringArray, artist_id: String) -> void:
	lines.append_array(["### 八種分成的成交與收入", "", "|簽約分成|簽約時評價|開價|談判經過|打工 5,000 元：公司／藝人|排滿 6 次工作後的現金|忠誠度|", "|---|---|---|---|---|---|---|"])
	var deals: Dictionary[int, Playthrough] = Playthrough.deals(_content.story, _content.catalog, artist_id)
	for share: int in SHARES:
		if not deals.has(share):
			lines.append("|%d%%|找不到||||||" % share)
			continue
		var session: GameSession = deals[share].session
		var talks: ContractTalks = deals[share].talks()
		var score: int = session.contract_score(artist_id)
		for slot: int in [0, 3, 6, 9, 12, 15]:
			session.set_slot(slot, "shift")
		session.commit_week(session.state.plan)
		var entry: LedgerEntry = session.state.ledger[1][0]
		lines.append("|%d%%|%d|%d%%|%s|%d／%d|%d|%d|" % [StateAccess.artist(session.state).contract.company_share, score, talks.opening(), _steps(talks), entry.income, entry.artist_income, StateAccess.cash(session.state), StateAccess.artist(session.state).loyalty])
	lines.append("")


func _steps(talks: ContractTalks) -> String:
	var steps: Array[String] = []
	for move: ContractTalks.Move in talks.this_round():
		if move.kind in ContractTalks.REPLIES:
			steps.append("要求 %d%% → %s %d%%" % [move.asked, {ContractTalks.Kind.ACCEPTED: "同意", ContractTalks.Kind.ASKED_WHY: "先問原因", ContractTalks.Kind.COUNTERED: "折衷", ContractTalks.Kind.HELD: "維持", ContractTalks.Kind.STRAINED: "不高興，維持", ContractTalks.Kind.BROKE: "破裂，保留", ContractTalks.Kind.CONCEDED: "讓利到"}[move.kind], move.offer])
	return "接受開價" if steps.is_empty() else "<br>".join(steps)


## 關係最好的同一條路線，談到上限後讓利到不同的分成，或直接接受開價。
func _list_loyalty(lines: PackedStringArray, artist_id: String) -> void:
	lines.append_array(["### 讓利與忠誠度", "", "同一條路線，簽約當下的上限為 85%。", "", "|簽約分成|讓利|忠誠度|簽約時的說法|", "|---|---|---|---|"])
	for share: int in [0, 85, 80, 75, 70, 65, 60]:
		var journey: Playthrough = _meet(artist_id, Playthrough.by_score(1))
		journey.sit_down()
		if share > 0:
			journey.play(Story.DIRECTION)
			journey.bargain()
			if share < journey.talks().offer():
				journey.propose(share)
		var gap: int = journey.session.share_ceiling(artist_id) - journey.talks().offer()
		journey.sign()
		var said: PackedStringArray = []
		var signing: Playthrough.Chapter = journey.chapters[-1]
		for index: int in signing.lines.size():
			if "_loyal" in signing.lines[index].id:
				said.append(signing.texts[index])
		lines.append("|%s|%d|%d|%s|" % ["直接接受開價 %d%%" % journey.talks().offer() if share == 0 else "%d%%" % share, gap, StateAccess.artist(journey.session.state).loyalty, "".join(said) if said else "—"])
	lines.append("")


## 談到 85% 時的四種回答，各自的完整對話。
func _list_answers(lines: PackedStringArray, artist_id: String) -> void:
	for pick: int in 4:
		var journey: Playthrough = _meet(artist_id, Playthrough.by_score(1))
		journey.sit_down()
		journey.play(Story.DIRECTION)
		journey.propose(journey.talks().offer() + 5)
		journey.chapters.clear()
		journey.policy = func(_journey: Playthrough, options: Array[Story.Option]) -> Story.Option: return options[pick]
		journey.propose(85)
		journey.chapters.assign(journey.chapters.filter(func(chapter: Playthrough.Chapter) -> bool: return chapter.scene.ends_with("_yes_top")))
		lines.append_array(["### 談到 85%%：第 %d 種回答" % (pick + 1), "", "之後談判桌上的條件：公司 %d%%。態度：「%s」" % [journey.talks().offer(), SpokenText.fill(_content.story.stance_of(journey.session, artist_id), journey.session, artist_id)], ""])
		lines.append_array(journey.transcript(_rival))


## 三種關係各談一次，只列出談合約的部分。
func _list_talks(lines: PackedStringArray, artist_id: String) -> void:
	var high: Playthrough = _meet(artist_id, Playthrough.by_score(1))
	high.sit_down()
	_ask(high, [Story.CONCERN, Story.CONCERN, Story.DIRECTION])
	high.propose(high.talks().offer() + 5)
	high.propose(high.session.share_ceiling(artist_id))
	high.sign()
	_transcript(lines, "關係很好：問過顧慮、說明規劃，逐步提高後成交", high)
	var middle: Playthrough = _meet(artist_id, Playthrough.in_the_middle())
	middle.sit_down()
	_ask(middle, [Story.CONCERN])
	middle.propose(mini(middle.session.share_ceiling(artist_id) + 5, 85))
	middle.propose(middle.talks().offer() + 5)
	middle.play(Story.PAUSE)
	middle.session.end_day()
	middle.play(Story.INVITE)
	middle.sit_down()
	middle.sign()
	_transcript(lines, "關係普通：試著提高、被折衷，暫緩一天後成交", middle)
	var low: Playthrough = _meet(artist_id, Playthrough.by_score(-1))
	low.start_over()
	low.policy = func(_journey: Playthrough, options: Array[Story.Option]) -> Story.Option: return options[0]
	low.chapters.clear()
	low.play(Story.INVITE)
	low.sit_down()
	for again: int in 3:
		low.propose(85)
	low.session.end_day()
	low.play(Story.INVITE)
	low.sit_down()
	low.sign()
	_transcript(lines, "關係很差：一再要求 85% 而談判破裂，隔天重新接觸，以最低的分成成交", low)


## 相處到沒有新內容，只保留之後的對話。
func _meet(artist_id: String, policy: Callable) -> Playthrough:
	var journey: Playthrough = Playthrough.new(_content.story, GameSession.new_game(_content.catalog, 42), artist_id, policy).run()
	journey.chapters.clear()
	return journey


func _ask(journey: Playthrough, topics: Array[String]) -> void:
	for topic: String in topics:
		journey.play(topic)


func _transcript(lines: PackedStringArray, title: String, journey: Playthrough) -> void:
	lines.append_array(["### %s" % title, "", "簽約前評價 %d，談成公司 %d%%。經過：%s。" % [journey.score(), journey.talks().offer(), _steps(journey.talks()).replace("<br>", "，")], ""])
	lines.append_array(journey.transcript(_rival))
