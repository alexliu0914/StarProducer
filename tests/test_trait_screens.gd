extends TestCase
## 人物資料的天賦頁籤：卡片、說明、未揭露的內容不洩漏、連點與長文字。

var _gallery: ScreenGallery
var _viewport: SubViewport


func tear_down() -> void:
	SafeFrame.simulated_insets = Vector4.ZERO
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()


func _open(screen_name: String) -> ProfileScreen:
	if _gallery == null:
		_viewport = SubViewport.new()
		_viewport.size = Vector2i(1280, 720)
		tree.root.add_child(_viewport)
		_gallery = ScreenGallery.create(_viewport)
	_gallery.show(screen_name)
	await tree.process_frame
	return _gallery.shell.screen


func _session() -> GameSession:
	return _gallery.shell.context.service.session


func _panel(screen: ProfileScreen) -> TraitPanel:
	return screen.get_node("%Traits")


func _texts(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)


func _title(panel: TraitPanel) -> String:
	return (panel.find_child("TraitTitle", false, false) as Label).text


func _body(panel: TraitPanel) -> String:
	return (panel.find_child("TraitBody", true, false) as Label).text


func test_there_are_always_five_cards() -> void:
	for sample: Array in [["08j-traits-unknown", 0], ["08k-traits-auditioned", 1], ["13m-traits-mu", 2], ["13n-traits-yuan", 2], ["13o-traits-learned", 4], ["13p-traits-legendary", 5]]:
		var screen: ProfileScreen = await _open(sample[0])
		var panel: TraitPanel = _panel(screen)
		var known: Array[Traits.Trait] = _session().known_traits(screen.artist_id)
		check_eq([panel.cards.size(), known.size()], [5, sample[1]], "%s 的卡片與已知項目" % sample[0])
		check(panel.is_visible_in_tree() and (screen.get_node("%TraitTab") as Button).button_pressed, "%s 顯示天賦" % sample[0])
		for index: int in 5:
			var text: String = "\n".join(_texts(panel.cards[index]))
			check(text.contains(known[index].name) and text.contains(TraitWords.kind(_session().catalog.traits, known[index])) if index < known.size() else text == TraitPanel.HIDDEN_NAME, "%s 第 %d 張：%s" % [sample[0], index + 1, text])


func test_tapping_a_card_explains_it() -> void:
	var screen: ProfileScreen = await _open("13p-traits-legendary")
	var panel: TraitPanel = _panel(screen)
	var known: Array[Traits.Trait] = _session().known_traits("yuan")
	for index: int in [4, 0, 3, 3, 1, 2]:
		panel.cards[index].pressed.emit()
		check(_title(panel).begins_with(known[index].name), "標題")
		for line: String in TraitWords.effects(_session().catalog, known[index]):
			check(_body(panel).contains(line), "說明實際效果 %s" % line)
		check_eq(panel.cards.map(func(card: Button) -> bool: return card.button_pressed), range(5).map(func(other: int) -> bool: return other == index), "只有一張為選取")


## 還不知道的項目換成任何天賦，畫面都完全相同，包含圖示、顏色、大小、說明與按鈕狀態。
func test_hidden_traits_never_reach_the_screen() -> void:
	for sample: Array in [["08j-traits-unknown", "mu", 5], ["08k-traits-auditioned", "mu", 4], ["13n-traits-yuan", "yuan", 3]]:
		var seen: Array[Array] = []
		for change: int in 2:
			var screen: ProfileScreen = await _open(sample[0])
			if change:
				var candidate: CandidateState = StateAccess.knowledge(_session().state, sample[1])
				var traits: TraitSet = TraitSet.new()
				traits.generation = 1
				traits.cores = StateAccess.traits(_session().state, sample[1]).cores
				traits.positives = ["all_rounder", "heavenly_voice"]
				traits.negative = "perfectionist"
				StateAccess.set_traits(_session().state, sample[1], traits)
				candidate.trait_progress = {"all_rounder": 2, "perfectionist": 3}
			# 兩次都重新開啟，經過完全相同的版面流程。
			_gallery.shell.open(Routes.PROFILE, {"artist": sample[1]})
			await tree.process_frame
			screen = _gallery.shell.screen
			screen.show_tab(ProfileScreen.Tab.TRAITS)
			await tree.process_frame
			var panel: TraitPanel = _panel(screen)
			var state: Array = []
			for index: int in range(5 - sample[2], 5):
				panel.cards[index].pressed.emit()
				state.append([_texts(panel.cards[index]), _title(panel), _body(panel), panel.cards[index].size, panel.cards[index].disabled, panel.cards[index].tooltip_text])
				var icon: TraitIcon = panel.cards[index].find_children("*", "TraitIcon", true, false)[0]
				check(icon.item == null and icon.rank == 0, "圖示不知道是哪一項")
			check(state.all(func(each: Array) -> bool: return each.slice(0, 3) == state[0].slice(0, 3)), "%s 的未知卡片彼此相同" % sample[0])
			seen.append(state + [_texts(screen)])
		check_eq(seen[1], seen[0], "%s：未揭露的內容不影響畫面" % sample[0])


## 走過每一個畫面，都不可出現還不知道的天賦名稱。
func test_no_screen_names_a_hidden_trait() -> void:
	await _open("08j-traits-unknown")
	for screen_name: String in ScreenGallery.NAMES:
		_gallery.show(screen_name)
		var session: GameSession = _session()
		if session == null:
			continue
		var text: String = "\n".join(_texts(_gallery.shell.screen))
		for id: String in StateAccess.people(session.state):
			for hidden: String in StateAccess.traits(session.state, id).ids():
				if not StateAccess.knowledge(session.state, id).known_traits.has(hidden):
					check(not text.contains(session.catalog.traits.all[hidden].name), "%s 出現了 %s 未揭露的 %s" % [screen_name, id, session.catalog.traits.all[hidden].name])


func test_every_kind_looks_different_without_color() -> void:
	var rules: Traits = ContentLoader.load_catalog().catalog.traits
	var seen: Dictionary[String, String] = {}
	for id: String in ["born_voice", "rhythm", "witty", "musicality", "one_take", "born_star", "nervous"]:
		var icon: TraitIcon = TraitIcon.new()
		icon.show_trait(rules, rules.all[id])
		var mark: String = "%d %d" % [rules.all[id].kind, icon.rank]
		check(not seen.has(mark) and not seen.values().has(TraitWords.kind(rules, rules.all[id])), "%s 的標記或文字與別的種類相同" % id)
		seen[mark] = TraitWords.kind(rules, rules.all[id])
		icon.free()


## 名稱與說明很長時，卡片長高、說明可以捲動，全部留在安全區內。
func test_long_names_and_texts_still_fit() -> void:
	SafeFrame.simulated_insets = Vector4(56, 0, 56, 0)
	var screen: ProfileScreen = await _open("13p-traits-legendary")
	_viewport.size = Vector2i(1113, 626)
	for id: String in StateAccess.knowledge(_session().state, "yuan").known_traits:
		var item: Traits.Trait = _session().catalog.traits.all[id]
		item.name = "非常非常長的天賦名稱"
		item.text = "很長的說明文字會自動換行。".repeat(12)
	_gallery.shell.open(Routes.PROFILE, {"artist": "yuan"})
	screen = _gallery.shell.screen
	screen.show_tab(ProfileScreen.Tab.TRAITS)
	for frame: int in 4:
		await tree.process_frame
	var panel: TraitPanel = _panel(screen)
	for card: Button in panel.cards:
		for label: Label in card.find_children("*", "Label", true, false):
			check(card.get_global_rect().grow(1).encloses(label.get_global_rect()), "%s 留在卡片內 %s %s" % [label.text, card.get_global_rect(), label.get_global_rect()])
	var scroll: ScrollContainer = panel.find_child("TraitScroll", false, false)
	check(scroll.size.y >= 40.0, "說明仍有可捲動的空間 %s" % scroll.size)
	check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "說明可以捲動")
	var bounds: Rect2 = Rect2(56, 0, 1113 - 112, 626)
	check(bounds.encloses((screen.get_node("%SignButton") as Control).get_global_rect()), "按鈕仍在安全區內")


## 已經加入別的公司的人不會再試演或簽約，因此不承諾之後會發現。
func test_a_rival_promises_no_discovery() -> void:
	await _open("13m-traits-mu")
	_gallery.shell.open(Routes.PROFILE, {"artist": "yuan"})
	var panel: TraitPanel = _panel(_gallery.shell.screen)
	check(_body(panel).contains(TraitPanel.RIVAL_HINT) and not _body(panel).contains(TraitPanel.HIDDEN_HINT), _body(panel))


## 從見面、觀察、交談到試演，人物資料與新人筆記都不出現還不知道的天賦名稱。
func test_scouting_never_names_a_hidden_trait() -> void:
	for id: String in ["mu", "yuan"]:
		await _open("08j-traits-unknown")
		_gallery.shell.context.service.start_new_game(42)
		for action: String in [Story.MEET, Story.OBSERVE, "", Story.TALK, Story.AUDITION]:
			if action:
				Scout.play(_gallery.shell.context.content.story, _session(), id, action)
			else:
				_session().end_day()
				_session().visit(id)
			for route: Array in [[Routes.PROFILE, {"artist": id}], [Routes.CANDIDATES, {}]]:
				_gallery.shell.open(route[0], route[1])
				var text: String = "\n".join(_texts(_gallery.shell.screen))
				for hidden: String in StateAccess.traits(_session().state, id).ids():
					if not StateAccess.knowledge(_session().state, id).known_traits.has(hidden):
						check(not text.contains(_session().catalog.traits.all[hidden].name), "%s %s 之後出現 %s" % [id, action, _session().catalog.traits.all[hidden].name])
