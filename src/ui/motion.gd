class_name Motion
extends RefCounted
## 所有轉場的時間都在這裡。畫面只說明要做哪一種切換，不自行決定秒數。

enum Kind {
	## 由標題進入遊戲。
	START,
	## 由工作室進入地圖。
	EXPLORE,
	## 由地圖抵達一個地點。
	ARRIVE,
	## 由地點進入對話。
	TALK,
	## 人物資料等細看的畫面。
	DETAIL,
	## 返回上一個畫面。
	BACK,
	## 結束今天，淡暗再亮起。
	END_DAY,
	## 對話途中換到另一個地點，只有背景改變。
	PLACE,
	## 設定與一般彈窗。
	WINDOW,
	## 其他切換。
	OTHER,
}

## 整段轉場的毫秒數。
const MSEC: Dictionary[Kind, int] = {
	Kind.START: 350,
	Kind.EXPLORE: 220,
	Kind.ARRIVE: 250,
	Kind.TALK: 150,
	Kind.DETAIL: 150,
	Kind.BACK: 150,
	Kind.END_DAY: 450,
	Kind.PLACE: 250,
	Kind.WINDOW: 120,
	Kind.OTHER: 220,
}
## 切換後至少這麼久不接受操作，關閉動畫時也一樣。連點的第二下才不會落在新畫面上。
const GUARD_MSEC: int = 200

## 測試與截圖用：沒有動畫，也不等待。
var instant: bool = false

var _settings: SettingsStore


func _init(settings: SettingsStore) -> void:
	_settings = settings


## 動畫秒數。設定為關閉時是 0，代表立即完成。
func seconds(kind: Kind) -> float:
	return 0.0 if instant or not _settings.soft_transitions else MSEC[kind] / 1000.0


func guard_msec() -> int:
	return 0 if instant else GUARD_MSEC


static func between(from: StringName, to: StringName) -> Kind:
	if to in [Routes.PROFILE, Routes.CANDIDATES, Routes.TALKS, Routes.CONTRACT, Routes.SAVES, Routes.SCHEDULE, Routes.REPORT, Routes.ENDING]:
		return Kind.DETAIL
	if from == Routes.SCHEDULE:
		return Kind.BACK
	if from in [Routes.TITLE, Routes.PROLOGUE]:
		return Kind.START
	match to:
		Routes.CITY_MAP:
			return Kind.EXPLORE
		Routes.LOCATION:
			return Kind.ARRIVE if from == Routes.CITY_MAP else Kind.BACK
		Routes.DIALOGUE:
			# 第一次造訪時直接遇見對方，也算抵達。
			return Kind.ARRIVE if from == Routes.CITY_MAP else Kind.TALK
	return Kind.OTHER
