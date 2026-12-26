class_name ArtistState
extends RefCounted
## 已簽約藝人的可變狀態。

var id: String
var abilities: Dictionary[String, int] = {}
var fatigue: int = 0
var contract: Contract


static func from_catalog(artist: Catalog.Artist, signed: Contract) -> ArtistState:
	var state: ArtistState = ArtistState.new()
	state.id = artist.id
	state.abilities = artist.abilities.duplicate()
	state.contract = signed
	return state


func copy() -> ArtistState:
	var other: ArtistState = ArtistState.new()
	other.id = id
	other.abilities = abilities.duplicate()
	other.fatigue = fatigue
	# 合約簽下後不再修改，因此直接共用。
	other.contract = contract
	return other
