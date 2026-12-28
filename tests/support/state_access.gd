class_name StateAccess
extends RefCounted
## 測試與開發工具讀寫遊戲狀態的共同入口。狀態的結構改變時只需要修改這裡，測試的斷言與預期值不變。
## 不可在這裡計算或修正數值，只能直接讀寫。
##
## 日後重構時，測試與對照工具中只有這裡與 GoldenCapture 可以跟著狀態的結構修改。

const MET: CandidateState.Mark = CandidateState.Mark.MET
const OBSERVED: CandidateState.Mark = CandidateState.Mark.OBSERVED
const TALKED: CandidateState.Mark = CandidateState.Mark.TALKED
const AUDITIONED: CandidateState.Mark = CandidateState.Mark.AUDITIONED


## 已簽約的藝人。簽約前為 null。
static func artist(state: GameState) -> ArtistState:
	return state.artist


static func rival_id(state: GameState) -> String:
	return state.rival_id


static func cash(state: GameState) -> int:
	return state.cash


static func set_cash(state: GameState, value: int) -> void:
	state.cash = value


static func debt_weeks(state: GameState) -> int:
	return state.debt_weeks


## 一位人物在這一局的先天條件。
static func potential(state: GameState, id: String) -> Potential:
	return state.candidates[id].potential


## 只供測試指定先天條件，必須在簽約前使用。
static func set_potential(state: GameState, id: String, value: Potential) -> void:
	state.candidates[id].potential = value


static func traits(state: GameState, id: String) -> TraitSet:
	return state.candidates[id].traits


static func set_traits(state: GameState, id: String, value: TraitSet) -> void:
	state.candidates[id].traits = value


## 玩家對這位人物的了解：標記、揭露、已知天賦、拜訪、情報、關係與談判。
static func knowledge(state: GameState, id: String) -> CandidateState:
	return state.candidates[id]


static func talks(state: GameState, id: String) -> ContractTalks:
	return state.candidates[id].talks


static func relationship(state: GameState, id: String) -> RelationshipState:
	return state.candidates[id].relationship


## 名冊上所有人物的 ID。
static func people(state: GameState) -> Array[String]:
	return state.candidates.keys()
