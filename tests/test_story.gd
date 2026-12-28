extends TestCase
## 劇情資料的檢查與播放。

var _content: ContentLoader = ContentLoader.load_all()
var _story: Story = Stories.classic()


func _data() -> Dictionary:
	return Stories.data()


func _session() -> GameSession:
	return GameSession.new_game(_content.catalog, 42)


func _with_condition(condition: Dictionary) -> Dictionary:
	var data: Dictionary = _data()
	data["scenes"][0]["when"] = [condition]
	return data


func _scene(data: Dictionary, id: String) -> Dictionary:
	return data["scenes"].filter(func(scene: Dictionary) -> bool: return scene["id"] == id)[0]


func _node(data: Dictionary, id: String) -> Dictionary:
	for scene: Dictionary in data["scenes"]:
		for node: Dictionary in scene["nodes"]:
			if node["id"] == id:
				return node
	return {}


func _act(record: Dictionary) -> void:
	record.get_or_add("effects", []).append({"type": "act", "artist": "mu", "approach": "listen"})


func test_released_story_is_valid() -> void:
	check_eq(_content.errors, PackedStringArray(), "正式劇情")
	check(_story != null and _story.scenes.size() >= 20, "場景數量")


## 每一項都從正式劇情改壞一處。
func test_rejects_illegal_story() -> void:
	var cases: Array[Array] = [
		["版本", func(d: Dictionary) -> void: d["version"] = 2, "version"],
		["場景 ID 重複", func(d: Dictionary) -> void: d["scenes"].append(d["scenes"][0].duplicate(true)), "場景 ID 重複"],
		["節點 ID 重複", func(d: Dictionary) -> void: d["scenes"][0]["nodes"][1]["id"] = d["scenes"][0]["nodes"][0]["id"], "節點 ID 重複"],
		["空場景", func(d: Dictionary) -> void: d["scenes"][0]["nodes"] = [], "nodes"],
		["未知新人", func(d: Dictionary) -> void: d["scenes"][0]["artist"] = "nobody", "不存在的新人"],
		["未知行動", func(d: Dictionary) -> void: d["scenes"][0]["action"] = "dance", "action"],
		["接續不存在的場景", func(d: Dictionary) -> void: d["scenes"][0]["next_scene"] = "nowhere", "next_scene"],
		["場景互相接續", func(d: Dictionary) -> void: d["scenes"][0]["next_scene"] = d["scenes"][0]["id"], "循環"],
		["少了一種行動", func(d: Dictionary) -> void: d["scenes"] = d["scenes"].filter(func(s: Dictionary) -> bool: return s["action"] != "invite"), "invite"],
		["未知說話者", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["speaker"] = "yuan", "speaker"],
		["未知表情", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["expression"] = "crying", "expression"],
		["空白台詞", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["text"] = " ", "text"],
		["未知代換文字", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["text"] = "{cap_sing}", "代換文字"],
		["未知欄位", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["script"] = "OS.execute()", "未知欄位 script"],
		["往回跳", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["next"] = "mu_talk_ask", "後面的節點"],
		["跳到其他場景", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["next"] = "yuan_talk_age", "後面的節點"],
		["同時有 next 與 exit", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["exit"] = "profile", "擇一"],
		["未知 exit", func(d: Dictionary) -> void: _node(d, "mu_review_thanks")["exit"] = "shop", "exit"],
		["選項節點設定 exit", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["exit"] = "contract", "寫在選項上"],
		["選項使用代換文字", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][0]["label"] = "去{rival}", "代換文字"],
		["整個場景都有條件", func(d: Dictionary) -> void: _node(d, "mu_observe_kid")["once"] = true, "沒有任何台詞"],
		["重複觀察沒有場景", func(d: Dictionary) -> void: d["scenes"] = d["scenes"].filter(func(s: Dictionary) -> bool: return s["id"] != "mu_observe_again"), "需要一個沒有條件"],
		["平常的觀察限每天一次", func(d: Dictionary) -> void: _scene(d, "mu_observe_again")["daily"] = true, "需要一個沒有條件"],
		["試演限每天一次", func(d: Dictionary) -> void: _scene(d, "mu_audition")["daily"] = true, "mu 的 audition 需要一個只要能進行就會成立的場景"],
		["簽約邀請多了條件", func(d: Dictionary) -> void: _scene(d, "mu_invite")["when"].append({"type": "fact", "artist": "mu", "fact": "cafe_job"}), "mu 的 invite 需要一個"],
		["接續的場景不可有條件", func(d: Dictionary) -> void: _scene(d, "mu_review")["when"] = [{"type": "signed", "artist": "mu"}], "不可設定 when"],
		["提到日期卻沒確認讀過", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["text"] = "{ago:mu_meet_name}", "確認讀過"],
		["客串角色沒有名字", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["speaker"] = "guest", "必須有 name"],
		["新人另有名字", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["name"] = "路人", "不可有"],
		["不在場標示型別", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["offstage"] = "yes", "offstage"],
		["沒有拒絕簽約的場景", func(d: Dictionary) -> void: d["scenes"] = d["scenes"].filter(func(s: Dictionary) -> bool: return s["id"] != "mu_refuse"), "mu 沒有 refuse"],
		["誠意寫在節點上", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["effects"] = [{"type": "start_over", "artist": "mu"}], "start_over 只能放在"],
		["誠意寫在只有一次的選擇", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][0]["effects"] = [{"type": "start_over", "artist": "mu"}, {"type": "act", "artist": "mu", "approach": "listen"}], "start_over 只能放在"],
		["印象洩漏數值", func(d: Dictionary) -> void: d["impressions"] = [{"artist": "mu", "text": "x", "when": [{"type": "relation", "artist": "mu", "axis": "trust", "at_least": 9}]}], "洩漏"],
		["條件多出選項", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "signed", "artist": "mu", "option": "x"}], "未知欄位 option"],
		["只有一個選項", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"].pop_back(), "choices"],
		["選項 ID 重複", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][1]["id"] = "own_song", "不重複"],
		["選項沒有文字", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][1].erase("label"), "label"],
		["未知條件", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "eval", "code": "true"}], "不支援的類型"],
		["條件指向不存在的節點", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "read", "node": "nowhere"}], "不存在的節點"],
		["條件指向不存在的選項", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "chose", "node": "mu_talk_ask", "option": "x"}], "不存在的選項"],
		["條件缺欄位", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "mark", "artist": "mu"}], "缺少必要欄位"],
		["未知標記", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "mark", "artist": "mu", "mark": "married"}], "不存在的標記"],
		["未知效果", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["effects"] = [{"type": "add_cash", "value": 9999}], "不支援的類型"],
		["未知做法", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["effects"] = [{"type": "act", "artist": "mu", "approach": "dance"}], "不存在的做法 dance"],
		["未知情報", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["effects"] = [{"type": "learn", "artist": "mu", "fact": "saved_show"}], "不存在的情報 saved_show"],
		["未知關係數值", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "relation", "artist": "mu", "axis": "love", "at_least": 1}], "不存在的關係數值"],
		["門檻超出範圍", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "relation", "artist": "mu", "axis": "trust", "at_least": 101}], "at_least"],
		["門檻不是數字", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "visits", "artist": "mu", "at_least": "2"}], "at_least"],
		["順序指向未知做法", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "order", "artist": "mu", "first": "listen", "then": "dance"}], "不存在的做法 dance"],
		["節點與選項都有 act", func(d: Dictionary) -> void: _act(_node(d, "mu_talk_ask")); _act(_node(d, "mu_talk_ask")["choices"][0]), "只能有一次 act"],
		["同一個選項有兩次 act", func(d: Dictionary) -> void: _act(_node(d, "mu_talk_ask")["choices"][0]); _act(_node(d, "mu_talk_ask")["choices"][0]), "只能有一次 act"],
		["沒承諾過就違反承諾", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["effects"] = [{"type": "act", "artist": "mu", "approach": "break_promise"}], "必須以 did 確認承諾過"],
		["選項違反沒有過的承諾", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][0]["effects"] = [{"type": "act", "artist": "mu", "approach": "break_promise"}], "必須以 did 確認承諾過"],
		["記憶場景以可重選的選擇為條件", func(d: Dictionary) -> void: _node(d, "mu_dream_wish")["effects"].append({"type": "learn", "artist": "mu", "fact": "own_name"}); _node(d, "mu_dream_keep")["when"] = [{"type": "chose", "node": "mu_talk_ask", "option": "crowd"}], "可重選的 mu_talk_ask"],
		["記憶場景有可以反悔的簽約", func(d: Dictionary) -> void: _act(_node(d, "mu_invite_wait")), "可以反悔的問題請放在接續的一般場景"],
		["記憶場景有一條路線拿不到標記", func(d: Dictionary) -> void: _act(_node(d, "mu_dream_ask")["choices"][0]); _node(d, "mu_dream_ask")["choices"][1]["next"] = "end", "exit 與 mark 必須相同"],
		["記憶場景的標記有條件", func(d: Dictionary) -> void: _act(_node(d, "mu_dream_ask")["choices"][0]); _node(d, "mu_dream_wish")["when"] = [{"type": "setback", "artist": "mu"}], "exit 與 mark 必須相同"],
		["有選項卻只顯示一次", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["once"] = true, "不可設定 once"],
		["代換文字指向不存在的節點", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["text"] = "{ago:nowhere}", "ago:nowhere"],
		["日期條件指向不存在的節點", func(d: Dictionary) -> void: d["scenes"][0]["when"] = [{"type": "passed", "node": "nowhere", "at_least": 1}], "不存在的節點"],
		["不存在的地點", func(d: Dictionary) -> void: d["scenes"][0]["place"] = "moon", "不存在的地點 moon"],
		["每日標示型別", func(d: Dictionary) -> void: d["scenes"][0]["daily"] = "yes", "daily"],
		["選項全都有條件", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][0]["when"] = [{"type": "signed", "artist": "mu"}], "兩個沒有條件的選項"],
		["選項條件有誤", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"][0]["when"] = [{"type": "eval"}], "不支援的類型"],
		["印象沒有文字", func(d: Dictionary) -> void: d["impressions"] = [{"artist": "mu"}], "impressions"],
		["印象條件有誤", func(d: Dictionary) -> void: d["impressions"] = [{"artist": "mu", "text": "x", "when": [{"type": "read", "node": "nowhere"}]}], "不存在的節點"],
		["選項太多", func(d: Dictionary) -> void: _node(d, "mu_talk_ask")["choices"] = range(5).map(func(i: int) -> Dictionary: return {"id": "o%d" % i, "label": "x"}), "choices"],
		["不存在的談判步驟", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["when"] = [{"type": "last_move", "artist": "mu", "move": "shout"}], "不存在的談判步驟 shout"],
		["不存在的談判狀態", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["when"] = [{"type": "talks", "artist": "mu", "state": "rich"}], "不存在的談判狀態 rich"],
		["還沒談就提到分成", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["text"] = "公司{offer}", "不可使用 {offer}"],
		["沒有提案就引用", func(d: Dictionary) -> void: _node(d, "mu_terms_line")["text"] = "你說{asked}", "不可使用 {asked}"],
		["回應後沒有回到談判桌", func(d: Dictionary) -> void: _node(d, "mu_reply_held_line").erase("exit"), "回到談判桌"],
		["問顧慮後離開談判", func(d: Dictionary) -> void: _node(d, "mu_concern_line")["exit"] = "office", "回到談判桌"],
		["破裂後還回到談判桌", func(d: Dictionary) -> void: _node(d, "mu_reply_broke_line")["exit"] = "table", "破裂後不可"],
		["平常的對話直接上談判桌", func(d: Dictionary) -> void: _node(d, "mu_talk_own").erase("next"); _node(d, "mu_talk_own")["exit"] = "table", "不可直接前往談判桌"],
		["少一種回應", func(d: Dictionary) -> void: _scene(d, "mu_reply_strained")["when"].append({"type": "signed", "artist": "mu"}), "沒有回應「strained」"],
		["開價有條件", func(d: Dictionary) -> void: _scene(d, "yuan_terms")["when"] = [{"type": "signed", "artist": "yuan"}], "yuan 的 terms"],
		["沒有談判桌上的說法", func(d: Dictionary) -> void: d["stances"].pop_back(), "yuan 的 stances"],
		["印象透露談到的分成", func(d: Dictionary) -> void: d["impressions"] = [{"artist": "mu", "text": "x", "when": [{"type": "offer", "artist": "mu", "at_least": 50}]}], "洩漏"],
		["揭露不存在的能力", func(d: Dictionary) -> void: _node(d, "mu_talk_own")["effects"] = [{"type": "reveal", "artist": "mu", "ability": "cap_sing"}], "不存在的能力"],
	]
	for sample: Array in cases:
		var data: Dictionary = _data()
		(sample[1] as Callable).call(data)
		var errors: String = "；".join(StoryValidator.validate(data, _content.catalog))
		check(errors.contains(sample[2]), "%s：應提到「%s」，實際「%s」" % [sample[0], sample[2], errors.left(200)])


func test_wrong_types_are_reported_without_crashing() -> void:
	for content: Variant in [null, [], {}, {"scenes": 1}, _with_condition({"type": 1}), _with_condition({"type": []}), _with_condition({}), {"version": 1, "scenes": [1]}, {"version": 1, "scenes": [{"id": "a", "nodes": [1]}]},
			{"version": 1, "scenes": [{"id": "a", "artist": [], "action": 1, "when": 1, "next_scene": [], "nodes": [
				{"id": "b", "speaker": 1, "expression": [], "text": 1, "when": [1], "effects": {}, "once": 1, "next": 1, "exit": 1, "choices": [{"id": "c"}, {"id": "d", "next": []}]}]}]}]:
		check(not StoryValidator.validate(content, _content.catalog).is_empty(), "應被拒絕：%s" % str(content).left(80))


## 走完每位新人所有選項組合，確認每條路都會結束，而且每個節點都有機會出現。
func test_every_route_ends_and_every_line_is_reachable() -> void:
	var seen: Dictionary[String, bool] = {}
	for id: String in _content.catalog.artists:
		for talk: int in 2:
			for dream: int in 2:
				for audition: int in 2:
					var session: GameSession = _session()
					var other: String = session.other_artist(id)
					var log: Array[String] = Scout.play(_story, session, id, Story.MEET)
					log += Scout.play(_story, session, id, Story.OBSERVE) + Scout.play(_story, session, id, Story.OBSERVE)
					log += Scout.play(_story, session, id, Story.TALK, _picks(["%s_talk_ask" % id, "%s_dream_ask" % id], [talk, dream]))
					log += Scout.play(_story, session, id, Story.TALK)
					log += Scout.play(_story, session, id, Story.AUDITION, _picks(["%s_audition_ask" % id], [audition]))
					log += Scout.play(_story, session, id, Story.TALK)
					log += Scout.play(_story, session, id, Story.INVITE, ["later"])
					log += Scout.play(_story, session, id, Story.TALK)
					log += Scout.play(_story, session, id, Story.INVITE, ["contract"])
					if audition == 0:
						Scout.audition(_story, session, other)
					log += _talk_lines(session, id)
					check_eq(Scout.deal(session, id), GameSession.Outcome.OK, "簽約")
					log += Scout.play(_story, session, id, Story.REFUSE) + Scout.play(_story, session, id, Story.SIGNED) + Scout.play(_story, session, id, Story.TALK)
					log += Scout.play(_story, session, other, Story.TALK) + Scout.play(_story, session, other, Story.TALK)
					for node: String in log:
						seen[node] = true
	var missing: Array[String] = []
	for scene: Story.Scene in _story.scenes.values():
		for step: Story.Step in scene.steps:
			if not seen.has(step.id):
				missing.append(step.id)
	check_eq(missing, [] as Array[String], "永遠不會出現的節點")


## 談判中的每一種說法。只看台詞，因此直接指定回應的種類。
func _talk_lines(session: GameSession, id: String) -> Array[String]:
	var talking: GameSession = GameSession.new(session.catalog, session.state.copy(), null)
	talking.open_talks(id)
	var log: Array[String] = []
	for action: String in [Story.TERMS, Story.CONCERN, Story.DIRECTION, Story.PAUSE, Story.END_TALKS]:
		log += Scout.play(_story, talking, id, action)
	for kind: ContractTalks.Kind in ContractTalks.REPLIES:
		StateAccess.talks(talking.state, id).moves.append(ContractTalks.Move.new(1, kind, 40, 45))
		log += Scout.play(_story, talking, id, Story.REPLY)
	return log


func _picks(nodes: Array, indexes: Array) -> Array[String]:
	var result: Array[String] = []
	for index: int in nodes.size():
		for scene: Story.Scene in _story.scenes.values():
			for step: Story.Step in scene.steps:
				if step.id == nodes[index]:
					result.append(step.options[indexes[index]].id)
	return result


## 每位新人至少有兩處選擇會改變之後的台詞。
func test_choices_change_later_lines() -> void:
	for id: String in _content.catalog.artists:
		var changed: int = 0
		for question: String in ["%s_talk_ask" % id, "%s_dream_ask" % id, "%s_audition_ask" % id]:
			var later: Array[Array] = []
			for pick: int in 2:
				var session: GameSession = _session()
				var picked: Callable = func(node: String) -> Array[String]:
					return _picks(["%s_%s" % [id, node]], [pick if question == "%s_%s" % [id, node] else 0])
				Scout.play(_story, session, id, Story.MEET)
				Scout.play(_story, session, id, Story.TALK, picked.call("talk_ask") + picked.call("dream_ask"))
				var lines: Array[String] = Scout.play(_story, session, id, Story.TALK)
				lines.append_array(Scout.play(_story, session, id, Story.AUDITION, picked.call("audition_ask")).filter(
					func(node: String) -> bool: return node.contains("review")))
				Scout.deal(session, id)
				lines.append_array(Scout.play(_story, session, id, Story.SIGNED))
				later.append(lines)
			changed += int(later[0] != later[1])
		check(changed >= 2, "%s 有 %d 處選擇影響後續" % [id, changed])


func test_skipping_records_the_same_progress_as_reading() -> void:
	var read: GameSession = _session()
	var skipped: GameSession = _session()
	for action: String in [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]:
		Scout.play(_story, read, "yuan", action)
		var player: StoryPlayer = StoryPlayer.new(_story, skipped, _story.scene_for(skipped, "yuan", action))
		while player.step:
			player.skip()
			if player.is_waiting_for_choice():
				player.choose(player.step.options[0].id)
	check_eq(skipped.state.story.read, read.state.story.read, "已讀節點")
	check_eq(skipped.state.story.choices, read.state.story.choices, "選擇")
	check_eq(StateAccess.knowledge(skipped.state, "yuan").marks, StateAccess.knowledge(read.state, "yuan").marks, "標記")
	check_eq(StateAccess.knowledge(skipped.state, "yuan").revealed, StateAccess.knowledge(read.state, "yuan").revealed, "揭露的能力")


func test_skipping_never_answers_for_the_player() -> void:
	var session: GameSession = _session()
	Scout.play(_story, session, "mu", Story.MEET)
	var player: StoryPlayer = StoryPlayer.new(_story, session, _story.scene_for(session, "mu", Story.TALK))
	player.skip()
	check_eq(player.step.id, "mu_talk_ask", "停在選項")
	player.advance()
	player.skip()
	player.choose("no_such_option")
	check_eq(player.step.id, "mu_talk_ask", "沒有選擇就不前進")
	check(session.state.story.choices.is_empty(), "沒有替玩家做決定")


## 中途離開時，已讀的部分保留，還沒讀到的狀態不會提前生效。
func test_leaving_midway_can_be_resumed() -> void:
	var session: GameSession = _session()
	Scout.play(_story, session, "mu", Story.MEET)
	var player: StoryPlayer = StoryPlayer.new(_story, session, _story.scene_for(session, "mu", Story.TALK))
	player.skip()
	player.choose("crowd")
	player.skip()
	check_eq(player.step.id, "mu_dream_ask", "接續到夢想")
	check(not session.knows("mu", StateAccess.TALKED), "還沒聊完")
	check_eq(_story.scene_for(session, "mu", Story.TALK).id, "mu_dream", "下次從夢想繼續，不必重聽開頭")
	Scout.play(_story, session, "mu", Story.TALK)
	check(session.knows("mu", StateAccess.TALKED), "聊完")
	check_eq(_story.scene_for(session, "mu", Story.TALK).id, "mu_revisit", "之後為再次拜訪")


func test_once_nodes_appear_a_single_time() -> void:
	var data: Dictionary = _data()
	_node(data, "mu_observe_kid")["once"] = true
	for scene: Dictionary in data["scenes"]:
		if scene["id"] == "mu_observe_again":
			scene["nodes"].append({"id": "extra", "speaker": "narrator", "expression": "neutral", "text": "第二句"})
	check_eq(StoryValidator.validate(data, _content.catalog), PackedStringArray(), "資料合法")
	var story: Story = Story.from_data(data)
	var session: GameSession = _session()
	Scout.play(story, session, "mu", Story.MEET)
	Scout.play(story, session, "mu", Story.OBSERVE)
	check_eq(Scout.play(story, session, "mu", Story.OBSERVE), ["mu_observe_kid", "extra"] as Array[String], "第一次")
	check_eq(Scout.play(story, session, "mu", Story.OBSERVE), ["extra"] as Array[String], "第二次略過")


## 已簽約或加入對手後，任何行動都不會再出現初次相遇，且各有專屬台詞。
func test_people_talk_according_to_their_new_role() -> void:
	for id: String in _content.catalog.artists:
		var session: GameSession = _session()
		var other: String = session.other_artist(id)
		Scout.audition(_story, session, id)
		Scout.deal(session, id)
		check_eq(_story.scene_for(session, id, Story.TALK).id, "%s_partner" % id, "旗下藝人")
		check_eq(_story.scene_for(session, other, Story.TALK).id, "%s_rival_first" % other, "從未見過面的對手先自我介紹")
		Scout.play(_story, session, other, Story.TALK)
		check_eq(_story.scene_for(session, other, Story.TALK).id, "%s_rival" % other, "之後為認識的對手")
		check(_story.scene_for(session, other, Story.AUDITION) == null, "不能再請對手試演")


## 只看第一次邀請的驚訝。看過合約或說要考慮，之後都算回頭。
func test_a_second_invitation_is_not_a_surprise() -> void:
	for id: String in _content.catalog.artists:
		for answer: String in ["contract", "later"]:
			var session: GameSession = _session()
			Scout.audition(_story, session, id)
			check("%s_invite_first" % id in Scout.play(_story, session, id, Story.INVITE, ["later"]), "第一次")
			Scout.play(_story, session, id, Story.INVITE, [answer])
			var again: Array[String] = Scout.play(_story, session, id, Story.INVITE)
			check("%s_invite_back" % id in again and not "%s_invite_first" % id in again, "%s：回答 %s 後再次邀請" % [id, answer])


## 潛力只給線索。上限數值不可出現在任何文字。
func test_texts_never_leak_numbers_or_caps() -> void:
	var texts: String = FileAccess.get_file_as_string(ContentLoader.STORY_PATH) + FileAccess.get_file_as_string(World.PATH)
	for session: GameSession in [GameSession.new_game(_content.catalog, 42), Baseline.new_game(_content.catalog)]:
		for id: String in StateAccess.people(session.state):
			for value: int in StateAccess.potential(session.state, id).start.values() + StateAccess.potential(session.state, id).caps.values():
				check(RegEx.create_from_string("(?<!\\d)%d(?!\\d)" % value).search(texts) == null, "文字寫死了 %d" % value)


## 不影響關係的選擇可以改變主意，例如考慮過後再談簽約。
func test_ordinary_choices_can_be_made_again() -> void:
	var session: GameSession = _session()
	Scout.audition(_story, session, "mu")
	Scout.play(_story, session, "mu", Story.INVITE, ["later"])
	var player: StoryPlayer = StoryPlayer.new(_story, session, _story.scene_for(session, "mu", Story.INVITE))
	player.skip()
	check(player.is_waiting_for_choice(), "再次邀請時重新詢問")
	player.choose("contract")
	check_eq([player.exit, session.state.story.choices["mu_invite_ask"]], ["contract", "contract"], "可以改成簽約")


## 節點或選項上的 act 或 learn，任何一個都會讓整個場景只發生一次。
func test_any_memory_effect_makes_the_scene_remembered() -> void:
	check(_story.scenes.values().all(func(scene: Story.Scene) -> bool: return not scene.is_remembered), "目前的劇情都可以重選")
	for effect: Dictionary in [{"type": "learn", "artist": "mu", "fact": "cafe_job"}, {"type": "act", "artist": "mu", "approach": "listen"}]:
		for on_choice: bool in [false, true]:
			var data: Dictionary = _data()
			var ask: Dictionary = _node(data, "mu_talk_ask")
			(ask["choices"][0] if on_choice else _node(data, "mu_talk_age"))["effects"] = [effect]
			var scene: Story.Scene = Story.from_data(data).scenes["mu_talk"]
			check(scene.is_remembered and scene.steps.all(func(step: Story.Step) -> bool: return step.is_final), "%s，寫在選項上：%s" % [effect["type"], on_choice])


## 想讓提案影響關係、簽約又能反悔時，把提案寫成會留下記憶的場景，再接續一般場景。
func test_a_remembered_pitch_can_lead_into_a_contract_question() -> void:
	var data: Dictionary = _data()
	for index: int in data["scenes"].size():
		var scene: Dictionary = data["scenes"][index]
		if scene["id"] == "mu_invite":
			var pitch: Dictionary = {"id": "mu_pitch", "speaker": "mu", "expression": "neutral", "text": "……你先說說看。", "effects": [{"type": "act", "artist": "mu", "approach": "clear_plan"}]}
			data["scenes"].insert(index, {"id": "mu_offer", "artist": "mu", "action": "invite", "when": scene["when"], "next_scene": "mu_invite", "nodes": [pitch]})
			scene["action"] = "chained"
			scene.erase("when")
			break
	check_eq(StoryValidator.validate(data, _content.catalog), PackedStringArray(), "拆成兩個場景可以載入")
	var story: Story = Story.from_data(data)
	var session: GameSession = _session()
	Scout.audition(story, session, "mu")
	Scout.play(story, session, "mu", Story.INVITE, ["later"])
	var player: StoryPlayer = StoryPlayer.new(story, session, story.scene_for(session, "mu", Story.INVITE))
	player.skip()
	player.choose("contract")
	check_eq(player.exit, "contract", "考慮過後仍可簽約")
	check_eq(StateAccess.relationship(session.state, "mu").events.size(), 1, "提案只算一次")
