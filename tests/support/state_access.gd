class_name StateAccess
extends RefCounted
## 測試與開發工具讀寫遊戲狀態的共同入口。狀態的結構改變時只需要修改這裡，測試的斷言與預期值不變。
## 不可在這裡計算或修正數值，只能直接讀寫。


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
