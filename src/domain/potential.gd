class_name Potential
extends RefCounted
## 一位人物在這一局的先天條件。開新遊戲時決定一次後寫入存檔，之後不再改變，因此複製狀態時直接共用。
## 上限與資質一律不可顯示給玩家。

## 由舊存檔補上，不是由完整的產生規則決定。
const FROM_OLD_SAVE: int = 0

## 產生時的規則版本，見 Abilities.generation。
var generation: int
## 隱藏資質的 ID。
var aptitude: String
var start: Dictionary[String, int] = {}
var caps: Dictionary[String, int] = {}
