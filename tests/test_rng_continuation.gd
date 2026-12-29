extends SaveTestCase
## 主亂數離開初始狀態之後的存讀檔。
##
## 正式流程還沒有使用主亂數，它永遠停在初始狀態，因此讀檔時忘了還原狀態，只測正式流程看不出來。
## 這裡只在測試中主動抽取，正式流程沒有增加任何亂數消耗。

const SEEDS: Array[int] = [42, 0, -7, 9_223_372_036_854_775_807]


func _rolls(rng: SeededRng, count: int = 20) -> Array[int]:
	var values: Array[int] = []
	for index: int in count:
		values.append(rng.roll(1, 1_000_000))
	return values


func _service() -> GameService:
	return GameService.new(catalog(), SaveStore.new(directory))


## 以正式的開局、存檔與讀檔走一次。只留下磁碟上的檔案，等同重新啟動。
func _reload(service: GameService, slot: SaveStore.Slot, label: String) -> GameService:
	check_eq(service.save_game(slot).status, SaveResult.Status.SAVED, "%s 存檔" % label)
	var restarted: GameService = _service()
	check_eq(restarted.load_game(slot).status, LOADED, "%s 讀檔" % label)
	return restarted


func test_reloading_continues_the_sequence() -> void:
	for seed_value: int in SEEDS:
		for advanced: int in [1, 3, 10]:
			var label: String = "種子 %d 抽取 %d 次" % [seed_value, advanced]
			var service: GameService = _service()
			service.start_new_game(seed_value)
			var fresh: Dictionary = service.session.rng.to_save()
			_rolls(service.session.rng, advanced)
			check(service.session.rng.to_save()["rng_state"] != fresh["rng_state"], "%s：已離開初始狀態" % label)
			var restarted: GameService = _reload(service, ONE, label)
			check_eq(restarted.session.rng.to_save(), service.session.rng.to_save(), "%s：種子與狀態" % label)
			var expected: Array[int] = _rolls(service.session.rng)
			check_eq(_rolls(restarted.session.rng), expected, "%s：後續結果" % label)
			# 忘了還原狀態、只以種子重建時，會得到不同的結果，因此上面的比較一定會失敗。
			check(_rolls(SeededRng.new(seed_value)) != expected, "%s：只還原種子會被發現" % label)


## 探索、排程與週報各階段都一樣，包含每一種存檔槽與連續多次存讀檔。
func test_every_phase_and_slot_keeps_the_sequence() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	var unbroken: SeededRng = SeededRng.new(42)
	for stage: Array in [["探索", EXPLORE], ["簽約後", AUTO], ["排程", TWO], ["週報", THREE], ["下一週", AUTO]]:
		match stage[0]:
			"簽約後":
				Scout.sign(service.session, "mu")
			"排程":
				fill_week(service.session)
			"週報":
				service.session.commit_week(service.session.state.plan)
			"下一週":
				service.session.close_report()
		check_eq(_rolls(service.session.rng, 3), _rolls(unbroken, 3), "%s：正式流程沒有動用主亂數" % stage[0])
		service = _reload(service, stage[1], stage[0])
		check_eq(service.session.rng.to_save(), unbroken.to_save(), "%s：讀回後的狀態" % stage[0])
	check_eq(_rolls(service.session.rng), _rolls(unbroken), "最後仍然接續同一個序列")


## 玩家在確認視窗讀取時走的是另一個入口。
func test_a_confirmed_load_continues_the_sequence() -> void:
	var service: GameService = _service()
	service.start_new_game(42)
	_rolls(service.session.rng, 5)
	service.save_game(ONE)
	var expected: Array[int] = _rolls(service.session.rng)
	var restarted: GameService = _service()
	var shown: GameSession = restarted.inspect(ONE).session
	var result: GameService.ConfirmedLoad = restarted.load_confirmed(ONE, shown)
	check_eq(result.outcome, GameService.ConfirmedLoad.Outcome.LOADED, "確認後讀取")
	check_eq(_rolls(restarted.session.rng), expected, "接續原本的結果")
