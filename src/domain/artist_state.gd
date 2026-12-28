class_name ArtistState
extends RefCounted
## 已簽約藝人的可變狀態。

var id: String
var abilities: Dictionary[String, int] = {}
## 每項能力還不足 1 點的成長，以百萬分之一點為單位。不可顯示給玩家。
var rests: Dictionary[String, int] = {}
var fatigue: int = 0
var contract: Contract
## 對公司的認同，0 到 100。簽約時結算一次後保存，不可顯示給玩家，也不影響簽約前的評價。
var loyalty: int


static func begin(artist_id: String, potential: Potential, signed: Contract, signed_loyalty: int) -> ArtistState:
	var state: ArtistState = ArtistState.new()
	state.id = artist_id
	state.abilities = potential.start.duplicate()
	for ability: String in state.abilities:
		state.rests[ability] = 0
	state.contract = signed
	state.loyalty = signed_loyalty
	return state


func copy() -> ArtistState:
	var other: ArtistState = ArtistState.new()
	other.id = id
	other.abilities = abilities.duplicate()
	other.rests = rests.duplicate()
	other.fatigue = fatigue
	# 合約簽下後不再修改，因此直接共用。
	other.contract = contract
	other.loyalty = loyalty
	return other
