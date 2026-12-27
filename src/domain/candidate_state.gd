class_name CandidateState
extends RefCounted
## 玩家對一位新人的了解。可簽約、已簽約與已入敵方由 GameSession 推導，不在此重複記錄。

enum Mark { MET, OBSERVED, TALKED, AUDITIONED }

## 存檔與劇情資料使用的固定代號。
const MARK_IDS: Dictionary[Mark, String] = {
	Mark.MET: "met",
	Mark.OBSERVED: "observed",
	Mark.TALKED: "talked",
	Mark.AUDITIONED: "auditioned",
}
## 必須先達成的標記。觀察與交談沒有先後。
const REQUIRES: Dictionary[Mark, Mark] = {
	Mark.OBSERVED: Mark.MET,
	Mark.TALKED: Mark.MET,
	Mark.AUDITIONED: Mark.TALKED,
}

var marks: Dictionary[Mark, bool] = {}
## 這一局的先天條件，開新遊戲時決定。
var potential: Potential
var traits: TraitSet
## 玩家已經知道的天賦，依得知的先後。
var known_traits: Dictionary[String, bool] = {}
## 還不知道的天賦已經在訓練中發揮作用幾次。
var trait_progress: Dictionary[String, int] = {}
## 已揭露的能力。數值一律由 potential 或已簽約的藝人取得。
var revealed: Dictionary[String, bool] = {}
## 拜訪過的日期，為準備期第幾天。同一天只記一次，由早到晚。
var visits: Array[int] = []
## 已得知的情報 ID，文字在人格資料。
var facts: Dictionary[String, bool] = {}
var relationship: RelationshipState = RelationshipState.new()
var talks: ContractTalks = ContractTalks.new()


func has(mark: Mark) -> bool:
	return marks.has(mark)


## 重複加入沒有效果。連同先決條件一起補上，因此不會出現「試演過卻沒見過」。
func add(mark: Mark) -> void:
	if REQUIRES.has(mark):
		add(REQUIRES[mark])
	marks[mark] = true


func copy() -> CandidateState:
	var other: CandidateState = CandidateState.new()
	other.marks = marks.duplicate()
	other.potential = potential
	other.traits = traits
	other.known_traits = known_traits.duplicate()
	other.trait_progress = trait_progress.duplicate()
	other.revealed = revealed.duplicate()
	other.visits = visits.duplicate()
	other.facts = facts.duplicate()
	other.relationship = relationship.copy()
	other.talks = talks.copy()
	return other
