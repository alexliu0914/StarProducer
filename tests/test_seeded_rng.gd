extends TestCase


func _rolls(rng: SeededRng, count: int) -> Array[int]:
	var values: Array[int] = []
	for index: int in count:
		values.append(rng.roll(1, 100))
	return values


func test_seed_42_matches_recorded_sequence() -> void:
	check_eq(_rolls(SeededRng.new(42), 8), [18, 29, 21, 16, 33, 57, 99, 4] as Array[int], "種子 42 的前八個結果")


func test_different_seeds_diverge() -> void:
	check(_rolls(SeededRng.new(42), 8) != _rolls(SeededRng.new(43), 8), "不同種子不應產生相同序列")


func test_resumes_after_json_round_trip() -> void:
	var original: SeededRng = SeededRng.new(9_223_372_036_854_775_807)
	_rolls(original, 5)
	var text: String = JSON.stringify(original.to_save())
	var restored: SeededRng = SeededRng.from_save(JSON.parse_string(text))
	check_eq(_rolls(restored, 20), _rolls(original, 20), "讀回後應接續相同序列")


func test_rejects_invalid_save() -> void:
	var invalid: Array[Dictionary] = [
		{},
		{"seed": "42"},
		{"seed": 42, "rng_state": "42"},
		{"seed": "abc", "rng_state": "42"},
	]
	for saved: Dictionary in invalid:
		check(SeededRng.from_save(saved) == null, "應拒絕 %s" % saved)
