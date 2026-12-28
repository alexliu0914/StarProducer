extends TestCase
## 忠誠度：只在正式簽約成功時，依讓利的差距結算一次，之後由存檔保存。

const IDS: Array[String] = ["mu", "yuan"]
const OK: GameSession.Outcome = GameSession.Outcome.OK

var _content: ContentLoader = ContentLoader.load_all()
var _people: People = _content.catalog.people


## 評價最高、上限 85%，已談到 share，還沒簽約。
func _ready_to_sign(share: int, id: String = "mu") -> GameSession:
	var session: GameSession = GameSession.new_game(_content.catalog, 42)
	Scout.agree(session, id, 85)
	if share < 85:
		check_eq(session.propose(id, share, StateAccess.talks(session.state, id).moves.size()), OK, "讓利")
	return session


func _reload(session: GameSession) -> GameSession:
	return SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 0, ""))), _content.catalog).session


## 上限 85% 時每一種分成的結果，數字取自規格。
func test_every_concession_is_worth_its_bonus() -> void:
	var expected: Dictionary[int, int] = {85: 50, 80: 55, 75: 60, 70: 65, 65: 70, 60: 70, 55: 70, 50: 70}
	for id: String in IDS:
		for share: int in expected:
			var session: GameSession = _ready_to_sign(share, id)
			check_eq(session.share_ceiling(id), 85, "上限")
			check_eq([session.sign_artist(id, share), StateAccess.artist(session.state).loyalty], [OK, expected[share]], "%s 簽 %d%%" % [id, share])
	for gap: int in range(0, 40):
		@warning_ignore("integer_division")
		check_eq(LoyaltyRules.at_signing(_people, 85, 85 - gap), 50 + mini(gap / 5 * 5, 20), "差距 %d" % gap)
		check_eq(LoyaltyRules.at_signing(_people, 50, 50), 50, "沒有讓利")


## 接受對方一開始的報價，也算是讓利。
func test_accepting_the_opening_counts() -> void:
	for id: String in IDS:
		var session: GameSession = GameSession.new_game(_content.catalog, 42)
		Scout.qualify(session, id)
		for axis: String in People.AXES:
			StateAccess.relationship(session.state, id).start[axis] = 5 if axis == People.WARINESS else 95
		check_eq(Scout.deal(session, id), OK, "接受開價")
		check_eq(StateAccess.artist(session.state).loyalty, 50 + {"mu": 20, "yuan": 15}[id], "%s 開價低於上限 %d" % [id, 85 - StateAccess.artist(session.state).contract.company_share])


## 反覆調整、離開、讀檔、簽約失敗與重試，都只在成功的那一次結算。
func test_it_is_settled_exactly_once() -> void:
	var session: GameSession = _ready_to_sign(80)
	for share: int in [75, 70]:
		session.propose("mu", share, StateAccess.talks(session.state, "mu").moves.size())
	for attempt: int in 3:
		check_eq(session.sign_artist("mu", 85), GameSession.Outcome.INVALID_SHARE, "過期的分成不會簽約")
		session = _reload(session)
		check(StateAccess.artist(session.state) == null, "還沒簽約就沒有忠誠度")
	check_eq([session.sign_artist("mu", 70), StateAccess.artist(session.state).loyalty], [OK, 65], "只看最後的差距")
	for attempt: int in 3:
		check_eq(session.sign_artist("mu", 70), GameSession.Outcome.WRONG_PHASE, "不能再簽一次")
		session = _reload(session)
		check_eq(StateAccess.artist(session.state).loyalty, 65, "讀檔不會重新計算")
	for week: int in 2:
		session.set_slot(0, "shift")
		session.preview(session.state.plan)
		session.commit_week(session.state.plan)
		session.close_report()
	check_eq([StateAccess.artist(session.state).loyalty, StateAccess.artist(session.state.copy()).loyalty], [65, 65], "預覽、結算與複製都不改變")


## 忠誠度不影響評價與上限，評價之後改變也不影響忠誠度，因此不會互相循環。
func test_it_never_feeds_back_into_the_score() -> void:
	var session: GameSession = _ready_to_sign(65)
	var before: Array = [session.contract_score("mu"), session.share_ceiling("mu")]
	session.sign_artist("mu", 65)
	check_eq([session.contract_score("mu"), session.share_ceiling("mu")], before, "評價與上限不變")
	StateAccess.artist(session.state).loyalty = 0
	check_eq([session.contract_score("mu"), session.share_ceiling("mu")], before, "忠誠度再低也一樣")
	for axis: String in People.AXES:
		StateAccess.relationship(session.state, "mu").start[axis] = 50
	StateAccess.artist(session.state).loyalty = 70
	check_eq(StateAccess.artist(_reload(session).state).loyalty, 70, "關係改變不會重新結算")


## 存檔只接受 0 到 100 的整數。
func test_illegal_loyalty_is_refused() -> void:
	var session: GameSession = _ready_to_sign(80)
	session.sign_artist("mu", 80)
	for value: Variant in [-1, 101, 55.5, "55", null]:
		var body: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 0, "")))
		body["roster"][0]["loyalty"] = value
		check(SaveCodec.decode(body, _content.catalog).session == null, "忠誠度 %s" % value)
	var missing: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 0, "")))
	missing["roster"][0].erase("loyalty")
	check(SaveCodec.decode(missing, _content.catalog).session == null, "缺少忠誠度")


## 讓利較多時，簽約的台詞、平常的對話與印象都不同，而且不說出數字或上限。
func test_reactions_follow_the_loyalty() -> void:
	for id: String in IDS:
		var said: Dictionary[int, String] = {}
		for share: int in [85, 80, 70]:
			var session: GameSession = _ready_to_sign(share, id)
			session.sign_artist(id, share)
			var journey: Playthrough = Playthrough.new(_content.story, session, id, Playthrough.by_score(1))
			journey.play(Story.SIGNED)
			journey.play(Story.TALK)
			var loyal: Array[String] = []
			for chapter: Playthrough.Chapter in journey.chapters:
				for index: int in chapter.lines.size():
					if "_loyal" in chapter.lines[index].id:
						loyal.append(chapter.texts[index])
						for word: String in ["成", "%", "上限", "差", "忠誠"]:
							check(not chapter.texts[index].contains(word), "%s 不可說出數字：%s" % [id, chapter.texts[index]])
			said[share] = "".join(loyal) + _content.story.impression_of(session, id)
		check(said[85] != said[80] and said[80] != said[70] and said[85] != said[70], "%s 的反應有三種" % id)


func test_the_data_must_be_sane() -> void:
	var broken: Dictionary[String, Callable] = {
		"讓利越多反而越少": func(loyalty: Dictionary) -> void: loyalty["concessions"][0]["bonus"] = 1.0,
		"差距由小到大": func(loyalty: Dictionary) -> void: loyalty["concessions"].reverse(),
		"缺少沒有讓利的情況": func(loyalty: Dictionary) -> void: loyalty["concessions"].pop_back(),
		"超過 100": func(loyalty: Dictionary) -> void: loyalty["concessions"][0]["bonus"] = 51.0,
		"基準不合法": func(loyalty: Dictionary) -> void: loyalty["initial"] = 101.0,
	}
	for label: String in broken:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/people.json"))
		check_eq(PeopleValidator.validate(data, _content.catalog.artists.keys()), PackedStringArray(), "原本通過")
		broken[label].call(data["loyalty"])
		check(not PeopleValidator.validate(data, _content.catalog.artists.keys()).is_empty(), label)
