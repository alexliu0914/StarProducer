class_name Walkthrough
extends Node
## 以真實點擊走過主要畫面，供錄影與量測轉場使用。
##
## 路線：標題、開場、工作室、地圖、河岸廣場、對話、人物資料、返回地圖、小劇場、結束今天。
## 兩位新人先以規則見過面，才會看到「抵達地點」與「進入對話」兩種轉場。

const SAVES: String = "user://walkthrough_saves"
const SETTINGS: String = "user://walkthrough_settings.json"
## 這兩個種子的隨機天賦都和目前開放的課程有關，練兩週就會發現。
const TRAIT_SEEDS: Dictionary[String, int] = {"mu": 13, "yuan": 32}
const READ_LOG: String = "user://walkthrough_read_log.json"

## 每次換頁前發出，內容為接下來的步驟名稱。
signal stepped(label: String)

var shell: AppShell
## 每一步開始的間隔秒數。
var pace: float = 1.3
## 錄影時顯示點擊位置，遊戲本身沒有這個圓圈。
var show_taps: bool = false

var _tap: Panel


func start(soft: bool) -> void:
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		SaveStore.new(SAVES).delete(slot)
	shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	shell.context = UiContext.new(SaveStore.new(SAVES), SettingsStore.new(SETTINGS), ArtLibrary.new(), ReadLog.new(READ_LOG))
	# 舊版沒有這項設定，用 set 才能以同一支工具比較前後。
	shell.context.settings.set("soft_transitions", soft)
	add_child(shell)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_tap = Panel.new()
	var ring: StyleBoxFlat = StyleBoxFlat.new()
	ring.bg_color = Color(1, 1, 1, 0.35)
	ring.set_corner_radius_all(30)
	ring.set_border_width_all(3)
	ring.border_color = Color.WHITE
	_tap.add_theme_stylebox_override("panel", ring)
	_tap.size = Vector2(60, 60)
	_tap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap.modulate.a = 0.0
	layer.add_child(_tap)


func run() -> void:
	await _wait(pace)
	await tap("開始遊戲", "StartButton")
	if shell.screen.modal.is_open():
		await tap("確認開始", "NoticeConfirmButton")
	for page: int in shell.context.world.prologue_pages.size():
		await tap("標題進入遊戲" if page == shell.context.world.prologue_pages.size() - 1 else "開場下一頁", "AdvanceButton")
	for id: String in ["mu", "yuan"]:
		Scout.play(shell.context.content.story, shell.context.service.session, id, Story.MEET)
	# 換到隔天，才有新的一段可以聊。
	shell.context.service.session.end_day()
	await loop()


## 由邀請簽約談到對方願意接受的上限，再簽約。concede 為真時，最後主動讓利 10%。
## 真正的玩家看不到上限，這裡只用來決定要按幾次。
func negotiate(artist_id: String, concede: bool) -> void:
	var service: GameService = shell.context.service
	service.start_new_game(42)
	Playthrough.new(shell.context.content.story, service.session, artist_id, Playthrough.by_score(1)).run()
	service.session.visit(artist_id)
	shell.open(Routes.LOCATION, {"location": shell.context.world.location_of(artist_id).id}, true)
	await _wait(pace)
	await tap("談談簽約", "NextButton")
	await _read()
	await tap("談培養方向", "DirectionButton")
	await _read()
	var talks: ContractTalks = StateAccess.talks(service.session.state, artist_id)
	while talks.offer() < service.session.share_ceiling(artist_id) and service.session.counters_left(artist_id) > 0:
		await _offer(mini(10, service.session.share_ceiling(artist_id) - talks.offer()), "MoreButton")
	if concede:
		await _offer(10, "LessButton")
	await tap("接受", "AcceptButton")
	await _wait(pace)
	await tap("簽下合約", "SignButton")
	await _wait(pace)
	await tap("確認簽約", "NoticeConfirmButton")
	await _read()


## 人物能力頁面：什麼都不知道、試演揭露一項、切換刻度、簽約後六項全開，以及實際結算一週後的成長。
func inspect_profile(artist_id: String) -> void:
	var service: GameService = shell.context.service
	service.start_new_game(42)
	Scout.play(shell.context.content.story, service.session, artist_id, Story.MEET)
	# 隔天才有新的一段可以聊，聊過才能試演。
	service.session.end_day()
	service.session.visit(artist_id)
	for action: String in [Story.OBSERVE, Story.TALK]:
		Scout.play(shell.context.content.story, service.session, artist_id, action)
	shell.open(Routes.LOCATION, {"location": shell.context.world.location_of(artist_id).id}, true)
	await _wait(pace)
	await tap("人物資料", "ProfileButton")
	await tap("還不知道的能力", "AbilityTab")
	await _wait(pace)
	await tap("返回", "TopBar/BackButton")
	await tap("安排試演", "NextButton")
	await _read()
	await _wait(pace)
	await tap("情報", "NotesTab")
	await tap("能力", "AbilityTab")
	await _change_scale()
	Scout.deal(service.session, artist_id)
	shell.open(Routes.OFFICE, {}, true)
	await _wait(pace)
	await tap("旗下藝人", "ArtistButton")
	await _wait(pace * 2)
	await _change_scale()
	# 每週行程的畫面還沒有開放，這裡以正式規則結算一週。
	for slot: int in [0, 3, 6, 9]:
		service.session.set_slot(slot, "vocal" if artist_id == "mu" else "drama")
	service.session.commit_week(service.session.state.plan)
	service.session.close_report()
	shell.open(Routes.OFFICE, {}, true)
	await _wait(pace)
	await tap("一週後的藝人", "ArtistButton")
	await _wait(pace * 3)
	await tap("返回工作室", "TopBar/BackButton")


## 天賦頁籤：五項都不知道、試演得知一項、簽約得知兩項，以及實際練習兩週後發現的天賦。
func inspect_traits(artist_id: String) -> void:
	var service: GameService = shell.context.service
	service.start_new_game(TRAIT_SEEDS[artist_id])
	Scout.play(shell.context.content.story, service.session, artist_id, Story.MEET)
	service.session.end_day()
	service.session.visit(artist_id)
	for action: String in [Story.OBSERVE, Story.TALK]:
		Scout.play(shell.context.content.story, service.session, artist_id, action)
	shell.open(Routes.LOCATION, {"location": shell.context.world.location_of(artist_id).id}, true)
	await _wait(pace)
	await tap("人物資料", "ProfileButton")
	await _read_traits(2)
	await tap("返回", "TopBar/BackButton")
	await tap("安排試演", "NextButton")
	await _read()
	await _wait(pace)
	await _read_traits(2)
	Scout.deal(service.session, artist_id)
	shell.open(Routes.OFFICE, {}, true)
	await _wait(pace)
	await tap("旗下藝人", "ArtistButton")
	await _read_traits(3)
	# 每週行程的畫面還沒有開放，這裡以正式規則結算兩週。
	for week: int in 2:
		for slot: int in [0, 3, 6, 9]:
			service.session.set_slot(slot, "vocal" if artist_id == "mu" else "drama")
		service.session.commit_week(service.session.state.plan)
		service.session.close_report()
	shell.open(Routes.OFFICE, {}, true)
	await _wait(pace)
	await tap("兩週後的藝人", "ArtistButton")
	await _read_traits(TraitSet.CORES + TraitSet.POSITIVES + 1)
	await tap("能力", "AbilityTab")
	await _wait(pace * 2)
	await tap("返回工作室", "TopBar/BackButton")


## 依序點開前幾張卡片。
func _read_traits(count: int) -> void:
	await tap("天賦", "TraitTab")
	for index: int in count:
		await tap("第 %d 張卡片" % (index + 1), "Traits/Cards/TraitCard%d" % index)
		await _wait(pace)


func _change_scale() -> void:
	for button: String in ["HighButton", "LowButton", "AutoButton"]:
		await tap("切換刻度", button)
		await _wait(pace)


## 調整 amount 個百分點之後提出，並聽完回應。
func _offer(amount: int, button: String) -> void:
	@warning_ignore("integer_division")
	for step: int in amount / ContractRules.STEP:
		await tap("調整 5%", button)
	await tap("準備提出", "CounterButton")
	await _wait(pace)
	await tap("提出", "NoticeConfirmButton")
	await _read()


## 一路讀完，選項選第一個。每一句停久一點，影片才看得完台詞。
func _read() -> void:
	var normal: float = pace
	pace *= 2.2
	for line: int in 80:
		if shell.current_route() != Routes.DIALOGUE:
			break
		if shell.screen.get_node("%Choices").visible:
			await tap("回答", "Choices/%s" % shell.screen.get_node("%Choices").get_child(0).name)
		else:
			await tap("下一句", "AdvanceButton")
	pace = normal


## 由工作室出發，結束今天後回到工作室，可以重複執行。
func loop() -> void:
	await tap("工作室到地圖", "ExploreButton")
	await tap("選擇地點", "Pins/Pin_riverside")
	await tap("地圖到河岸廣場", "TravelButton")
	await tap("河岸廣場到對話", "TalkButton")
	await _talk()
	await tap("人物資料", "ProfileButton")
	await tap("返回河岸廣場", "TopBar/BackButton")
	await tap("返回地圖", "TopBar/BackButton")
	await tap("選擇地點", "Pins/Pin_theatre")
	await tap("地圖到小劇場", "TravelButton")
	await tap("返回地圖", "TopBar/BackButton")
	await tap("詢問結束今天", "EndDayButton")
	await tap("結束今天", "NoticeConfirmButton")


## 讀到第一個選擇，回答之後再聽兩句，然後按返回鍵離開。
func _talk() -> void:
	var choices: Node = shell.screen.get_node_or_null("%Choices")
	for line: int in 30:
		if shell.current_route() != Routes.DIALOGUE:
			return
		if choices.visible:
			await tap("回答", "Choices/%s" % choices.get_child(0).name)
			break
		await tap("對話下一句", "AdvanceButton")
	for line: int in 2:
		if shell.current_route() == Routes.DIALOGUE and not choices.visible:
			await tap("對話下一句", "AdvanceButton")
	if shell.current_route() == Routes.DIALOGUE:
		stepped.emit("返回鍵離開對話")
		shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _wait(pace)


func tap(label: String, button_name: String) -> void:
	var button: Control = shell.screen.get_node("%" + button_name)
	var at: Vector2 = button.get_global_rect().get_center()
	stepped.emit(label)
	if show_taps:
		_tap.position = at - _tap.size * 0.5
		_tap.modulate.a = 1.0
		create_tween().tween_property(_tap, "modulate:a", 0.0, 0.45)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event, true)
	await _wait(pace)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func finish() -> void:
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		SaveStore.new(SAVES).delete(slot)
	for path: String in [SAVES, SETTINGS, READ_LOG]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
