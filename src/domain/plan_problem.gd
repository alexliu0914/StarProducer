class_name PlanProblem
extends RefCounted
## 行程中不符合排程限制的一格。與 SAVE-005C 共用，契約見 docs/P1.4B-QUERIES.md。

var slot: int
## 這一格排的行程。可能是已經不存在的 ID，此時 Catalog.name_of 為空字串。
var action_id: String
## UNKNOWN_ACTION、EVENT_ONLY、NOT_OPEN、WEEKLY_LIMIT 其中之一。
var reason: GameSession.Outcome
