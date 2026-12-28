class_name Baseline
extends RefCounted
## 基準角色：原始企劃的固定能力，江沐禾歌藝 320、演技 180，許知遠相反，上限 900 與 500。其餘四項取範圍的中間值。天賦不影響歌藝與演技。
## 只供 docs/02-Rules.md 的手算樣例與需要固定數字的測試使用。正式新遊戲一律隨機產生，見 test_abilities.gd。

const PATH: String = "res://tests/fixtures/baseline_potential.json"
const APTITUDE: String = "promising"
## 只影響舞藝、魅力、口才與創作，因此歌藝與演技課程的倍率是 100%，等同沒有天賦。
const CORES: Array[String] = ["writing_spark", "quick_wit"]
const POSITIVES: Array[String] = ["ideas", "camera_ease"]
const NEGATIVE: String = "stiff"


static func new_game(catalog: Catalog, seed_value: int = 42) -> GameSession:
	var session: GameSession = GameSession.new_game(catalog, seed_value)
	apply(session)
	return session


## 必須在簽約前套用。
static func apply(session: GameSession) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	for id: String in data:
		var potential: Potential = Potential.new()
		potential.generation = session.catalog.abilities.generation
		potential.aptitude = APTITUDE
		for ability: String in Abilities.IDS:
			potential.start[ability] = int(data[id]["start"][ability])
			potential.caps[ability] = int(data[id]["caps"][ability])
		StateAccess.set_potential(session.state, id, potential)
		var traits: TraitSet = TraitSet.new()
		traits.generation = session.catalog.traits.generation
		traits.cores = CORES.duplicate()
		traits.positives = POSITIVES.duplicate()
		traits.negative = NEGATIVE
		StateAccess.set_traits(session.state, id, traits)
