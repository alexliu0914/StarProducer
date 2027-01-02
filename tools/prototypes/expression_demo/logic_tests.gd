extends SceneTree
## 展示原型的邏輯測試。由 test_expression_demo.py 以占位圖片執行，不需要正式素材與顯示環境。
## character_view.gd 是遊戲的原始檔案，只用來比對定位，不會放進展示專案。

const FigurePane = preload("res://figure_pane.gd")

var _count: int = 0
var _failed: int = 0
var _demo: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_demo = (load("res://demo.tscn") as PackedScene).instantiate()
	root.add_child(_demo)
	_demo.set_process(false)
	await process_frame
	_test_every_person_switches()
	_test_automatic_and_pause()
	_test_compare()
	_test_interface()
	_test_nothing_is_hidden()
	_test_same_place_as_the_game()
	_demo.free()
	print("邏輯測試 %d 項，失敗 %d 項" % [_count, _failed])
	quit(1 if _failed else 0)


func check(condition: bool, label: String) -> void:
	_count += 1
	if not condition:
		_failed += 1
		print("失敗：", label)


func shown(pane: FigurePane) -> Array[Texture2D]:
	var material: ShaderMaterial = pane._figure.material
	return [pane._figure._figure, material.get_shader_parameter("patch") if material else null]


func art(name: String) -> Texture2D:
	return load("res://art/%s.webp" % name)


func click(at: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	root.push_input(event)


func press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)


func _test_every_person_switches() -> void:
	check(_demo.people.size() == 4, "四位藝人")
	for index: int in 4:
		_demo.choose_person(index)
		var id: String = _demo.person()["id"]
		check(shown(_demo._main) == [art(id + "_body"), art(id + "_neutral")], id + " 換人之後是普通")
		_demo.switch_expression()
		# 同一次呼叫之後就是最後的畫面，沒有等待任何影格。
		check(shown(_demo._main) == [art(id + "_body"), art("%s_%s" % [id, _demo.person()["expression"]])], id + " 切換後是核准的表情")
		check(_demo._figure_tint() == Color.WHITE, id + " 沒有淡入淡出")
		_demo.switch_expression()
		check(shown(_demo._main) == [art(id + "_body"), art(id + "_neutral")], id + " 切回普通")
	check(_demo.info_text().contains("neutral"), "普通時不寫表情的版本")


func _test_automatic_and_pause() -> void:
	_demo.choose_person(0)
	_demo.set_automatic(true)
	_demo.interval_index = 1
	_demo.advance(0.99)
	check(_demo.expression == "neutral", "還沒到時間")
	_demo.advance(0.02)
	check(_demo.expression == "surprised", "一秒後切換")
	_demo.advance(1.0)
	check(_demo.expression == "neutral", "再一秒切回")
	_demo.set_automatic(false)
	for step: int in 10:
		_demo.advance(1.0)
	check(_demo.expression == "neutral", "暫停後不再切換")
	_demo.next_interval()
	check(_demo._interval_button.text == "每 2.0 秒", "間隔可以調整")
	_demo.interval_index = 1


func _test_compare() -> void:
	_demo.choose_person(2)
	_demo.set_compare(true)
	check(not _demo._main.visible and _demo._left.visible and _demo._right.visible, "並排時顯示兩格")
	check(shown(_demo._left) == [art("tang_body"), art("tang_neutral")] and shown(_demo._right) == [art("tang_body"), art("tang_troubled")], "左邊普通，右邊表情")
	check(_demo._left.size == _demo._right.size and is_equal_approx(_demo._left.position.x + _demo._left.size.x, _demo._right.position.x), "兩格相同大小而且相鄰")
	check(is_equal_approx(_demo._right.position.x + _demo._right.size.x, 1280.0), "填滿畫面")
	_demo.set_automatic(true)
	_demo.advance(5.0)
	check(_demo.expression == "neutral", "並排時不需要交替")
	_demo.set_automatic(false)
	_demo.set_compare(false)
	check(_demo._main.visible and not _demo._left.visible and not _demo._right.visible, "回到單張")


func _test_interface() -> void:
	_demo.choose_person(0)
	var outside: Vector2 = Vector2(1000.0, 300.0)
	click(outside, true)
	click(outside, false)
	check(_demo.expression == "surprised", "點一下人物切換一次")
	click(_demo._panel.get_global_rect().position + Vector2(4.0, 4.0), true)
	check(_demo.expression == "surprised", "點在面板上不會切換")
	_demo.show_interface(false)
	check(not _demo._panel.visible and _demo._hint.visible and _demo._notice.visible, "隱藏操作介面，保留原型標示")
	_demo.advance(3.0)
	check(not _demo._hint.visible, "提示會自動消失，不影響截圖")
	click(outside, true)
	_demo.advance(0.1)
	click(outside, false)
	check(_demo.expression == "neutral" and not _demo.interface_shown, "隱藏時仍可點擊切換")
	click(outside, true)
	_demo.advance(0.7)
	click(outside, false)
	check(_demo.interface_shown and _demo.expression == "neutral", "長按恢復介面，不切換表情")
	_demo.show_interface(false)
	_demo._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(_demo.interface_shown, "返回鍵恢復介面，不會離開")
	press(KEY_SPACE)
	check(_demo.expression == "surprised", "電腦以空白鍵切換")


## 每一種螢幕與構圖，臉都不可被面板、標籤或畫面邊緣遮住。
func _test_nothing_is_hidden() -> void:
	for area: Vector2 in [Vector2(1280, 720), Vector2(1600, 720), Vector2(1544, 720), Vector2(1280, 800), Vector2(1280, 960)]:
		root.size = Vector2i(area)
		_demo.size = area
		for index: int in 4:
			_demo.choose_person(index)
			for framing: FigurePane.Framing in FigurePane.VIEWS:
				_demo.choose_framing(framing)
				for compare: bool in [false, true]:
					_demo.set_compare(compare)
					var place: String = "%s %s %s 並排=%s" % [area, _demo.person()["id"], framing, compare]
					for pane: FigurePane in [_demo._left, _demo._right] if compare else [_demo._main]:
						var face: Rect2 = Rect2(pane.position + pane.face_rect().position, pane.face_rect().size)
						check(Rect2(pane.position, pane.size).grow(0.5).encloses(face), "臉在窗格內 " + place)
						check(not face.intersects(_demo._panel.get_global_rect()), "面板不遮住臉 " + place)
						check(not face.intersects(_demo._notice.get_global_rect()), "標示不遮住臉 " + place)
		check(_demo._panel.get_global_rect().end.y <= area.y, "面板完整顯示 %s" % area)
		_demo.set_compare(false)
	root.size = Vector2i(1280, 720)
	_demo.size = Vector2(1280, 720)


## 以遊戲的 CharacterView 算出同樣的位置。遊戲改變算法時，這裡會失敗。
func _test_same_place_as_the_game() -> void:
	var library: ArtLibrary = ArtLibrary.new()
	for index: int in 2:
		var person: Dictionary = _demo.people[index]
		for framing: FigurePane.Framing in [FigurePane.Framing.FULL, FigurePane.Framing.BUST]:
			for area: Vector2 in [Vector2(1280, 720), Vector2(3088, 1440)]:
				var view: CharacterView = CharacterView.new()
				view.library = library
				view.character_id = person["id"]
				view.size = area
				view.framing = CharacterView.Framing.FULL if framing == FigurePane.Framing.FULL else CharacterView.Framing.BUST
				view.anchor = FigurePane.VIEWS[framing][1]
				view.zoom = FigurePane.VIEWS[framing][2]
				var mine: Rect2 = FigurePane.figure_rect(framing, area, person["canvas"], person["pivot"], person["face"])
				check(mine.is_equal_approx(view.figure_rect()), "%s %s 與遊戲的位置相同" % [person["id"], area])
				view.free()
