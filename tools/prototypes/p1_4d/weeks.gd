extends RefCounted
## 示範的兩週，全部由正式規則一週一週玩出來，不直接改數值，也不寫入存檔。
## good：第 1 週，口才升級、歌藝多排一堂。hard：三週都沒有打工，第 3 週首次負債，而且大部分的課停掉。

const Demo = preload("res://tools/prototypes/p1_4/demo.gd")
const GOOD: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "speech_basics": [1, 7, 13], "vocal": [4, 10, 16, 19], "idea_sparks": [18]}
const HARD: Dictionary[String, Array] = {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]}


static func begin(context: UiContext, kind: String) -> void:
	context.service.start_new_game(Demo.SEED)
	var session: GameSession = context.service.session
	# 原型不可寫入存檔，因此中斷自動存檔。
	session.progressed.disconnect(context.service.autosave)
	session.explored.disconnect(context.service._on_explored)
	Scout.sign(session, Demo.ARTIST, 60)
	for week: int in 1 if kind == "good" else 3:
		if week > 0:
			session.close_report()
		var wanted: Dictionary[String, Array] = GOOD if kind == "good" else HARD
		for id: String in wanted:
			for slot: int in wanted[id]:
				session.set_slot(slot, id)
		if session.commit_week(session.current_plan()) != GameSession.Outcome.OK:
			push_error("示範行程不合法")
