class_name GameState
extends RefCounted
## 一局遊戲的全部規則狀態。只由 GameSession 替換，畫面只能讀取。

enum Phase { SCOUTING, PLANNING, REPORT, FINISHED }

var phase: Phase = Phase.SCOUTING
var week: int = 1
var cash: int
## 連續以負現金結束的週數。
var debt_weeks: int = 0
## 簽約前為 null。
var artist: ArtistState
var plan: WeekPlan = WeekPlan.new(1)
var ledger: Array[LedgerEntry] = []


func copy() -> GameState:
	var other: GameState = GameState.new()
	other.phase = phase
	other.week = week
	other.cash = cash
	other.debt_weeks = debt_weeks
	other.artist = artist.copy() if artist else null
	other.plan = plan.copy()
	# 紀錄建立後不再修改，因此共用內容、只複製清單。
	other.ledger = ledger.duplicate()
	return other
