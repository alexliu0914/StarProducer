class_name Routes
extends RefCounted
## 畫面代號與場景。流程圖見 docs/SCREEN_FLOW.md。

const TITLE: StringName = &"title"
const PROLOGUE: StringName = &"prologue"
const OFFICE: StringName = &"office"
const CITY_MAP: StringName = &"city_map"
const LOCATION: StringName = &"location"
const DIALOGUE: StringName = &"dialogue"
const PROFILE: StringName = &"profile"
## 談判桌。
const TALKS: StringName = &"talks"
## 談妥之後的正式合約。
const CONTRACT: StringName = &"contract"
const CANDIDATES: StringName = &"candidates"
const SAVES: StringName = &"saves"
## 本週行程，包含選活動與連續填入。
const SCHEDULE: StringName = &"schedule"

const SCENES: Dictionary[StringName, String] = {
	TITLE: "res://scenes/title.tscn",
	PROLOGUE: "res://scenes/screens/prologue.tscn",
	OFFICE: "res://scenes/screens/office.tscn",
	CITY_MAP: "res://scenes/screens/city_map.tscn",
	LOCATION: "res://scenes/screens/location.tscn",
	DIALOGUE: "res://scenes/screens/dialogue.tscn",
	PROFILE: "res://scenes/screens/profile.tscn",
	TALKS: "res://scenes/screens/talks.tscn",
	CONTRACT: "res://scenes/screens/contract.tscn",
	CANDIDATES: "res://scenes/screens/candidates.tscn",
	SAVES: "res://scenes/screens/saves.tscn",
	SCHEDULE: "res://scenes/screens/schedule.tscn",
}
