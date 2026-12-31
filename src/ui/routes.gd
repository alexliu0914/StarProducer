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
## 一週結算之後的週報。
const REPORT: StringName = &"report"
## 首月結束或破產。
const ENDING: StringName = &"ending"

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
	REPORT: "res://scenes/screens/report.tscn",
	ENDING: "res://scenes/screens/ending.tscn",
}


## 這一局目前的階段應該在哪個畫面。讀檔與執行一週之後都使用這裡，不各自判斷。有排到一半的行程時直接接著排。
static func for_progress(session: GameSession) -> StringName:
	match session.state.phase:
		GameState.Phase.REPORT:
			return REPORT
		GameState.Phase.FINISHED:
			return ENDING
		GameState.Phase.PLANNING:
			return OFFICE if session.current_plan().slots.is_empty() else SCHEDULE
	return OFFICE


## 看完週報之後的畫面。還有下一週時直接安排，不先回工作室。其他正式階段仍然優先。
## 只給週報使用：讀檔時空的行程仍由工作室開始，見 for_progress。
static func after_report(session: GameSession) -> StringName:
	return SCHEDULE if session.state.phase == GameState.Phase.PLANNING else for_progress(session)
