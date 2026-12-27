class_name ContractTalks
extends RefCounted
## 與一位新人談合約的經過。只追加、不修改，目前提案與剩餘次數都由經過推導，
## 因此離開、換日或讀檔都無法讓次數回復。規則在 ContractRules。

enum Kind {
	## 對方開出條件，重新開始計算次數。
	OPENED,
	## 玩家聽完了這次的條件，之後直接回到談判桌。
	HEARD,
	## 接受玩家提高的分成。
	ACCEPTED,
	## 願意往上談，但先要玩家說明多拿的部分用在哪裡。
	ASKED_WHY,
	## 太高了，改提一個折衷的數字。
	COUNTERED,
	## 太高了，維持原本的條件。
	HELD,
	## 高得離譜，明顯不高興。
	STRAINED,
	## 失去耐心，談判破裂。
	BROKE,
	## 玩家主動讓利。
	CONCEDED,
	## 關係變差，對方收回一部分條件。
	LOWERED,
	## 玩家結束談判。
	ENDED,
	## 破裂或結束之後重新接觸。
	REOPENED,
}

## 存檔與劇情資料使用的固定代號。
const KIND_IDS: Dictionary[Kind, String] = {
	Kind.OPENED: "opened",
	Kind.HEARD: "heard",
	Kind.ACCEPTED: "accepted",
	Kind.ASKED_WHY: "asked_why",
	Kind.COUNTERED: "countered",
	Kind.HELD: "held",
	Kind.STRAINED: "strained",
	Kind.BROKE: "broke",
	Kind.CONCEDED: "conceded",
	Kind.LOWERED: "lowered",
	Kind.ENDED: "ended",
	Kind.REOPENED: "reopened",
}
## 對玩家反提案的回應。前六種會用掉一次有效反提案，讓利不會。
const REPLIES: Array[Kind] = [Kind.ACCEPTED, Kind.ASKED_WHY, Kind.COUNTERED, Kind.HELD, Kind.STRAINED, Kind.BROKE, Kind.CONCEDED]


class Move extends RefCounted:
	## 準備期第幾天。
	var day: int
	var kind: Kind
	## 玩家要求的公司分成。不是玩家的提案時為 0。
	var asked: int
	## 這一步之後，對方同意的公司分成。
	var offer: int

	func _init(move_day: int, move_kind: Kind, move_offer: int, move_asked: int = 0) -> void:
		day = move_day
		kind = move_kind
		offer = move_offer
		asked = move_asked


## 依發生順序。寫入後不再修改。
var moves: Array[Move] = []
## 目前這一輪使用的條款 ID，見 People.Terms。還沒談過時為空字串。
var terms: String = ""
## 談過的最高接受上限。只有上限高於它時才會重新開價，不可顯示給玩家。
var basis: int = 0


func is_started() -> bool:
	return not moves.is_empty()


## 破裂或結束之後，還沒重新接觸。
func is_closed() -> bool:
	return is_started() and moves[-1].kind in [Kind.BROKE, Kind.ENDED]


func is_open() -> bool:
	return is_started() and not is_closed()


## 對方目前同意的公司分成。還沒談過時為 0。
func offer() -> int:
	return moves[-1].offer if is_started() else 0


## 這一輪最初的報價。
func opening() -> int:
	var index: int = _round_start()
	return moves[index].offer if index >= 0 else 0


## 第幾次開價，從 1 起算。
func rounds() -> int:
	return moves.reduce(func(total: int, move: Move) -> int: return total + int(move.kind == Kind.OPENED), 0)


## 這一輪到目前為止的經過，包含開價。
func this_round() -> Array[Move]:
	var index: int = _round_start()
	return moves.slice(index) if index >= 0 else [] as Array[Move]


## 最近一次對玩家提案的回應。沒有時為 null。
func last_reply() -> Move:
	var index: int = moves.rfind_custom(func(move: Move) -> bool: return move.kind in REPLIES)
	return moves[index] if index >= 0 else null


## earlier 的每一步這裡都有，而且之後沒有走上不同的路。
func continues(earlier: ContractTalks) -> bool:
	if earlier.moves.size() > moves.size():
		return false
	for index: int in earlier.moves.size():
		var mine: Move = moves[index]
		var other: Move = earlier.moves[index]
		if [mine.day, mine.kind, mine.offer, mine.asked] != [other.day, other.kind, other.offer, other.asked]:
			return false
	return true


func copy() -> ContractTalks:
	var other: ContractTalks = ContractTalks.new()
	# 每一步寫入後不再修改，因此共用內容、只複製索引。
	other.moves = moves.duplicate()
	other.basis = basis
	other.terms = terms
	return other


func _round_start() -> int:
	return moves.rfind_custom(func(move: Move) -> bool: return move.kind == Kind.OPENED)
