class_name SaveTestCase
extends TestCase
## 存檔測試的共用工具。每項測試使用自己的目錄，結束後刪除。

const ROOT: String = "user://test_saves"
const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const ONE: SaveStore.Slot = SaveStore.Slot.MANUAL_1
const TWO: SaveStore.Slot = SaveStore.Slot.MANUAL_2
const THREE: SaveStore.Slot = SaveStore.Slot.MANUAL_3
const EXPLORE: SaveStore.Slot = SaveStore.Slot.EXPLORE
const LOADED: LoadResult.Status = LoadResult.Status.LOADED

var directory: String = ROOT.path_join(str(Time.get_ticks_usec()))
var store: SaveStore = SaveStore.new(directory)


func tear_down() -> void:
	if not DirAccess.dir_exists_absolute(directory):
		return
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	DirAccess.remove_absolute(ROOT)


func catalog(starting_cash: int = 60000, final_week: int = 4) -> Catalog:
	var result: Catalog = ContentLoader.load_catalog().catalog
	result.starting_cash = starting_cash
	result.final_week = final_week
	return result


## 多了第三位固定人物的資料。既有的存檔在這套資料下都讀不出來（必須提高格式版本才能新增人物），
## 用來準備「規則改變後受保護」的檔案。這套資料自己開始的遊戲可以正常存讀。
func other_rules() -> Catalog:
	var content: Catalog = catalog()
	var third: Catalog.Artist = Catalog.Artist.new()
	third.id = "third"
	third.name = "第三位"
	third.age = 20
	third.template = content.artists["mu"].template
	third.core_traits = content.artists["mu"].core_traits.duplicate()
	content.artists["third"] = third
	content.people.persons["third"] = content.people.persons["mu"]
	return content


func new_session(content: Catalog = catalog(), artist_id: String = "mu") -> GameSession:
	var session: GameSession = Baseline.new_game(content, 42)
	Scout.sign(session, artist_id)
	return session


## 排入一週固定行程：六份打工、兩堂主課、兩格排練。
func fill_week(session: GameSession) -> void:
	var lesson: String = "vocal" if session.state.artist.id == "mu" else "drama"
	for slot: int in [0, 3, 6, 9, 12, 15]:
		session.set_slot(slot, "shift")
	for slot: int in [1, 4]:
		session.set_slot(slot, lesson)
	for slot: int in [7, 10]:
		session.set_slot(slot, "rehearse")


## 以固定行程推進到指定週次的排程階段。
func session_at(week: int, content: Catalog = catalog(), artist_id: String = "mu") -> GameSession:
	var session: GameSession = new_session(content, artist_id)
	while session.state.week < week:
		fill_week(session)
		session.commit_week(session.state.plan)
		session.close_report()
	return session


## 每一種可存檔的局面。
func sample_sessions() -> Dictionary[String, GameSession]:
	var samples: Dictionary[String, GameSession] = {}
	samples["未簽約"] = Baseline.new_game(catalog(), 42)
	var story: Story = Stories.classic()
	samples["只遇見一位"] = Baseline.new_game(catalog(), 42)
	Scout.play(story, samples["只遇見一位"], "yuan", Story.MEET)
	samples["兩位都試演過"] = Baseline.new_game(catalog(), 42)
	Scout.audition(story, samples["兩位都試演過"], "mu")
	Scout.audition(story, samples["兩位都試演過"], "yuan")
	Scout.play(story, samples["兩位都試演過"], "mu", Story.INVITE, ["later"])
	samples["完整劇情後簽約"] = Baseline.new_game(catalog(), 42)
	Scout.audition(story, samples["完整劇情後簽約"], "yuan")
	Scout.deal(samples["完整劇情後簽約"], "yuan")
	Scout.play(story, samples["完整劇情後簽約"], "yuan", Story.SIGNED)
	samples["談判中"] = Baseline.new_game(catalog(), 42)
	Scout.agree(samples["談判中"], "mu")
	samples["談判中"].hear_terms("mu")
	samples["談判中"].propose("mu", 45, 2)
	samples["談判結束"] = Baseline.new_game(catalog(), 42)
	Scout.agree(samples["談判結束"], "yuan", 30)
	samples["談判結束"].end_talks("yuan")
	samples["以 55% 簽約"] = Baseline.new_game(catalog(), 42)
	Scout.sign(samples["以 55% 簽約"], "yuan", 55)
	fill_week(samples["以 55% 簽約"])
	samples["以 55% 簽約"].commit_week(samples["以 55% 簽約"].state.plan)
	samples["歌手排程中"] = session_at(3)
	fill_week(samples["歌手排程中"])
	samples["演員排程中"] = session_at(2, catalog(), "yuan")
	samples["不完整草稿"] = session_at(2)
	samples["不完整草稿"].set_slot(20, "vocal")
	samples["週報"] = session_at(2)
	fill_week(samples["週報"])
	samples["週報"].commit_week(samples["週報"].state.plan)
	samples["被迫休息的週報"] = new_session(catalog(1000))
	for slot: int in [0, 1, 2]:
		samples["被迫休息的週報"].set_slot(slot, "vocal")
	samples["被迫休息的週報"].commit_week(samples["被迫休息的週報"].state.plan)
	samples["疲勞過高的週報"] = new_session()
	for slot: int in WeekPlan.SLOT_COUNT:
		# 六項能力輪流，才不會先用完每週堂數。
		samples["疲勞過高的週報"].set_slot(slot, ["vocal", "drama", "rhythm_basics", "posture", "speech_basics", "idea_sparks"][slot % 6])
	samples["疲勞過高的週報"].commit_week(samples["疲勞過高的週報"].state.plan)
	samples["門檻不足與到達上限的週報"] = new_session()
	samples["門檻不足與到達上限的週報"].state.candidates["mu"].potential.caps["act"] = 190
	for slot: int in 3:
		samples["門檻不足與到達上限的週報"].set_slot(slot, ["pop_singing", "drama", "drama"][slot])
	samples["每週堂數用完的週報"] = new_session()
	for slot: int in [0, 1, 3, 4, 6]:
		samples["每週堂數用完的週報"].set_slot(slot, "vocal")
	samples["每週堂數用完的週報"].commit_week(samples["每週堂數用完的週報"].state.plan)
	samples["門檻不足與到達上限的週報"].commit_week(samples["門檻不足與到達上限的週報"].state.plan)
	samples["正常結束"] = session_at(4)
	finish(samples["正常結束"])
	samples["負債救援期"] = new_session(catalog(5000))
	rest_one_week(samples["負債救援期"])
	samples["破產"] = new_session(catalog(5000))
	finish(samples["破產"])
	return samples


func rest_one_week(session: GameSession) -> void:
	session.commit_week(session.state.plan)
	session.close_report()


## 以全休息推進到結束。
func finish(session: GameSession) -> void:
	while session.state.phase != GameState.Phase.FINISHED:
		rest_one_week(session)


## 前一版的正式格式：第 10 版，沒有 frame。升級的流程以它和正式的升級步驟驗證。
const OLDER_SCHEMA: int = 10


## 把一局遊戲寫成第 10 版。只適用於以第 10 版的前提（60000、4、1）開始的遊戲，其他的前提第 10 版無法表示。
func older_bytes(session: GameSession) -> PackedByteArray:
	var body: Dictionary = SaveCodec.encode(session, 1000, "0.0.1")
	body.erase("frame")
	return SaveEnvelope.pack(OLDER_SCHEMA, body)


## 使用正式升級步驟的存檔槽，可以換掉檔案操作來注入錯誤。
func older_store(files: SaveFiles = SaveFiles.new()) -> SaveStore:
	return SaveStore.new(directory, files)


## 換成第 7 版以前的公式會有的結果：每堂 12 點，疲勞達 50 時 6 點，沒有能力階段、天賦與零頭。用來核對舊存檔。
func as_legacy(session: GameSession) -> GameSession:
	var artist: ArtistState = session.state.artist
	var potential: Potential = session.state.candidates[artist.id].potential
	artist.abilities = potential.start.duplicate()
	for ability: String in artist.rests:
		artist.rests[ability] = 0
	for week: int in session.state.ledger:
		for entry: LedgerEntry in session.state.ledger[week]:
			if not entry.stat:
				continue
			entry.ability_before = artist.abilities[entry.stat]
			entry.ability_after = mini(entry.ability_before + (6 if entry.fatigue_before >= 50 else 12), potential.caps[entry.stat])
			artist.abilities[entry.stat] = entry.ability_after
			entry.formula = LedgerEntry.Formula.LEGACY
			entry.gain = 0
			entry.stage = 0
			entry.effect = 100
			entry.condition = 0
			entry.crossed = []
			entry.rest = 0
	return session


## 走訪所有腳本變數，得到可比較的完整內容。新增欄位會自動納入比較。
func dump(value: Variant) -> Variant:
	if value is Object:
		var fields: Dictionary = {}
		for field: Dictionary in (value as Object).get_property_list():
			if field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				fields[field["name"]] = dump((value as Object).get(field["name"]))
		return fields
	if value is Array:
		return (value as Array).map(dump)
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value:
			result[key] = dump(value[key])
		return result
	return value


func dump_session(session: GameSession) -> Dictionary:
	return {"state": dump(session.state), "rng": session.rng.to_save()}


func check_same(actual: GameSession, expected: GameSession, label: String) -> void:
	if actual == null:
		check(false, "%s：沒有讀到遊戲" % label)
		return
	var left: Dictionary = dump_session(actual)
	var right: Dictionary = dump_session(expected)
	check(left == right, "%s：狀態不同\n實際 %s\n預期 %s" % [label, str(left).left(600), str(right).left(600)])


func read_bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func write_bytes(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func write_text(path: String, text: String) -> void:
	write_bytes(path, text.to_utf8_buffer())


## 存檔內容經過 JSON 轉換後的樣子。
func body_of(session: GameSession) -> Dictionary:
	return JSON.parse_string(JSON.stringify(SaveCodec.encode(session, 1000, "0.0.1")))
