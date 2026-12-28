class_name GoldenBaseline
extends RefCounted
## 執行固定的輸入，得到要與凍結結果比較的內容。tools/freeze_baseline.gd 與 test_baseline_*.gd 共用，
## 因此兩邊的輸入必定相同。預期結果只在凍結時寫入一次，見 docs/BASELINE.md。

## 開新遊戲的種子。包含負數、0 與標題畫面使用的毫秒數。
const SEEDS: Array[int] = [0, 1, 7, 13, 42, 99, 1234, 2026, 65535, 1700000000123, 1798000000123, 9223372036854775807, -5]
const PEOPLE: Array[String] = ["mu", "yuan"]
const SHARES: Array[int] = [50, 55, 60, 65, 70, 75, 80, 85]
## 可以立刻簽約的樣本，每位人物的每種分成各一份，由真實劇情與談判得到。
const READY: String = "schema_10_ready_%s_%d"
## 只走現金邊界，與分成無關，因此每位人物各一次。
const EDGE_SHARE: int = 70

var content: ContentLoader
var catalog: Catalog


func _init() -> void:
	content = ContentLoader.load_all()
	catalog = content.catalog


## 讀取一份原始樣本：解開外層、逐版升級並完整驗證。不合法時 session 為 null。
func load_sample(name: String) -> LoadResult:
	return load_bytes(Golden.sample_bytes(name))


func load_bytes(bytes: PackedByteArray) -> LoadResult:
	var envelope: SaveEnvelope = SaveEnvelope.unpack(bytes, SaveMigrations.CURRENT_SCHEMA)
	if envelope.status != LoadResult.Status.LOADED:
		return LoadResult.failed(envelope.status, envelope.error)
	return load_body(envelope.body, envelope.schema)


## 拒絕的結果以第 10 版的角度表示。舊版的損壞內容一律算升級失敗，與正式的 SaveStore 相同。
## 存檔版本提高之後，第 10 版也會變成舊版，只需要在這裡換回原本的「損壞」。
static func status_as_v10(status: LoadResult.Status, schema: int) -> String:
	if schema < SaveMigrations.CURRENT_SCHEMA and status == LoadResult.Status.DAMAGED:
		status = LoadResult.Status.MIGRATION_FAILED
	return LoadResult.Status.find_key(status)


func load_body(body: Dictionary, schema: int) -> LoadResult:
	var upgraded: Dictionary = upgrade(body, schema)
	if upgraded.is_empty():
		return LoadResult.failed(LoadResult.Status.MIGRATION_FAILED, "")
	return SaveCodec.decode(upgraded, catalog)


func upgrade(body: Dictionary, schema: int) -> Dictionary:
	return SaveMigrations.new().upgrade(body, schema)


## 讀檔之後再寫出的第 10 版內容，沿用原檔的時間與遊戲版本。
func written_v10(result: LoadResult) -> Dictionary:
	return as_v10(result.session, result.saved_at, result.game_version)


## 目前的遊戲以第 10 版的結構寫出的內容。所有對照都經過這裡，因此存檔版本提高之後，只需要在這裡加上投影。
static func as_v10(session: GameSession, saved_at: int, game_version: String) -> Dictionary:
	return Golden.normalized(SaveCodec.encode(session, saved_at, game_version))


## 只使用公開指令走完的經營：從可以簽約的存檔開始，簽約後經營四週。
func run(id: String, share: int, style: String) -> Array:
	if style == "alternate":
		var explorer: GoldenScript = GoldenScript.new(GameSession.new_game(catalog, 31), content.story)
		explorer.is_detailed = true
		explorer.alternate(id)
		explorer.court_and_sign(id)
		explorer.manage("steady")
		return _finish(explorer)
	var script: GoldenScript = GoldenScript.new(load_sample(READY % [id, share]).session, content.story)
	script.is_detailed = true
	script.seal(id)
	script.manage(style)
	return _finish(script)


## 要接著遊玩的樣本。可以立刻簽約的樣本已經由 run 走完，不重複。
static func continued_samples() -> Array[String]:
	return Golden.sample_names().filter(func(name: String) -> bool: return not name.begins_with("schema_10_ready"))


## 全部的經營方式，名稱對應 [人物, 分成, 行程]。
static func run_names() -> Dictionary[String, Array]:
	var result: Dictionary[String, Array] = {}
	for id: String in PEOPLE:
		for share: int in SHARES:
			for style: String in GoldenScript.PLANS:
				result["%s_%d_%s" % [id, share, style]] = [id, share, style]
		result["%s_%d_edge" % [id, EDGE_SHARE]] = [id, EDGE_SHARE, "edge"]
		# 分成最低的樣本也最快花光。
		result["%s_%d_lavish" % [id, SHARES[0]]] = [id, SHARES[0], "lavish"]
		# 由新遊戲開始，輪流拜訪兩位之後才談成，分成由談判決定。
		result["%s_alternate" % id] = [id, 0, "alternate"]
	return result


## 每一份樣本可以接著做的事。探索中的樣本對兩位人物各走一次。負債的樣本另外各走一次只打工與什麼都不做，才會有救回與破產。
func continuations(name: String) -> Dictionary:
	var result: Dictionary = {}
	var session: GameSession = load_sample(name).session
	if session.state.phase == GameState.Phase.SCOUTING:
		for id: String in PEOPLE:
			result["%s:%s" % [name, id]] = _continue_scouting(load_sample(name).session, id)
	else:
		var script: GoldenScript = GoldenScript.new(session, content.story)
		script.steps.append({"do": "load", "after": GoldenCapture.outline(session)})
		script.manage("varied", true)
		result[name] = _finish(script)
		if name.contains("_debt_"):
			for style: String in ["rescue", "idle"]:
				var other: GoldenScript = GoldenScript.new(load_sample(name).session, content.story)
				other.manage(style)
				result["%s:%s" % [name, style]] = _finish(other)
	return result


func _continue_scouting(session: GameSession, id: String) -> Array:
	var script: GoldenScript = GoldenScript.new(session, content.story)
	script.steps.append({"do": "load", "after": GoldenCapture.outline(session)})
	script.court_and_sign(id)
	script.manage("varied")
	return _finish(script)


## 確認結束後不能再改變任何內容，並記下最後的第 10 版存檔內容的指紋。
func _finish(script: GoldenScript) -> Array:
	script.try_everything()
	var steps: Array = script.finish()
	steps.append({"do": "save", "sha256": Golden.sha256(JSON.stringify(as_v10(script.session, 1, "0"), "", true).to_utf8_buffer())})
	return steps


## 開新遊戲當下的全部內容。
func new_game(seed_value: int) -> Dictionary:
	return GoldenCapture.full(GameSession.new_game(catalog, seed_value))


## 逐一判定 GoldenCases 的內容。結果經由正式的 SaveStore 解析，因此與玩家讀檔時相同，包含會不會保護原檔。
## 接受時另外記下讀檔後再寫出的第 10 版內容。
func judge_cases() -> Dictionary:
	var store: SaveStore = SaveStore.new("user://golden_unused")
	var result: Dictionary = {}
	for case: Array in GoldenCases.all():
		var built: Dictionary = GoldenCases.build(case)
		var loaded: LoadResult = store._parse(SaveEnvelope.pack(built["schema"], built["body"]), catalog, "")
		result[case[0]] = {"kind": case[1], "sample": case[2], "status": status_as_v10(loaded.status, built["schema"]), "written": written_v10(loaded) if loaded.session else null}
	return result


## 自動改壞的底稿。
const DAMAGED: Array[String] = [
	"schema_1_scouting", "schema_1_signed", "schema_2", "schema_3_signed", "schema_4_signed_30", "schema_5_finished", "schema_6_finished", "schema_7_report", "schema_8_report", "schema_9_report",
	"schema_10_talks_mu", "schema_10_rival_known_mu", "schema_10_report_yuan",
]


## 每一種損壞的判定：全部幾種、各種拒絕的原因各幾種，以及仍被接受的項目與讀到的內容的指紋。
func judge_damage() -> Dictionary:
	var result: Dictionary = {}
	for name: String in DAMAGED:
		result[name] = judge_damage_of(name)
	return result


func judge_damage_of(name: String) -> Dictionary:
	var envelope: SaveEnvelope = SaveEnvelope.unpack(Golden.sample_bytes(name), SaveMigrations.CURRENT_SCHEMA)
	var accepted: Dictionary = {}
	var rejected: Dictionary = {}
	var total: Array[int] = [0]
	GoldenCases.damage(envelope.body, envelope.schema == 10, func(where: String, body: Dictionary) -> void:
		total[0] += 1
		var loaded: LoadResult = load_body(body, envelope.schema)
		if loaded.session:
			accepted[where] = Golden.sha256(JSON.stringify(written_v10(loaded), "", true).to_utf8_buffer()).left(16)
		else:
			var status: String = status_as_v10(loaded.status, envelope.schema)
			rejected[status] = rejected.get(status, 0) + 1)
	return {"total": total[0], "rejected": rejected, "accepted": accepted}
