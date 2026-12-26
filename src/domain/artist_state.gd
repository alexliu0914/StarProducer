class_name ArtistState
extends RefCounted
## 已簽約藝人的可變狀態。

var id: String
var abilities: Dictionary[String, int] = {}
var fatigue: int = 0


static func from_catalog(artist: Catalog.Artist) -> ArtistState:
	var state: ArtistState = ArtistState.new()
	state.id = artist.id
	state.abilities = artist.abilities.duplicate()
	return state


func copy() -> ArtistState:
	var other: ArtistState = ArtistState.new()
	other.id = id
	other.abilities = abilities.duplicate()
	other.fatigue = fatigue
	return other
