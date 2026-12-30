extends TestCase
## 雷達圖元件：方向、刻度、未知能力、比較，以及人物頁面的刻度切換與成長。

const RIGHT: Array[String] = ["act", "dance"]
const LEFT: Array[String] = ["speech", "create"]

var _content: ContentLoader = ContentLoader.load_all()
var _gallery: ScreenGallery
var _viewport: SubViewport
var _nodes: Array[Node] = []


func tear_down() -> void:
	# 全域的設定，不還原會影響同一次執行的其他測試。
	SafeFrame.simulated_insets = Vector4.ZERO
	for node: Node in _nodes:
		node.queue_free()
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()


func _values(numbers: Array[int]) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for index: int in numbers.size():
		if numbers[index] >= 0:
			result[Abilities.IDS[index]] = numbers[index]
	return result


func _series(numbers: Array[int], dashed: bool = false) -> RadarChart.Series:
	return RadarChart.Series.create("測試", _values(numbers), UiTokens.TEAL, dashed)


func _chart(shown: Array[RadarChart.Series], mode: RadarChart.Mode = RadarChart.Mode.AUTO, area: Vector2 = Vector2(560, 460)) -> RadarChart:
	var chart: RadarChart = RadarChart.new()
	chart.theme = load("res://assets/theme.tres")
	chart.size = area
	tree.root.add_child(chart)
	_nodes.append(chart)
	chart.setup(_content.catalog.abilities, shown, mode)
	return chart


func _open(screen_name: String) -> ProfileScreen:
	if _gallery == null:
		_viewport = SubViewport.new()
		_viewport.size = Vector2i(1280, 720)
		tree.root.add_child(_viewport)
		_gallery = ScreenGallery.create(_viewport)
	_gallery.show(screen_name)
	await tree.process_frame
	return _gallery.shell.screen


func _press(screen: ProfileScreen, button: String) -> void:
	(screen.get_node("%" + button) as Button).pressed.emit()


func test_the_six_directions_are_fixed() -> void:
	var chart: RadarChart = _chart([_series([500, 500, 500, 500, 500, 500])])
	var center: Vector2 = chart.center()
	var expected: Dictionary[String, Vector2] = {
		"sing": Vector2(0, -1), "act": Vector2(0.866, -0.5), "dance": Vector2(0.866, 0.5),
		"charm": Vector2(0, 1), "speech": Vector2(-0.866, 0.5), "create": Vector2(-0.866, -0.5),
	}
	check_eq(expected.keys(), Abilities.IDS, "與規則的順序相同")
	for ability: String in expected:
		check(((chart.corner(ability) - center) / chart.radius()).distance_to(expected[ability]) < 0.001, "%s 的方向" % ability)
		var label: Rect2 = (chart.get_node("Vertex_%s" % ability) as Label).get_rect()
		var side: float = label.get_center().x - center.x
		check(side > 40 if ability in RIGHT else side < -40 if ability in LEFT else absf(side) < 2, "%s 的名稱在正確的一側" % ability)
		check((label.get_center().y < center.y) == (expected[ability].y < 0), "%s 的名稱在正確的上下" % ability)


## 距離與數值成正比，超過 500 時一律改用 1000，因此不會被截斷。
func test_the_scale_never_cuts_a_value_off() -> void:
	for sample: Array in [
		[[100, 200, 300, 400, 500, 0], RadarChart.Mode.AUTO, 500], [[100, 200, 300, 400, 501, 0], RadarChart.Mode.AUTO, 1000],
		[[100, 200, 300, 400, 500, 0], RadarChart.Mode.LOW, 500], [[100, 200, 300, 400, 501, 0], RadarChart.Mode.LOW, 1000],
		[[100, 200, 300, 400, 500, 0], RadarChart.Mode.HIGH, 1000], [[1000, 1000, 1000, 1000, 1000, 1000], RadarChart.Mode.LOW, 1000],
		[[-1, -1, -1, -1, -1, -1], RadarChart.Mode.AUTO, 500],
	]:
		var numbers: Array[int] = Array(sample[0], TYPE_INT, "", null)
		var chart: RadarChart = _chart([_series(numbers)], sample[1])
		check_eq(chart.limit(), sample[2], "%s 模式 %d 的外圈" % [numbers, sample[1]])
		check_eq((chart.get_node("LimitLabel") as Label).text, str(sample[2]), "外圈標出數字")
		var points: Dictionary[String, Vector2] = chart.points_of(chart.series[0])
		for ability: String in points:
			var distance: float = points[ability].distance_to(chart.center()) / chart.radius()
			check(absf(distance - float(chart.series[0].values[ability]) / sample[2]) < 0.001 and distance <= 1.001, "%s 的距離" % ability)


## 比較時共用同一個刻度，只要其中一組超過 500 就全部改用 1000。
func test_every_series_shares_one_scale() -> void:
	var chart: RadarChart = _chart([_series([300, 300, 300, 300, 300, 300]), _series([300, 620, 300, 300, 300, 300], true)])
	check_eq(chart.limit(), 1000, "另一組超過 500")
	check(chart.points_of(chart.series[0])["sing"].is_equal_approx(chart.points_of(chart.series[1])["sing"]), "相同數值在同一點")
	check(chart.is_filled(chart.series[0]) and not chart.is_filled(chart.series[1]), "只有現在的這一組填色")
	check_eq([(chart.get_node("Legend0") as Label).text, chart.find_children("Legend*", "Label", false, false).size()], ["測試", 2], "多於一組時有圖例")
	chart.setup(_content.catalog.abilities, [_series([1, 1, 1, 1, 1, 1])])
	check_eq(chart.find_children("Legend*", "Label", false, false).filter(func(node: Node) -> bool: return not node.is_queued_for_deletion()).size(), 0, "只有一組時沒有圖例")


## 標籤與軸線都以第一組為準，不會同時出現「？」與實線。
func test_unknown_means_the_same_for_text_and_axis() -> void:
	var chart: RadarChart = _chart([_series([-1, 200, -1, -1, -1, -1]), _series([300, 300, 300, 300, 300, 300], true)])
	for ability: String in Abilities.IDS:
		check_eq(chart._is_known(ability), not (chart.get_node("Vertex_%s" % ability) as Label).text.contains("？"), ability)


## 未知的能力沒有座標、沒有連線，也不會被當成 0。
func test_unknown_abilities_are_never_drawn_as_zero() -> void:
	for sample: Array in [
		[[-1, -1, -1, -1, -1, -1], []], [[326, -1, -1, -1, -1, -1], []], [[326, -1, 128, -1, -1, -1], []],
		[[326, 148, -1, -1, -1, -1], ["sing"]], [[326, -1, -1, -1, -1, 313], ["create"]], [[326, 148, 128, 225, 175, -1], ["sing", "act", "dance", "charm"]],
		[[326, 148, 128, 225, 175, 313], ["sing", "act", "dance", "charm", "speech", "create"]],
	]:
		var numbers: Array[int] = Array(sample[0], TYPE_INT, "", null)
		var chart: RadarChart = _chart([_series(numbers)])
		var known: Dictionary[String, int] = _values(numbers)
		check_eq(chart.points_of(chart.series[0]).keys(), known.keys(), "%s 有座標的能力" % [numbers])
		check_eq(chart.edges_of(chart.series[0]), Array(sample[1], TYPE_STRING, "", null), "%s 的連線" % [numbers])
		check_eq(chart.is_filled(chart.series[0]), known.size() == 6, "%s 是否填色" % [numbers])
		for ability: String in Abilities.IDS:
			var text: String = (chart.get_node("Vertex_%s" % ability) as Label).text
			check(text.begins_with(Abilities.NAMES[ability]) and text.contains("？") != known.has(ability), "%s 顯示 %s" % [ability, text])
			if known.has(ability):
				check(text.contains("%d %s" % [known[ability], AbilityRules.grade_of(_content.catalog.abilities, known[ability])]), "%s 的數值與等級" % ability)


## 各種大小與最長的文字都放得下，名稱不互相重疊，也不壓到圖形。
func test_labels_fit_around_the_chart() -> void:
	for area: Vector2 in [Vector2(340, 380), Vector2(400, 380), Vector2(560, 460), Vector2(900, 460)]:
		for numbers: Array in [[326, 148, 128, 225, 175, 313], [-1, -1, -1, -1, -1, -1], [999, 999, 999, 999, 999, 999]]:
			for count: int in [1, 2]:
				var shown: Array[RadarChart.Series] = []
				for index: int in count:
					shown.append(_series(Array(numbers, TYPE_INT, "", null), index > 0))
				var chart: RadarChart = _chart(shown, RadarChart.Mode.AUTO, area)
				var where: String = "%s %s %d 組" % [area, numbers, count]
				check(chart.radius() >= 84.0, "%s：半徑 %.0f 太小" % [where, chart.radius()])
				var labels: Array[Node] = chart.find_children("Vertex_*", "Label", false, false) + chart.find_children("Legend*", "Label", false, false)
				for first: int in labels.size():
					var rect: Rect2 = (labels[first] as Label).get_rect()
					check(Rect2(Vector2.ZERO, area).grow(8).encloses(rect), "%s：%s 超出範圍 %s" % [where, labels[first].name, rect])
					for second: int in range(first + 1, labels.size()):
						var shared: Rect2 = rect.intersection((labels[second] as Label).get_rect())
						check(shared.size.x <= 1.0 or shared.size.y <= 1.0, "%s：%s 與 %s 重疊" % [where, labels[first].name, labels[second].name])
					var ring: PackedVector2Array = chart._ring(1.0)
					for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
						check(not Geometry2D.is_point_in_polygon(corner, ring), "%s：%s 壓到圖形" % [where, labels[first].name])


## 人物頁面只把已知的能力交給元件。
func test_the_profile_only_passes_known_abilities() -> void:
	for sample: Array in [["08i-radar-unknown", 0], ["08c-profile-mu-auditioned", 1], ["08d-profile-yuan-auditioned", 1], ["13c-profile-signed", 6], ["13h-profile-yuan", 6]]:
		var screen: ProfileScreen = await _open(sample[0])
		var chart: RadarChart = screen.get_node("%Radar")
		check_eq(chart.series[0].values, _gallery.shell.context.service.session.known_abilities(screen.artist_id), "%s 的內容" % sample[0])
		check_eq([chart.series.size(), chart.series[0].values.size()], [1, sample[1]], "%s 的已知項目，沒有假的上週" % sample[0])
		check(chart.is_visible_in_tree(), "%s 顯示能力" % sample[0])


## 改變其他五項、潛力與資質，畫面與刻度完全相同。
func test_hidden_values_never_change_the_picture() -> void:
	var seen: Array[Array] = []
	for change: int in 2:
		var screen: ProfileScreen = await _open("08c-profile-mu-auditioned")
		var potential: Potential = _gallery.shell.context.service.session.state.candidates["mu"].potential
		if change:
			for ability: String in Abilities.IDS:
				potential.caps[ability] = 1000
				if ability != "sing":
					potential.start[ability] = 900
			potential.aptitude = "legend"
			_gallery.shell.open(Routes.PROFILE, {"artist": "mu"})
			await tree.process_frame
			screen = _gallery.shell.screen
		var chart: RadarChart = screen.get_node("%Radar")
		seen.append([chart.limit(), chart.points_of(chart.series[0]), chart.radius(), screen.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text),
			(screen.get_node("%LowButton") as Button).disabled])
	check_eq(seen[1], seen[0], "未揭露的內容不影響畫面")


func test_switching_the_scale_says_abilities_did_not_change() -> void:
	var screen: ProfileScreen = await _open("13c-profile-signed")
	var chart: RadarChart = screen.get_node("%Radar")
	var label: Label = screen.get_node("%ScaleLabel")
	check_eq([chart.limit(), label.text], [500, "雷達圖外圈 500"], "一開始")
	_press(screen, "HighButton")
	check_eq([chart.limit(), label.text], [1000, "外圈改為 1000，能力沒變"], "改用 1000")
	check((screen.get_node("%HighButton") as Button).button_pressed and not (screen.get_node("%AutoButton") as Button).button_pressed, "選取狀態")
	_press(screen, "LowButton")
	check_eq([chart.limit(), label.text], [500, "外圈改為 500，能力沒變"], "改回 500")
	_press(screen, "AutoButton")
	check_eq([chart.limit(), label.text], [500, "雷達圖外圈 500"], "外圈沒有改變就不說改變")
	_press(screen, "HighButton")
	_gallery.shell.open(Routes.PROFILE, {"artist": "mu"})
	await tree.process_frame
	screen = _gallery.shell.screen
	check_eq((screen.get_node("%Radar") as RadarChart).limit(), 1000, "再次開啟時保留選擇")
	check((screen.get_node("%HighButton") as Button).button_pressed, "選取狀態也保留")


## 曾經固定用 500，之後能力超過 500，也必須改用 1000 並說明原因。
func test_growing_past_500_explains_the_new_scale() -> void:
	var screen: ProfileScreen = await _open("13c-profile-signed")
	_press(screen, "LowButton")
	_gallery.shell.context.service.session.state.artist.abilities["sing"] = 501
	_gallery.shell.open(Routes.PROFILE, {"artist": "mu"})
	await tree.process_frame
	screen = _gallery.shell.screen
	check_eq([(screen.get_node("%Radar") as RadarChart).limit(), (screen.get_node("%ScaleLabel") as Label).text], [1000, "能力超過 500，改用 1000"], "自動改用")
	check((screen.get_node("%LowButton") as Button).disabled and (screen.get_node("%HighButton") as Button).button_pressed, "500 不能選，1000 為選取狀態")


## 成長只來自實際的結算紀錄，讀檔後也相同。
func test_growth_comes_from_the_real_ledger() -> void:
	var screen: ProfileScreen = await _open("13j-profile-grown")
	var session: GameSession = _gallery.shell.context.service.session
	var gains: Dictionary[String, int] = session.latest_gains("mu")
	check_eq(gains, session.report(1).ability_gains, "三堂歌唱與兩堂戲劇，與週報相同")
	check(gains["sing"] > 36 and gains["act"] > 0, "天生好嗓讓歌藝超過原本的 36")
	check_eq(session.latest_gains("yuan"), {} as Dictionary[String, int], "對手的成長看不到")
	var chart: RadarChart = screen.get_node("%Radar")
	var start: Dictionary[String, int] = session.state.candidates["mu"].potential.start
	check_eq(chart.series[0].values, session.state.artist.abilities, "現在")
	check_eq(chart.series[1].values, start, "上週就是結算前的能力")
	check(chart.series[1].is_dashed, "上週用虛線")
	var texts: Array = screen.get_node("%Details").get_children().map(func(label: Label) -> String: return label.text)
	check(texts.has("+%d" % gains["sing"]) and texts.has("+%d" % gains["act"]) and texts.count("") == 4, "只有成長的兩項寫出增加量")
	session.commit_week(session.state.plan)
	session.close_report()
	check_eq(session.latest_gains("mu"), {} as Dictionary[String, int], "這一週沒有訓練，不沿用更早的成長")


## 只用方向鍵也能走到三個頁籤的每一個按鈕，切換刻度時不會跳到下方的主要按鈕。
func test_every_button_is_reachable_with_arrow_keys() -> void:
	for layout: Array in [[Vector2i(1280, 720), 0], [Vector2i(1113, 626), 0], [Vector2i(1113, 626), 56]]:
		var canvas: Vector2i = layout[0]
		SafeFrame.simulated_insets = Vector4(layout[1], 0, layout[1], 0)
		for name: String in ["08-profile-mu-unknown", "08c-profile-mu-auditioned", "13c-profile-signed", "13k-profile-forced"]:
			var screen: ProfileScreen = await _open(name)
			_viewport.size = canvas
			await tree.process_frame
			for tab: ProfileScreen.Tab in ProfileScreen.Tab.values():
				screen.show_tab(tab)
				await tree.process_frame
				var start: Control = screen.get_node("%AbilityTab")
				var reached: Array[Control] = [start]
				for from: Control in reached:
					for key: Key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
						from.grab_focus()
						_type(key)
						var next: Control = _viewport.gui_get_focus_owner()
						if next and not next in reached:
							reached.append(next)
				for button: Button in screen.find_children("*", "Button", true, false):
					if button.is_visible_in_tree() and not button.disabled:
						check(button in reached, "%s %s：方向鍵走不到 %s" % [name, layout, button.name])
			screen.show_tab(ProfileScreen.Tab.ABILITIES)
			await tree.process_frame
			for step: Array in [["AutoButton", KEY_RIGHT, "LowButton"], ["LowButton", KEY_RIGHT, "HighButton"], ["HighButton", KEY_LEFT, "LowButton"], ["LowButton", KEY_LEFT, "AutoButton"]]:
				if (screen.get_node("%LowButton") as Button).disabled:
					continue
				(screen.get_node("%" + step[0]) as Button).grab_focus()
				_type(step[1])
				check_eq(_viewport.gui_get_focus_owner().name, StringName(step[2]), "%s 由 %s 移動" % [canvas, step[0]])


func _type(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


func test_tabs_switch_between_abilities_and_notes() -> void:
	var screen: ProfileScreen = await _open("08-profile-mu-unknown")
	check((screen.get_node("%Notes") as Control).visible and not (screen.get_node("%Abilities") as Control).visible, "什麼都還不知道時先看情報")
	_press(screen, "AbilityTab")
	check((screen.get_node("%Abilities") as Control).visible and not (screen.get_node("%Notes") as Control).visible, "切換到能力")
	check((screen.get_node("%AbilityTab") as Button).button_pressed and not (screen.get_node("%NotesTab") as Button).button_pressed, "頁籤的選取狀態")
	_press(screen, "AbilityTab")
	check((screen.get_node("%AbilityTab") as Button).button_pressed, "重複按同一個頁籤仍為選取")
	_press(screen, "NotesTab")
	check((screen.get_node("%FactsLabel") as Label).is_visible_in_tree(), "切換回情報")
