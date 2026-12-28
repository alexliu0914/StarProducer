class_name GoldenScreens
extends RefCounted
## 記下每個畫面看得到的文字、按鈕狀態，以及有固定名稱的節點是否顯示。
##
## 每一行自成一筆並依字母排序，因此不受節點順序影響。沒有固定名稱的節點只記內容。
## 存檔時間依執行當下與時區改變，因此換成固定的記號。版面、顏色與圖片由其他測試檢查。

const TIME: String = "\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}"
const SIZE: Vector2i = Vector2i(1280, 720)
## 使用 ScreenGallery 的哪些畫面。寫死在這裡，日後新增展示用的畫面不影響對照。
const SHOWN: Array[String] = [
	"01-title", "01b-new-game-warning", "02-prologue", "03-office", "03b-settings", "03c-end-day",
	"03d-office-third-day", "04-city-map", "05-riverside", "05b-riverside-observed", "05c-riverside-ready", "06-theatre",
	"06b-theatre-talked", "07-dialogue-mu", "07b-dialogue-yuan", "07c-dialogue-choices", "07d-meet-mu", "07e-meet-yuan",
	"07f-studio-mu", "07g-mother-yuan", "07h-history", "07i-skip-read", "08-profile-mu-unknown", "08b-profile-mu-talked",
	"08c-profile-mu-auditioned", "08d-profile-yuan-auditioned", "08g-notes-mu-full", "08h-notes-yuan-full", "08i-radar-unknown", "08e-candidates-partial",
	"08f-candidates-ready", "09-audition-mu", "09b-audition-mu-reveal", "09c-audition-yuan-reveal", "09d-review-yuan", "10-invite-mu",
	"10b-terms-mu", "10c-terms-yuan", "10d-talks-mu", "10e-talks-raise", "10f-talks-concede", "10g-talks-yuan",
	"10h-talks-final", "10i-propose-confirm", "10j-concern-mu", "10k-direction-yuan", "10l-reply-countered", "10m-reply-broke",
	"10n-reopen", "10o-top-mu", "10p-top-yuan", "10q-talks-top", "10r-talks-old", "11-contract-mu",
	"11b-contract-yuan", "11c-contract-confirm", "11d-contract-risk", "11e-contract-yuan-risk", "11f-contract-top", "12-signed-mu",
	"12b-signed-yuan", "12c-autosave-failed", "13-office-mu", "13b-office-yuan", "13c-profile-signed", "13h-profile-yuan",
	"13i-profile-thousand", "13j-profile-grown", "13k-profile-forced", "08j-traits-unknown", "08k-traits-auditioned", "13m-traits-mu",
	"13n-traits-yuan", "13o-traits-learned", "13p-traits-legendary", "13q-traits-negative", "13l-profile-longest", "13d-empty-riverside",
	"13e-rival-place", "13f-rival-dialogue", "13g-rival-first-meeting", "14-saves", "14b-load-problems", "14c-recover-backup",
	"14d-recover-interrupted",
]
## ScreenGallery 沒有的局面：簽下另一位之後的對手、地圖、新人筆記，以及人物資料的每個頁籤。
const EXTRA: Array[String] = [
	"x-map-signed-mu", "x-map-signed-yuan", "x-candidates-signed-mu", "x-candidates-signed-yuan",
	"x-office-met-both", "x-place-own-yuan", "x-place-rival-mu", "x-saves-signed-mu", "x-saves-signed-yuan",
	"x-rival-mu-abilities", "x-rival-mu-notes", "x-rival-mu-traits", "x-rival-yuan-abilities", "x-rival-yuan-notes", "x-rival-yuan-traits",
	"x-notes-signed-mu", "x-notes-signed-yuan", "x-office-week-2", "x-office-finished", "x-rival-mu-abilities-week-2", "x-rival-yuan-abilities-week-2",
]

var gallery: ScreenGallery
var _viewport: SubViewport = SubViewport.new()
var _tree: SceneTree
## 準備好的存檔槽，路徑對應內容。
var _saves: Dictionary[String, PackedByteArray] = {}
var _time: RegEx = RegEx.create_from_string(TIME)


func _init(tree: SceneTree) -> void:
	_tree = tree
	_viewport.size = SIZE
	tree.root.add_child(_viewport)
	gallery = ScreenGallery.create(_viewport)
	for file: String in DirAccess.get_files_at(ScreenGallery.DIRECTORY):
		var path: String = ScreenGallery.DIRECTORY.path_join(file)
		_saves[path] = FileAccess.get_file_as_bytes(path)


static func names() -> Array[String]:
	var result: Array[String] = []
	result.append_array(SHOWN)
	result.append_array(EXTRA)
	return result


## 開啟畫面，等到內容排好後記下內容，以及開啟畫面之後遊戲的亂數。
## 每次都先還原存檔槽與已讀紀錄，因此與之前開過哪些畫面無關。
func capture(screen_name: String) -> Dictionary:
	_reset()
	if screen_name in EXTRA:
		_show_extra(screen_name)
	else:
		gallery.show(screen_name)
	await _tree.process_frame
	await _tree.process_frame
	var session: GameSession = gallery.shell.context.service.session
	return {"lines": lines_of(gallery.shell), "random": GoldenCapture.random(session.rng) if session else null}


func _reset() -> void:
	for file: String in DirAccess.get_files_at(ScreenGallery.DIRECTORY):
		DirAccess.remove_absolute(ScreenGallery.DIRECTORY.path_join(file))
	for path: String in _saves:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(_saves[path])
		file.close()
	if FileAccess.file_exists(ScreenGallery.READ_LOG_PATH):
		DirAccess.remove_absolute(ScreenGallery.READ_LOG_PATH)
	gallery.shell.context.read_log = ReadLog.new(ScreenGallery.READ_LOG_PATH)


func lines_of(root: Node) -> Array:
	var result: Array[String] = []
	## 沒有固定名稱的文字，依最近一個有固定名稱的上層合併，才看得出哪個數字屬於哪個項目。
	var groups: Dictionary[Node, PackedStringArray] = {}
	for node: Node in root.find_children("*", "Control", true, false):
		var control: Control = node as Control
		var id: String = _name_of(control)
		if not control.is_visible_in_tree():
			if control.unique_name_in_owner:
				result.append("隱藏 %s" % id)
			continue
		if control.unique_name_in_owner:
			result.append("顯示 %s" % id)
		if control is RadarChart:
			var chart: RadarChart = control as RadarChart
			for series: RadarChart.Series in chart.series:
				result.append("雷達圖 %s %s %s %s" % [RadarChart.Mode.find_key(chart.mode), series.label, JSON.stringify(series.values, "", true), "虛線" if series.is_dashed else "實線"])
			continue
		var text: String = _content_of(control)
		if text.is_empty():
			continue
		if id:
			result.append("%s%s" % [id, text])
			continue
		var owner: Node = control.get_parent()
		while _name_of(owner).is_empty():
			owner = owner.get_parent()
		if not groups.has(owner):
			groups[owner] = []
		groups[owner].append(text)
	for owner: Node in groups:
		result.append("%s：%s" % [_name_of(owner), "".join(groups[owner])])
	result.sort()
	return result


## 文字，或按鈕的文字與狀態。都沒有時為空字串。
func _content_of(control: Control) -> String:
	if control is BaseButton:
		var button: BaseButton = control as BaseButton
		return "[%s｜%s%s%s]" % [_masked((button as Button).text if button is Button else ""), "不可按" if button.disabled else "可按", "｜已選取" if button.button_pressed else "", _faded(control)]
	var text: String = ""
	if control is Label:
		text = (control as Label).text
	elif control is RichTextLabel:
		text = (control as RichTextLabel).get_parsed_text()
	return "「%s」%s" % [_masked(text), _faded(control)] if text else ""


func close() -> void:
	gallery.clean()
	_viewport.queue_free()


## 場景中標示為唯一的名稱以 % 開頭，再加上所在的元件，例如第幾張票根，直到畫面本身。
## 沒有標示的，加上各層名稱直到最近一個唯一的名稱。程式建立而沒有取名的節點，名稱每次不同，因此為空字串。
func _name_of(node: Node) -> String:
	if str(node.name).begins_with("@"):
		return ""
	if node == gallery.shell or node == gallery.shell.screen:
		return str(node.name)
	if node.unique_name_in_owner:
		return ("" if node.owner == gallery.shell.screen or node.owner == null else _name_of(node.owner) + "/") + "%" + node.name
	var above: Node = node.get_parent()
	while above and str(above.name).begins_with("@"):
		above = above.get_parent()
	return str(node.name) if above == null or above == gallery.shell or above == gallery.shell.screen else "%s/%s" % [_name_of(above), node.name]


## 畫面以透明度隱藏、但仍保留位置的內容。
func _faded(control: Control) -> String:
	var node: Node = control
	while node is Control:
		if (node as Control).modulate.a <= 0.0:
			return "｜透明"
		node = node.get_parent()
	return ""


func _masked(text: String) -> String:
	return _time.sub(text, "<時間>", true)


func _show_extra(screen_name: String) -> void:
	var shell: AppShell = gallery.shell
	var service: GameService = shell.context.service
	service.start_new_game(42)
	shell.context.history.clear()
	shell.context.radar_mode = RadarChart.Mode.AUTO
	gallery.store.delete(SaveStore.Slot.EXPLORE)
	var signed: String = "yuan" if screen_name.contains("-yuan") else "mu"
	# 對手的畫面：先完整認識這位，再簽下另一位。
	if screen_name.begins_with("x-rival-") or screen_name == "x-place-rival-mu":
		var rival: String = signed
		gallery.play(rival)
		gallery.sign_with("mu" if rival == "yuan" else "yuan")
		if screen_name == "x-place-rival-mu":
			shell.open(Routes.LOCATION, {"location": "riverside"})
			return
		# 旗下藝人的成長不可出現在對手的資料。
		if screen_name.ends_with("week-2"):
			_run_weeks(service, 1)
		shell.open(Routes.PROFILE, {"artist": rival})
		shell.screen.show_tab({"abilities": ProfileScreen.Tab.ABILITIES, "notes": ProfileScreen.Tab.NOTES, "traits": ProfileScreen.Tab.TRAITS}[screen_name.get_slice("-", 3)])
		return
	if screen_name == "x-office-met-both":
		gallery.play("mu", [Story.MEET, Story.TALK])
		gallery.play("yuan", [Story.MEET])
		shell.open(Routes.OFFICE, {}, true)
		return
	gallery.sign_with(signed)
	match screen_name.trim_suffix("-mu").trim_suffix("-yuan"):
		"x-map-signed":
			shell.open(Routes.CITY_MAP)
			shell.screen.select(shell.context.world.locations["theatre" if signed == "mu" else "riverside"])
		"x-candidates-signed":
			shell.open(Routes.CANDIDATES)
		"x-place-own":
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"x-saves-signed":
			service.save_game(SaveStore.Slot.MANUAL_3)
			shell.open(Routes.SAVES, {"saving": true})
		"x-notes-signed":
			shell.open(Routes.PROFILE, {"artist": signed})
			shell.screen.show_tab(ProfileScreen.Tab.NOTES)
		"x-office-week-2":
			_run_weeks(service, 1)
			shell.open(Routes.OFFICE, {}, true)
		"x-office-finished":
			_run_weeks(service, 4)
			shell.open(Routes.OFFICE, {}, true)


## 不寫入自動存檔，避免影響之後的畫面。
func _run_weeks(service: GameService, weeks: int) -> void:
	service.session.progressed.disconnect(service.autosave)
	GoldenScript.new(service.session, gallery.shell.context.content.story).manage("steady", false, weeks)
	service.session.progressed.connect(service.autosave)
