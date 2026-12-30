class_name GameState
extends RefCounted
## 一局遊戲的全部規則狀態。只由 GameSession 替換，畫面只能讀取。

enum Phase { SCOUTING, PLANNING, REPORT, FINISHED }

## 這一局的前提，開新遊戲或讀檔時決定，之後不變。
var frame: GameFrame
var phase: Phase = Phase.SCOUTING
var week: int = 1
## 開業準備期的第幾天。簽約後停在簽約那天。
var prep_day: int = 1
var cash: int
## 連續以負現金結束的週數。
var debt_weeks: int = 0
## 簽約前為 null。
var artist: ArtistState
## 加入競爭公司的新人。簽約前為空字串。
var rival_id: String
## 藝人 ID 對應玩家對他的了解，包含所有新人。
var candidates: Dictionary[String, CandidateState] = {}
var story: StoryProgress = StoryProgress.new()
var plan: WeekPlan = WeekPlan.new(1)
## 週次對應該週的 Array[LedgerEntry]。依週分頁，預覽與週報才不必走過整段歷史。
var ledger: Dictionary[int, Array] = {}


func copy() -> GameState:
	var other: GameState = GameState.new()
	# 前提無法修改，因此共用同一個。
	other.frame = frame
	other.phase = phase
	other.week = week
	other.prep_day = prep_day
	other.cash = cash
	other.debt_weeks = debt_weeks
	other.artist = artist.copy() if artist else null
	other.rival_id = rival_id
	for id: String in candidates:
		other.candidates[id] = candidates[id].copy()
	other.story = story.copy()
	other.plan = plan.copy()
	# 每一頁寫入後即唯讀，因此共用內容、只複製索引。
	other.ledger = ledger.duplicate()
	return other
