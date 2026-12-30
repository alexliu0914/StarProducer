extends SaveTestCase
## 存檔槽、備份、版本與中斷恢復。

const SAVED: SaveResult.Status = SaveResult.Status.SAVED
const RECOVERED: LoadResult.Status = LoadResult.Status.RECOVERED
const GARBAGE: String = "{\"schema\":1,\"checksum\":\"壞掉"

## 只供讀檔，不可修改。
var _content: Catalog = catalog()


## 存入指定週次的遊戲，回傳該檔案內容。
func _bytes_at(week: int) -> PackedByteArray:
	var scratch: SaveStore = SaveStore.new(directory.path_join("scratch"))
	check_eq(scratch.save(AUTO, session_at(week)).status, SAVED, "準備第 %d 週存檔" % week)
	var bytes: PackedByteArray = read_bytes(scratch.path(AUTO))
	scratch.delete(AUTO)
	DirAccess.remove_absolute(directory.path_join("scratch"))
	return bytes


func _week(slot: SaveStore.Slot = ONE) -> int:
	var result: LoadResult = store.load_slot(slot, _content)
	return result.session.state.week if result.session else 0


func _text_with_schema(schema: int, body: Dictionary) -> String:
	return SaveEnvelope.pack(schema, body).get_string_from_utf8()


func test_save_and_load_every_situation() -> void:
	var samples: Dictionary[String, GameSession] = sample_sessions()
	for label: String in samples:
		# 各局面的開局現金不同。換了規則之後，上一份存檔會受到保護而不能覆寫，因此每次使用空的槽。
		store.delete(ONE)
		var saved: SaveResult = store.save(ONE, samples[label])
		check_eq(saved.status, SAVED, "%s：%s" % [label, saved.detail])
		var loaded: LoadResult = store.load_slot(ONE, samples[label].catalog)
		check_eq(loaded.status, LOADED, label)
		check_same(loaded.session, samples[label], label)
		check(loaded.saved_at > 1700000000, "記錄存檔時間")
		check_eq(loaded.game_version, ProjectSettings.get_setting("application/config/version"), "記錄遊戲版本")


func test_slots_are_independent() -> void:
	var slots: Array[SaveStore.Slot] = [AUTO, ONE, TWO, THREE, SaveStore.Slot.EXPLORE]
	check_eq(SaveStore.Slot.size(), slots.size(), "自動槽、三個手動槽與探索槽")
	for index: int in slots.size():
		check_eq(store.load_slot(slots[index], catalog()).status, LoadResult.Status.EMPTY, "尚未使用的存檔槽")
		# 正式遊戲只有四週，第五個槽放第 1 週。
		store.save(slots[index], session_at(index % 4 + 1))
	for index: int in slots.size():
		check_eq(_week(slots[index]), index % 4 + 1, "存檔槽 %d" % index)
	store.save(ONE, session_at(4))
	write_text(store.path(TWO), GARBAGE)
	check_eq(store.delete(THREE), OK, "刪除")
	check_eq([_week(AUTO), _week(ONE), _week(TWO), _week(THREE), _week(SaveStore.Slot.EXPLORE)], [1, 4, 0, 0, 1], "只影響指定的槽")


func test_previous_save_becomes_the_backup() -> void:
	for week: int in [1, 2, 3]:
		store.save(ONE, session_at(week))
	var files: PackedStringArray = DirAccess.get_files_at(directory)
	check_eq(files.size(), 2, "只留下正式檔與備份：%s" % files)
	DirAccess.remove_absolute(store.path(ONE))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.status, RECOVERED, "正式檔遺失時使用備份")
	check_eq(result.source, LoadResult.Source.BACKUP, "來源")
	check_eq(result.session.state.week, 2, "備份為上一次存檔")


func test_damaged_main_file_recovers_from_backup() -> void:
	var good: PackedByteArray = _bytes_at(3)
	var flipped: PackedByteArray = good.duplicate()
	var target: int = good.get_string_from_utf8().find("\"seed\":\"42\"") + 8
	flipped[target] = "7".unicode_at(0)
	var damaged: Dictionary[String, PackedByteArray] = {
		"空白檔": PackedByteArray(),
		"只有空白字元": "  \n".to_utf8_buffer(),
		"不是 JSON": "hello".to_utf8_buffer(),
		"JSON 但不是存檔": "{}".to_utf8_buffer(),
		"截斷一個位元組": good.slice(0, good.size() - 1),
		"截斷一半": good.slice(0, good.size() / 2),
		"只剩檔頭": good.slice(0, 30),
		"尾端多出資料": good + "x".to_utf8_buffer(),
		"改動一個字元": flipped,
		"非 UTF-8 內容": PackedByteArray([255, 254, 0, 1]),
		"版本號多出零": good.get_string_from_utf8().replace("\"schema\":%d," % SaveMigrations.CURRENT_SCHEMA, "\"schema\":0%d," % SaveMigrations.CURRENT_SCHEMA).to_utf8_buffer(),
		"整檔為零": PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]),
	}
	for label: String in damaged:
		write_bytes(store.path(ONE), damaged[label])
		write_bytes(store.path(ONE, SaveStore.BACKUP), _bytes_at(2))
		var result: LoadResult = store.load_slot(ONE, catalog())
		check_eq(result.status, RECOVERED, label)
		check_eq(result.source, LoadResult.Source.BACKUP, label)
		check(not result.errors.is_empty(), "%s：說明原因" % label)
		check_eq(result.session.state.week if result.session else 0, 2, label)
		check_eq(read_bytes(store.path(ONE)), damaged[label], "%s：讀檔不改檔案" % label)

		write_bytes(store.path(ONE, SaveStore.BACKUP), damaged[label])
		result = store.load_slot(ONE, catalog())
		check_eq(result.status, LoadResult.Status.DAMAGED, "%s：兩份都損壞" % label)
		check(result.session == null, "%s：不提供遊戲" % label)
		check_eq(store.save(ONE, session_at(4)).status, SAVED, "%s：仍可存入新進度" % label)
		check_eq(_week(), 4, "%s：新進度可讀" % label)


func test_damage_after_a_successful_save_is_noticed_by_the_next_save() -> void:
	store.save(ONE, session_at(1))
	store.save(ONE, session_at(2))
	var backup: PackedByteArray = read_bytes(store.path(ONE, SaveStore.BACKUP))
	var damaged: PackedByteArray = read_bytes(store.path(ONE))
	damaged[200] = damaged[200] ^ 1
	write_bytes(store.path(ONE), damaged)
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "存檔")
	check_eq(read_bytes(store.path(ONE, SaveStore.BACKUP)), backup, "已驗證的紀錄不可套用到損壞的內容")
	check_eq(read_bytes(store.path(ONE, SaveStore.DAMAGED)), damaged, "損壞檔另外保留")


func test_saving_over_a_damaged_file_keeps_the_good_backup() -> void:
	write_text(store.path(ONE), GARBAGE)
	var backup: PackedByteArray = _bytes_at(2)
	write_bytes(store.path(ONE, SaveStore.BACKUP), backup)
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "存檔")
	check_eq(_week(), 3, "新的正式檔")
	check_eq(read_bytes(store.path(ONE, SaveStore.BACKUP)), backup, "損壞檔不可取代備份")
	check_eq(read_bytes(store.path(ONE, SaveStore.DAMAGED)), GARBAGE.to_utf8_buffer(), "損壞檔另外保留")


func test_newer_schema_is_never_replaced_or_bypassed() -> void:
	var newer: Array[String] = [
		_text_with_schema(SaveMigrations.CURRENT_SCHEMA + 1, {"anything": [1, 2]}),
		"{\"schema\":%d,\"checksum\":\"different future layout" % (SaveMigrations.CURRENT_SCHEMA + 1),
		"{\"schema\":999,\"whatever\":true}",
	]
	for text: String in newer:
		for suffix: String in ["", SaveStore.BACKUP]:
			_arrange({"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: _bytes_at(2)})
			write_text(store.path(ONE, suffix), text)
			var result: LoadResult = store.load_slot(ONE, catalog())
			check_eq(result.status, LoadResult.Status.NEWER_SCHEMA, "新版存檔")
			check(result.session == null, "不回退到較舊的進度")
			var files: PackedStringArray = DirAccess.get_files_at(directory)
			check_eq(store.save(ONE, session_at(3)).status, SaveResult.Status.PROTECTED, "拒絕覆寫")
			check_eq(DirAccess.get_files_at(directory), files, "沒有新增或刪除檔案")
			check_eq(read_bytes(store.path(ONE, suffix)), text.to_utf8_buffer(), "原檔不變")
	check_eq(store.delete(ONE), OK, "玩家可以明確刪除")
	check_eq(store.save(ONE, session_at(3)).status, SAVED, "刪除後可再使用")


func test_incompatible_catalog_is_protected() -> void:
	store.save(ONE, session_at(2))
	store.save(ONE, session_at(3))
	var before: PackedByteArray = read_bytes(store.path(ONE))
	var updated: Catalog = catalog()
	updated.version = 2
	check_eq(store.load_slot(ONE, updated).status, LoadResult.Status.INCOMPATIBLE_CATALOG, "內容版本不同")
	check_eq(store.save(ONE, new_session(updated)).status, SaveResult.Status.PROTECTED, "拒絕覆寫")
	check_eq(read_bytes(store.path(ONE)), before, "原檔不變")


## 升級的流程以第 10 版與正式的升級步驟驗證，見 SaveTestCase.older_bytes。
func test_migrates_an_older_schema_in_memory() -> void:
	var expected: GameSession = session_at(2)
	var fixture: PackedByteArray = older_bytes(expected)
	store = older_store()
	write_bytes(store.path(ONE), fixture)
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.errors, PackedStringArray(), "遷移")
	check_eq(result.status, LOADED, "遷移後可讀")
	check_eq(result.schema, OLDER_SCHEMA, "記得原本的格式")
	check_same(result.session, expected, "補上前提，其餘不變")
	check_eq(read_bytes(store.path(ONE)), fixture, "讀檔不改原檔")
	check_eq(store.save(ONE, result.session).status, SAVED, "之後以新版存檔")
	check(read_bytes(store.path(ONE)).get_string_from_utf8().begins_with("{\"schema\":%d," % SaveMigrations.CURRENT_SCHEMA), "以目前版本寫入")
	check_eq(read_bytes(store.path(ONE, SaveStore.BACKUP)), fixture, "舊版檔案成為備份")
	check_same(store.load_slot(ONE, catalog()).session, expected, "再次讀取")


func test_failed_migration_leaves_everything_untouched() -> void:
	var fixture: PackedByteArray = older_bytes(session_at(2))
	var broken: Dictionary[String, Callable] = {
		"步驟回報失敗": func(_body: Dictionary) -> Dictionary: return {},
		"遷移結果不合法": func(body: Dictionary) -> Dictionary: return body,
	}
	for label: String in broken:
		store = SaveStore.new(directory, SaveFiles.new(), SaveMigrations.new({OLDER_SCHEMA: broken[label]}))
		write_bytes(store.path(ONE), fixture)
		write_bytes(store.path(ONE, SaveStore.BACKUP), _bytes_at(2))
		var result: LoadResult = store.load_slot(ONE, catalog())
		check_eq(result.status, LoadResult.Status.MIGRATION_FAILED, label)
		check(result.session == null, "%s：不回退到其他進度" % label)
		check_eq(store.save(ONE, session_at(3)).status, SaveResult.Status.PROTECTED, "%s：拒絕覆寫" % label)
		check_eq(read_bytes(store.path(ONE)), fixture, "%s：原檔不變" % label)
	# 沒有對應的步驟不是升級失敗：這個版本已經不再支援。
	store = SaveStore.new(directory, SaveFiles.new(), SaveMigrations.new({}))
	write_bytes(store.path(ONE), fixture)
	check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.RETIRED_SCHEMA, "沒有對應步驟")
	check_eq(store.save(ONE, session_at(3)).status, SaveResult.Status.PROTECTED, "沒有對應步驟：拒絕覆寫")
	check_eq(read_bytes(store.path(ONE)), fixture, "沒有對應步驟：原檔不變")


## 舊格式的原檔在第一次存檔前另外保留，連續存檔與刪除存檔槽都不會讓它消失。
func test_the_original_old_file_is_kept_forever() -> void:
	var original: PackedByteArray = older_bytes(Baseline.new_game(catalog(), 42))
	store = older_store()
	write_bytes(store.path(ONE), original)
	var session: GameSession = store.load_slot(ONE, catalog()).session
	check_eq(DirAccess.get_files_at(directory).size(), 1, "只讀取時不產生任何檔案")
	for repeat: int in 3:
		session.end_day()
		check_eq(store.save(ONE, session).status, SAVED, "第 %d 次存檔" % (repeat + 1))
	check(read_bytes(store.path(ONE, SaveStore.BACKUP)) != original, "備份已經換成新的進度")
	store.delete(ONE)
	var kept: PackedStringArray = DirAccess.get_files_at(directory)
	check_eq(kept.size(), 1, "只留下一份原檔 %s" % ", ".join(kept))
	check(kept[0].contains(".v%d." % OLDER_SCHEMA) and read_bytes(directory.path_join(kept[0])) == original, "內容與原檔完全相同")
	check_eq(store.load_slot(ONE, catalog()).status, LoadResult.Status.EMPTY, "保留的原檔不會被當成目前進度")


## 讀取舊的探索存檔後直接簽約，中途沒有任何探索存檔。自動清除探索槽時，原檔仍要保留。
func test_signing_right_after_upgrading_keeps_the_original() -> void:
	var exploring: GameSession = Baseline.new_game(catalog(), 42)
	Scout.agree(exploring, "mu", 60)
	var original: PackedByteArray = older_bytes(exploring)
	store = older_store()
	write_bytes(store.path(EXPLORE), original)
	var service: GameService = GameService.new(catalog(), store)
	check_eq(service.load_game(EXPLORE).status, LOADED, "讀取舊格式的探索")
	check_eq(service.session.sign_artist("mu", 60), GameSession.Outcome.OK, "直接簽約")
	check_eq(service.inspect(EXPLORE).status, LoadResult.Status.EMPTY, "探索槽已清除")
	check(service.inspect(AUTO).session.is_signed("mu"), "進度在自動槽")
	check(Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.begins_with("explore.json.v") and read_bytes(directory.path_join(file)) == original), "原檔仍在")


## 原檔保留不下來時不可寫入，舊檔維持原樣。
func test_nothing_is_written_when_the_original_cannot_be_kept() -> void:
	var original: PackedByteArray = older_bytes(Baseline.new_game(catalog(), 42))
	write_bytes(store.path(ONE), original)
	var session: GameSession = older_store().load_slot(ONE, catalog()).session
	var kept: Callable = func() -> bool:
		return Array(DirAccess.get_files_at(directory)).any(func(file: String) -> bool: return file.contains(".v%d." % OLDER_SCHEMA) and read_bytes(directory.path_join(file)) == original)
	for mode: FaultyFiles.Mode in [FaultyFiles.Mode.ERROR, FaultyFiles.Mode.CRASH, FaultyFiles.Mode.TORN_CRASH, FaultyFiles.Mode.SILENT]:
		for fail_at: int in range(1, 30):
			write_bytes(store.path(ONE), original)
			var status: SaveResult.Status = older_store(FaultyFiles.new(mode, fail_at)).save(ONE, session).status
			var archived: bool = kept.call()
			check(archived or read_bytes(store.path(ONE)) == original or read_bytes(store.path(ONE, SaveStore.BACKUP)) == original, "模式 %d 第 %d 次操作失敗後原檔仍在" % [mode, fail_at])
			check(archived or status != SAVED, "模式 %d 第 %d 次：沒有保留原檔就不可回報成功" % [mode, fail_at])
			# 斷電可能留下寫到一半的原檔，下一次正常存檔必須把它補完整。
			if read_bytes(store.path(ONE)) == original:
				check_eq(older_store().save(ONE, session).status, SAVED, "模式 %d 第 %d 次之後重試" % [mode, fail_at])
				check(kept.call(), "模式 %d 第 %d 次之後，原檔完整保留" % [mode, fail_at])
			for file: String in DirAccess.get_files_at(directory):
				DirAccess.remove_absolute(directory.path_join(file))


func test_migrations_run_in_order_from_any_version() -> void:
	var steps: Dictionary[int, Callable] = {
		1: func(body: Dictionary) -> Dictionary: return {"trail": body["trail"] + "1"},
		2: func(body: Dictionary) -> Dictionary: return {"trail": body["trail"] + "2"},
	}
	var migrations: SaveMigrations = SaveMigrations.new(steps)
	var original: Dictionary = {"trail": ""}
	check_eq(migrations.upgrade(original, 1, 3), {"trail": "12"}, "1 到 3")
	check_eq(migrations.upgrade(original, 2, 3), {"trail": "2"}, "2 到 3")
	check_eq(migrations.upgrade(original, 3, 3), {"trail": ""}, "已是目標版本")
	check_eq(migrations.upgrade(original, 1, 4), {}, "缺少步驟視為失敗")
	var in_place: SaveMigrations = SaveMigrations.new({1: func(body: Dictionary) -> Dictionary:
		body["trail"] = "changed"
		return body})
	check_eq(in_place.upgrade(original, 1, 2), {"trail": "changed"}, "步驟可直接修改內容")
	check_eq(original, {"trail": ""}, "不修改輸入")


## 由第 1 版的正式樣本升級而成的第 10 版存檔：舊公式的帳本與當時的遊戲逐欄相同。
func test_reads_progress_that_began_in_schema_1() -> void:
	write_bytes(store.path(ONE), read_bytes("res://tests/fixtures/saves/schema_10_from_1.json"))
	var result: LoadResult = store.load_slot(ONE, catalog())
	check_eq(result.errors, PackedStringArray(), "讀取")
	var expected: GameSession = as_legacy(session_at(2))
	expected.set_slot(20, "vocal")
	expected.state.candidates["mu"].add(CandidateState.Mark.OBSERVED)
	expected.state.candidates["mu"].revealed["sing"] = true
	expected.state.candidates["yuan"].add(CandidateState.Mark.MET)
	# 當時補上的潛力照存檔的內容，這裡只比較其餘部分。
	for id: String in expected.state.candidates:
		expected.state.candidates[id].potential = result.session.state.candidates[id].potential
	for ability: String in ["dance", "charm", "speech", "create"]:
		expected.state.artist.abilities[ability] = result.session.state.candidates["mu"].potential.start[ability]
	# 依序升級到第 3 版時補上的內容。
	for id: String in ["mu", "yuan"]:
		expected.state.candidates[id].relationship.start["familiarity"] = {"mu": 30, "yuan": 5}[id]
		expected.state.candidates[id].visits.append(1)
	expected.state.candidates["mu"].facts["had_offer"] = true
	for node: String in ["mu_first_end", "mu_again_close", "mu_audition_end", "yuan_first_end"]:
		expected.state.story.read[node] = 1
	# 升級到第 4 版：合約維持公司 40%，沒有談判紀錄。
	for candidate: CandidateState in expected.state.candidates.values():
		candidate.talks = ContractTalks.new()
	# 當時補上的天賦照存檔的內容。
	for id: String in expected.state.candidates:
		expected.state.candidates[id].traits = result.session.state.candidates[id].traits
		expected.state.candidates[id].known_traits = result.session.state.candidates[id].known_traits.duplicate()
	expected.state.candidates["mu"].relationship.start = {"trust": 25, "preference": 30, "respect": 35, "familiarity": 30, "affinity": 30, "wariness": 60}
	check_same(result.session, expected, "內容")
	check_eq(result.game_version, "0.0.1", "遊戲版本")


func test_illegal_state_is_not_written() -> void:
	store.save(ONE, session_at(2))
	var before: PackedByteArray = read_bytes(store.path(ONE))
	var broken: GameSession = session_at(3)
	broken.state.cash += 1
	check_eq(store.save(ONE, broken).status, SaveResult.Status.INVALID_STATE, "與帳本不符的狀態")
	check_eq(read_bytes(store.path(ONE)), before, "正式檔不變")
	check_eq(DirAccess.get_files_at(directory).size(), 1, "沒有殘留暫存檔")


## 暫時被鎖住的檔案可能是最新進度。若改讀舊備份，之後的存檔會把它擠掉。
func test_unreadable_file_is_never_replaced_by_an_older_one() -> void:
	var newest: PackedByteArray = _bytes_at(3)
	var older: PackedByteArray = _bytes_at(2)
	# [說明, 檔案配置, 讀不到的是第幾次讀取]
	var layouts: Array[Array] = [
		["正式檔", {"": newest, SaveStore.BACKUP: older}, 1],
		["只剩完整的新檔", {SaveStore.TEMPORARY: newest}, 1],
		["新檔與備份", {SaveStore.TEMPORARY: newest, SaveStore.BACKUP: older}, 1],
		["正式檔損壞時的備份", {"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: newest}, 2],
	]
	for layout: Array in layouts:
		_arrange(layout[1])
		var before: Dictionary = _all_files()
		var locked: FaultyFiles = FaultyFiles.new(FaultyFiles.Mode.ERROR, layout[2])
		var result: LoadResult = SaveStore.new(directory, locked).load_slot(ONE, _content)
		check_eq(result.status, LoadResult.Status.UNREADABLE, "讀不到%s" % layout[0])
		check(result.session == null, "%s：不提供較舊的進度" % layout[0])
		locked = FaultyFiles.new(FaultyFiles.Mode.ERROR, layout[2])
		check_eq(SaveStore.new(directory, locked).save(ONE, session_at(4)).status, SaveResult.Status.PROTECTED, "%s：不覆寫" % layout[0])
		check_eq(_all_files(), before, "%s：檔案不變" % layout[0])
		check_eq(_week(), 3, "%s：解除鎖定後可讀" % layout[0])


func test_corrupt_schema_number_is_damage_not_a_newer_save() -> void:
	var schema: String = str(SaveMigrations.CURRENT_SCHEMA)
	for index: int in schema.length():
		for digit: String in "0123456789".split(""):
			if digit == schema[index]:
				continue
			var bytes: PackedByteArray = _bytes_at(3)
			bytes[10 + index] = digit.unicode_at(0)
			_arrange({"": bytes, SaveStore.BACKUP: _bytes_at(2)})
			var result: LoadResult = store.load_slot(ONE, _content)
			check_eq([result.status, result.source], [RECOVERED, LoadResult.Source.BACKUP], "版本號第 %d 位被改成 %s" % [index + 1, digit])


## 在每一種檔案配置下，讓每一次檔案操作各失敗一次。
func test_any_failed_or_interrupted_step_keeps_a_playable_save() -> void:
	var one: PackedByteArray = _bytes_at(1)
	var two: PackedByteArray = _bytes_at(2)
	var three: PackedByteArray = _bytes_at(3)
	var garbage: PackedByteArray = GARBAGE.to_utf8_buffer()
	var torn: PackedByteArray = three.slice(0, three.size() / 2)
	# [說明, 檔案配置, 存檔前可讀到的週次]
	var layouts: Array[Array] = [
		["空槽", {}, 0],
		["只有正式檔", {"": two}, 2],
		["正式檔與備份", {"": two, SaveStore.BACKUP: one}, 2],
		["正式檔損壞", {"": garbage, SaveStore.BACKUP: two}, 2],
		["備份損壞", {"": two, SaveStore.BACKUP: garbage}, 2],
		["只有備份", {SaveStore.BACKUP: two}, 2],
		["兩份都損壞", {"": garbage, SaveStore.BACKUP: garbage}, 0],
		["曾中斷於移走備份後", {"": two, SaveStore.PREVIOUS: one, SaveStore.TEMPORARY: three}, 2],
		["曾中斷於移走正式檔後", {SaveStore.BACKUP: two, SaveStore.PREVIOUS: one, SaveStore.TEMPORARY: three}, 3],
		["曾中斷於清理前", {"": three, SaveStore.BACKUP: two, SaveStore.PREVIOUS: one}, 3],
		["曾中斷於寫入中", {"": two, SaveStore.BACKUP: one, SaveStore.TEMPORARY: torn}, 2],
		["首次存檔寫入中斷", {SaveStore.TEMPORARY: torn}, 0],
		["正式檔損壞但新檔完整", {"": garbage, SaveStore.BACKUP: two, SaveStore.TEMPORARY: three}, 3],
	]
	var next: GameSession = session_at(4)
	var faults: int = 0
	for layout: Array in layouts:
		for mode: FaultyFiles.Mode in FaultyFiles.Mode.values():
			var fail_at: int = 1
			while true:
				var label: String = "%s／%s 第 %d 步" % [layout[0], FaultyFiles.Mode.keys()[mode], fail_at]
				_arrange(layout[1])
				check_eq(_week(), layout[2], label + "：前置狀態")
				var files: FaultyFiles = FaultyFiles.new(mode, fail_at)
				var outcome: SaveResult.Status = SaveStore.new(directory, files).save(ONE, next).status
				var saved: bool = outcome == SAVED
				check(outcome != SaveResult.Status.INVALID_STATE, label + "：檔案錯誤不可說成遊戲狀態錯誤")
				check(not files.overwrote_by_rename, label + "：不可改名覆蓋既有檔案")
				var week: int = _week()
				if saved:
					check_eq(week, 4, label + "：回報成功就必須讀得到")
				elif mode == FaultyFiles.Mode.ERROR:
					check_eq(week, layout[2], label + "：回報失敗就維持原進度")
				else:
					check(week in [layout[2], 4], "%s：讀到第 %d 週" % [label, week])
				if not files.was_triggered():
					check(saved, label + "：沒有錯誤時必須成功")
					break
				faults += 1
				check_eq(store.save(ONE, next).status, SAVED, label + "：之後可再存檔")
				check_eq(_week(), 4, label + "：再存檔後")
				check(not FileAccess.file_exists(store.path(ONE, SaveStore.TEMPORARY)), label + "：清理暫存檔")
				check(not FileAccess.file_exists(store.path(ONE, SaveStore.PREVIOUS)), label + "：清理舊備份")
				if layout[2] > 0:
					DirAccess.remove_absolute(store.path(ONE))
					check(_week() >= layout[2], label + "：仍有不早於原進度的備份")
				fail_at += 1
	check(faults > 200, "實際注入 %d 次錯誤" % faults)


func test_failed_save_restores_both_previous_files() -> void:
	var one: PackedByteArray = _bytes_at(1)
	var two: PackedByteArray = _bytes_at(2)
	var fail_at: int = 1
	while true:
		_arrange({"": two, SaveStore.BACKUP: one})
		var files: FaultyFiles = FaultyFiles.new(FaultyFiles.Mode.ERROR, fail_at)
		if SaveStore.new(directory, files).save(ONE, session_at(3)).status == SAVED:
			if not files.was_triggered():
				break
		else:
			check_eq(read_bytes(store.path(ONE)), two, "第 %d 步失敗後的正式檔" % fail_at)
			check_eq(read_bytes(store.path(ONE, SaveStore.BACKUP)), one, "第 %d 步失敗後的備份" % fail_at)
		fail_at += 1
	check(fail_at > 8, "涵蓋 %d 個步驟" % fail_at)


func test_failed_save_puts_a_damaged_file_back() -> void:
	for layout: Dictionary in [{"": GARBAGE.to_utf8_buffer()}, {"": GARBAGE.to_utf8_buffer(), SaveStore.BACKUP: _bytes_at(2)}]:
		var fail_at: int = 1
		while true:
			_arrange(layout)
			var before: Dictionary = _all_files()
			var files: FaultyFiles = FaultyFiles.new(FaultyFiles.Mode.ERROR, fail_at)
			if SaveStore.new(directory, files).save(ONE, session_at(3)).status == SAVED:
				break
			check_eq(_all_files(), before, "第 %d 步失敗後檔案回到原樣" % fail_at)
			fail_at += 1
		check(fail_at > 4, "涵蓋 %d 個步驟" % fail_at)


func test_delete_interrupted_midway_never_revives_an_older_save() -> void:
	for fail_at: int in range(1, 8):
		_arrange({"": _bytes_at(3), SaveStore.BACKUP: _bytes_at(2), SaveStore.PREVIOUS: _bytes_at(1)})
		SaveStore.new(directory, FaultyFiles.new(FaultyFiles.Mode.CRASH, fail_at)).delete(ONE)
		check(_week() in [0, 3], "第 %d 步中斷後不會出現舊進度" % fail_at)


func _all_files() -> Dictionary:
	var contents: Dictionary = {}
	for file: String in DirAccess.get_files_at(directory):
		contents[file] = read_bytes(directory.path_join(file))
	return contents


func _arrange(layout: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	for suffix: String in layout:
		write_bytes(store.path(ONE, suffix), layout[suffix])
