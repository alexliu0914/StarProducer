extends SaveTestCase
## 外部取得的劇情與合約條款都是深層副本，選擇只依正式劇情執行。規格見 docs/P1.4-PLAN.md 的「開始前必須完成」。

const ASK: String = "mu_first_ask"
const LATER_ASK: String = "mu_first_song_ask"

var _content: ContentLoader = ContentLoader.load_all()
var _published: int = 0


## 走到相遇的第一個問題。
func _at_the_question(story: Story = _content.story, content: Catalog = _content.catalog) -> Array:
	var session: GameSession = GameSession.new_game(content, 42)
	session.explored.connect(func() -> void: _published += 1)
	var player: StoryPlayer = Stories.play(story, session, "mu_first")
	player.skip()
	check_eq([player.step.id, player.is_waiting_for_choice()], [ASK, true], "停在第一個問題")
	return [session, player]


func _official_nodes(data: Dictionary, scene_id: String) -> Array:
	return data["scenes"].filter(func(scene: Dictionary) -> bool: return scene["id"] == scene_id)[0]["nodes"]


## 正式劇情，但是第一個問題的第二個選項有條件。
func _story_with_a_condition(expected: bool) -> Story:
	var data: Dictionary = Stories.data(ContentLoader.STORY_PATH)
	for node: Dictionary in _official_nodes(data, "mu_first"):
		if node["id"] == ASK:
			node["choices"][1]["when"] = [{"type": "fact", "artist": "mu", "fact": "cafe_job", "is": expected}]
	return Story.from_data(data)


## 指令必須被拒絕，而且狀態與存檔內容完全不變，也不觸發自動存檔。
func _refused(session: GameSession, command: Callable, label: String) -> void:
	var before: Dictionary = dump_session(session)
	var published: int = _published
	check(not command.call(), "%s：應拒絕" % label)
	check(dump_session(session) == before, "%s：狀態不變" % label)
	check_eq(_published, published, "%s：不觸發自動存檔" % label)


# ---- 副本的內容

func _script_fields(object: Object) -> Array:
	return object.get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE)


## 把每個欄位都填成與預設不同的內容，複製時漏掉任何一個都會被發現。新增欄位會自動納入。
func _fill(object: Object) -> Object:
	for field: Dictionary in _script_fields(object):
		var value: Variant = object.get(field["name"])
		match typeof(value):
			TYPE_BOOL:
				object.set(field["name"], not value)
			TYPE_INT:
				object.set(field["name"], 3)
			TYPE_STRING:
				object.set(field["name"], "填入 %s" % field["name"])
			TYPE_ARRAY:
				var list: Array = value
				list.append(_fill((list.get_typed_script() as GDScript).new()) if list.get_typed_script() else 3)
			TYPE_DICTIONARY:
				var table: Dictionary = value
				table["mu"] = _fill((table.get_typed_value_script() as GDScript).new())
			_:
				check(false, "沒有處理的欄位 %s" % field["name"])
	return object


## 兩份內容共用的任何可變部分。
func _shared(first: Variant, second: Variant, path: String = "") -> Array[String]:
	var found: Array[String] = []
	if typeof(first) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY] and is_same(first, second):
		found.append(path)
	elif first is Object and second is Object:
		for field: Dictionary in _script_fields(first):
			found += _shared(first.get(field["name"]), second.get(field["name"]), "%s.%s" % [path, field["name"]])
	elif first is Array and second is Array:
		for index: int in mini(first.size(), second.size()):
			found += _shared(first[index], second[index], "%s[%d]" % [path, index])
	elif first is Dictionary and second is Dictionary:
		for key: Variant in first:
			found += _shared(first[key], second.get(key), "%s[%s]" % [path, key])
	return found


## 改掉每一層的每個欄位，並清空每個清單。
func _wreck(value: Variant) -> void:
	if value is Object:
		for field: Dictionary in _script_fields(value):
			var inner: Variant = value.get(field["name"])
			match typeof(inner):
				TYPE_BOOL:
					value.set(field["name"], not inner)
				TYPE_INT:
					value.set(field["name"], inner + 1)
				TYPE_STRING:
					value.set(field["name"], inner + "竄改")
				_:
					_wreck(inner)
	elif value is Array:
		value.map(_wreck)
		value.clear()
	elif value is Dictionary:
		value.values().map(_wreck)
		value.clear()


func test_copies_have_every_field_and_share_nothing() -> void:
	for original: Object in [Story.Condition.new(), Story.Effect.new(), Story.Option.new(), Story.Step.new(), Story.Scene.new(), People.Band.new(), People.TalkStyle.new(), People.Terms.new()]:
		_fill(original)
		var copy: Object = original.call("copy")
		check_eq(dump(copy), dump(original), "每個欄位都相同")
		check_eq(_shared(original, copy), [] as Array[String], "沒有共用任何內容")


## 五條路徑都一樣：內容與正式資料相同，每次都是新的一份，改壞任何一份都不影響正式資料與之後的查詢。
func test_the_five_paths_return_independent_copies() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var player: StoryPlayer = at[1]
	var answered: GameSession = _at_the_question()[0]
	answered.choose(ASK, "song")
	var scene: Story.Scene = _content.story.scenes["mu_first"]
	var step: Story.Step = _content.story.find_step(ASK)
	var paths: Dictionary[String, Array] = {
		"GameSession.terms_of": [func() -> Variant: return session.terms_of("mu"), _content.catalog.people.current()],
		"GameSession.decided_option": [func() -> Variant: return answered.decided_option(ASK), step.options.filter(func(option: Story.Option) -> bool: return option.id == "song")[0]],
		"StoryPlayer.options": [func() -> Variant: return player.options(), step.options],
		"StoryPlayer.step": [func() -> Variant: return player.step, step],
		"StoryPlayer.scene": [func() -> Variant: return player.scene, scene],
		# 播放器使用的查詢，同樣可以由外部取得。
		"GameSession.step_copy": [func() -> Variant: return session.step_copy(ASK), step],
		"GameSession.options_at": [func() -> Variant: return session.options_at(ASK), step.options],
		"GameSession.scene_copy": [func() -> Variant: return session.scene_copy("mu_first"), scene],
	}
	for path: String in paths:
		var query: Callable = paths[path][0]
		var official: Variant = paths[path][1]
		var expected: Variant = dump(official)
		var first: Variant = query.call()
		var second: Variant = query.call()
		check(dump(first) == expected, "%s：內容與正式資料相同" % path)
		check_eq(_shared(first, official), [] as Array[String], "%s：沒有正式資料" % path)
		check_eq(_shared(first, second), [] as Array[String], "%s：每次都是新的一份" % path)
		_wreck(first)
		check(dump(first) != expected, "%s：確實改壞了" % path)
		check(dump(official) == expected, "%s：正式資料不變" % path)
		check(dump(second) == expected, "%s：先前取得的另一份不變" % path)
		check(dump(query.call()) == expected, "%s：下一次查詢不變" % path)
	check(player.is_waiting_for_choice(), "播放不受影響")


func test_the_player_position_cannot_be_assigned() -> void:
	var player: StoryPlayer = _at_the_question()[1]
	player.step = Story.Step.new()
	player.scene = Story.Scene.new()
	check_eq([player.step.id, player.scene.id, player.scene_id()], [ASK, "mu_first", "mu_first"], "仍是正式的節點與場景")
	player.step = null
	player.scene = null
	check(player.step != null and player.scene != null, "也不能清除")


# ---- 選擇

## 對照的一局使用另外載入的正式資料。共用同一份時，外洩的修改會同時影響兩局，比較不出來。
func test_tampered_copies_never_change_the_result() -> void:
	var untouched: ContentLoader = ContentLoader.load_all()
	var clean: Array = _at_the_question(untouched.story, untouched.catalog)
	var tampered: Array = _at_the_question()
	var player: StoryPlayer = tampered[1]
	for round: int in 2:
		var pick: String = ["song", player.options()[0].id][round]
		_wreck(player.options())
		_wreck(player.step)
		_wreck(player.scene)
		_wreck(tampered[0].options_at(player.step.id))
		check(clean[1].choose(pick) and player.choose(pick), "第 %d 個選擇照常執行" % (round + 1))
		check_eq(player.step.id, clean[1].step.id, "前往正式的下一個節點")
		clean[1].skip()
		player.skip()
		check_same(tampered[0], clean[0], "第 %d 個選擇的結果" % (round + 1))


## 用合法的 ID 也只能執行正式的效果，因為沒有任何入口接受節點或選項物件。
func test_an_official_choice_runs_the_official_effects_once() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var forged: Story.Option = at[1].options()[1]
	var effect: Story.Effect = Story.Effect.new()
	effect.type = Story.EffectType.MARK
	effect.artist = "mu"
	effect.mark = CandidateState.Mark.AUDITIONED
	forged.effects.append(effect)
	forged.next = "mu_first_wrap1"
	var published: int = _published
	check(at[1].choose(forged.id), "接受")
	check_eq(_published, published + 1, "觸發一次自動存檔")
	check(not session.knows("mu", CandidateState.Mark.AUDITIONED), "加上去的效果沒有執行")
	check_eq(session.state.story.choices, {ASK: forged.id} as Dictionary[String, String], "記錄選擇")
	check_eq(session.state.candidates["mu"].relationship.events.size(), 1, "正式的效果執行一次")
	check(at[1].step.id != "mu_first_wrap1", "沒有跳到指定的節點")
	_refused(session, session.choose.bind(ASK, forged.id), "重複送出同一個選擇")
	_refused(session, session.choose.bind(ASK, "money"), "改選另一個")


func test_forged_and_foreign_ids_are_refused() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var player: StoryPlayer = at[1]
	var official: Array = player.options().map(func(option: Story.Option) -> String: return option.id)
	var elsewhere: Story.Step = _content.story.scenes["yuan_first"].steps.filter(func(step: Story.Step) -> bool: return not step.options.is_empty())[0]
	var later: String = _content.story.find_step(LATER_ASK).options[0].id
	check(not later in official and not elsewhere.options[0].id in official, "測試使用不同的選項")
	for sample: Array in [
		["不存在的選項", ASK, "no_such_option"], ["空白的選項", ASK, ""], ["不存在的節點", "no_such_node", "song"], ["空白的節點", "", "song"],
		["同一場景其他節點的選項", ASK, later], ["同一場景還沒走到的節點", LATER_ASK, later],
		["其他場景的節點", elsewhere.id, elsewhere.options[0].id], ["其他場景的選項", ASK, elsewhere.options[0].id],
	]:
		_refused(session, session.choose.bind(sample[1], sample[2]), sample[0])
		_refused(session, player.choose.bind(sample[2]) if sample[1] == ASK else session.choose.bind(sample[1], sample[2]), "%s，經由播放器" % sample[0])
	check(player.choose("song"), "之後仍可正常選擇")


## 已讀與略過同樣只接受依規則剛走到的節點，也不能跳過選擇。
func test_reading_and_skipping_cannot_jump() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var first: String = _content.story.scenes["mu_first"].steps[0].id
	for id: String in [ASK, LATER_ASK, first, "mu_first_wrap1", "yuan_first_ask", "no_such_node", ""]:
		_refused(session, session.read_step.bind(id), "已讀 %s" % id)
		_refused(session, session.skip_step.bind(id), "略過 %s" % id)
		_refused(session, session.leave_step.bind(id), "離開 %s" % id)
	check_eq(session.current_step_id(), ASK, "仍停在問題")
	# 剛走到、條件成立的節點不能當成略過。條件不成立的不能當成已讀。
	for is_met: bool in [true, false]:
		var story: Story = Stories.unchecked([
			Stories.node("a", {"when": [{"type": "fact", "artist": "mu", "fact": "cafe_job", "is": is_met}], "effects": [{"type": "reveal", "artist": "mu", "ability": "sing"}]}),
			Stories.node("b"),
		])
		session.state.candidates["mu"].facts["cafe_job"] = true
		session.use_story(story)
		session.start_scene("test_scene")
		_refused(session, (session.skip_step if is_met else session.read_step).bind("a"), "條件成立為 %s" % is_met)
		_refused(session, session.leave_step.bind("a"), "還沒顯示就離開")
		_refused(session, (session.read_step if is_met else session.skip_step).bind("b"), "剛走到的是 a，不是 b")
		check_eq(session.current_step_id(), "a", "停在原處")
		(session.read_step if is_met else session.skip_step).call("a")
		check_eq(session.state.candidates["mu"].revealed.has("sing"), true, "第一輪讀到時執行過效果")
		check_eq(session.current_step_id(), "a" if is_met else "b", "顯示這一句，或走到下一個")


func test_expired_choices_are_refused() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var player: StoryPlayer = at[1]
	player.choose("song")
	_refused(session, session.choose.bind(ASK, "money"), "已經前進到下一個節點")
	while player.step:
		player.skip()
		if player.is_waiting_for_choice():
			player.choose(player.options()[0].id)
	_refused(session, session.choose.bind(ASK, "money"), "場景已經結束")
	# 重看時沿著原本的路線，不再詢問。
	player = StoryPlayer.new(session, "mu_first")
	while player.step.id != ASK:
		player.advance()
	check(not player.is_waiting_for_choice(), "不再詢問")
	_refused(session, session.choose.bind(ASK, "money"), "已經決定的關係選擇")
	_refused(session, player.choose.bind("money"), "已經決定，經由播放器")
	check_eq(session.decided_option(ASK).id, "song", "保留第一次的選擇")


func test_conditions_are_checked_again_when_choosing() -> void:
	for is_removed: bool in [true, false]:
		var at: Array = _at_the_question(_story_with_a_condition(not is_removed))
		var session: GameSession = at[0]
		var player: StoryPlayer = at[1]
		check_eq(player.options().size(), 4 if is_removed else 3, "一開始可以選的")
		if is_removed:
			session.state.candidates["mu"].facts["cafe_job"] = true
		else:
			# 把副本的條件清掉，也不會讓條件不成立的選項變成可以選。
			for option: Story.Option in player.step.options:
				option.when.clear()
		_refused(session, session.choose.bind(ASK, "song"), "條件不成立")
		_refused(session, player.choose.bind("song"), "條件不成立，經由播放器")
		check(not player.options().any(func(option: Story.Option) -> bool: return option.id == "song"), "重新提供目前可選的")
		check(player.is_waiting_for_choice(), "仍在等待選擇")
		if is_removed:
			session.state.candidates["mu"].facts.erase("cafe_job")
		else:
			session.state.candidates["mu"].facts["cafe_job"] = true
		check(player.choose("song"), "條件成立後可以選")


func test_only_the_latest_playback_is_active() -> void:
	var at: Array = _at_the_question()
	var session: GameSession = at[0]
	var old: StoryPlayer = at[1]
	var current: StoryPlayer = StoryPlayer.new(session, "yuan_first")
	_refused(session, session.choose.bind(ASK, "song"), "開始另一個場景之後")
	_refused(session, old.choose.bind("song"), "先前的播放器")
	_refused(session, old.advance, "先前的播放器前進")
	old.skip()
	check_eq([old.step.id, old.is_waiting_for_choice(), old.options().size()], [ASK, false, 0], "停在原處，沒有可以選的")
	check(current.advance(), "目前的播放器不受影響")
	# 同一個場景重新開始時，兩個播放器停在同一個節點，也只有新的有效。
	old = StoryPlayer.new(session, "mu_first")
	old.skip()
	current = StoryPlayer.new(session, "mu_first")
	current.skip()
	check_eq(old.step.id, current.step.id, "同一個節點")
	_refused(session, old.choose.bind("song"), "舊的播放器")
	check(current.choose("song"), "新的播放器")


func test_sessions_without_a_story_refuse_everything() -> void:
	var session: GameSession = GameSession.new_game(_content.catalog, 42)
	var player: StoryPlayer = StoryPlayer.new(session, "mu_first")
	check(player.step == null and player.scene == null and player.options().is_empty(), "沒有內容")
	_refused(session, session.choose.bind(ASK, "song"), "沒有劇情")
	_refused(session, session.read_step.bind("mu_first_open1"), "沒有劇情，已讀")
	check(session.decided_option(ASK) == null, "沒有已決定的選項")
	session.use_story(_content.story)
	_refused(session, session.choose.bind(ASK, "song"), "沒有開始播放")
	check(StoryPlayer.new(session, "no_such_scene").step == null, "不存在的場景")
	_refused(session, session.choose.bind(ASK, "song"), "不存在的場景")


## 讀檔之後，還開著的舊畫面不能改變新的一局、舊的一局，或任何存檔。
func test_old_screens_cannot_change_a_loaded_game() -> void:
	var service: GameService = GameService.new(_content.catalog, store, _content.story)
	service.start_new_game(42)
	var old_session: GameSession = service.session
	var old_player: StoryPlayer = StoryPlayer.new(old_session, "mu_first")
	old_player.skip()
	service.save_game(ONE)
	check_eq(service.load_game(ONE).status, LOADED, "讀檔")
	check(service.session != old_session, "新的一局")
	var files: Dictionary = {}
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		files[slot] = read_bytes(store.path(slot))
	_refused(service.session, service.session.choose.bind(ASK, "song"), "舊畫面的 ID 送給新的一局")
	_refused(old_session, old_player.choose.bind("song"), "舊畫面的播放器")
	_refused(old_session, old_player.advance, "舊畫面前進")
	_refused(old_session, old_session.choose.bind(ASK, "song"), "直接送給舊的一局")
	check(StoryPlayer.new(old_session, "mu_first").step == null, "舊的一局不能再開始場景")
	for slot: SaveStore.Slot in files:
		check_eq(read_bytes(store.path(slot)), files[slot], "存檔槽 %d 不變" % slot)
	# 新的一局有正式劇情，可以照常播放。
	var player: StoryPlayer = StoryPlayer.new(service.session, "mu_first")
	player.skip()
	check(player.choose("song"), "新的一局照常選擇")
	check_eq(store.load_slot(EXPLORE, _content.catalog).session.state.story.choices.get(ASK, ""), "song", "也照常自動存檔")


# ---- 合約條款

## 一局把條款副本全部改壞，另一局使用另外載入的正式資料，兩局談判的每一步都必須相同。
func test_tampered_terms_never_change_the_talks() -> void:
	var sessions: Array[GameSession] = []
	for content: Catalog in [ContentLoader.load_catalog().catalog, _content.catalog]:
		var session: GameSession = GameSession.new_game(content, 42)
		Scout.qualify(session, "mu")
		for axis: String in People.AXES:
			session.state.candidates["mu"].relationship.start[axis] = 26 if axis == People.WARINESS else 74
		sessions.append(session)
	var steps: Array[Callable] = [
		func(session: GameSession) -> Variant: return session.open_talks("mu"),
		func(session: GameSession) -> Variant: return session.propose("mu", session.state.candidates["mu"].talks.offer() + 5, session.state.candidates["mu"].talks.moves.size()),
		func(session: GameSession) -> Variant: return session.propose("mu", 85, session.state.candidates["mu"].talks.moves.size()),
		func(session: GameSession) -> Variant: return session.propose("mu", 50, session.state.candidates["mu"].talks.moves.size()),
		func(session: GameSession) -> Variant: return [session.share_ceiling("mu"), session.counters_left("mu")],
		func(session: GameSession) -> Variant: return session.sign_artist("mu", session.state.candidates["mu"].talks.offer()),
	]
	for index: int in steps.size():
		_wreck(sessions[1].terms_of("mu"))
		check_eq(steps[index].call(sessions[1]), steps[index].call(sessions[0]), "第 %d 步的回應" % (index + 1))
		check_same(sessions[1], sessions[0], "第 %d 步的狀態" % (index + 1))
	check(sessions[1].is_signed("mu") and sessions[1].state.artist.loyalty == sessions[0].state.artist.loyalty, "簽約與忠誠度相同")
