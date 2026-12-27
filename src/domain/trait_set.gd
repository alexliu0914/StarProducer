class_name TraitSet
extends RefCounted
## 一位人物這一局擁有的天賦與特質。開新遊戲時決定一次後寫入存檔，之後不再改變，因此複製狀態時直接共用。
## 玩家知道哪幾項記在 CandidateState.known_traits。

## 由舊存檔補上。
const FROM_OLD_SAVE: int = 0
const CORES: int = 2
const POSITIVES: int = 2

## 產生時的規則版本，見 Traits.generation。
var generation: int
var cores: Array[String] = []
var positives: Array[String] = []
var negative: String


func ids() -> Array[String]:
	var result: Array[String] = cores + positives
	result.append(negative)
	return result
