extends SceneTree
## 開發用：以正式結算規則模擬每一種公司分成，以 Markdown 列出結果。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_contracts.gd

const SHARES: Array[int] = [25, 30, 35, 40, 45, 50, 55, 60]
## 每種經營方式的格子：打工、上課、排練。
const PLANS: Dictionary[String, Array] = {
	"全休息": [[], [], []],
	"最大工作量：6 份打工": [[0, 3, 6, 9, 12, 15], [], []],
	"混合：4 份打工、2 堂課": [[0, 3, 6, 9], [1, 4], []],
	"標準攻略：6 份打工、2 堂課、2 格排練": [[0, 3, 6, 9, 12, 15], [1, 4], [7, 10]],
}
const LONG_RUN: int = 260


func _initialize() -> void:
	for plan: String in PLANS:
		print("### %s\n|公司分成|每週淨額|四週後現金|四週內破產|長期（%d 週）|\n|---|---|---|---|---|" % [plan, LONG_RUN])
		for share: int in SHARES:
			var demo: GameSession = _play(share, PLANS[plan], 4)
			var first: WeekReport = demo.report(1)
			var long: GameSession = _play(share, PLANS[plan], LONG_RUN)
			print("|%d%%|%d|%d|%s|%s|" % [share, first.cash_end - first.cash_start, demo.state.cash, "是" if demo.is_bankrupt() else "否",
				"第 %d 週破產" % long.state.week if long.is_bankrupt() else "剩 %d 元" % long.state.cash])
	quit()


func _play(share: int, slots: Array, weeks: int) -> GameSession:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.share_percent = share
	catalog.final_week = weeks
	var session: GameSession = GameSession.new_game(catalog, 42)
	Scout.sign(session, "mu")
	while session.state.phase != GameState.Phase.FINISHED:
		for index: int in slots.size():
			for slot: int in slots[index]:
				session.set_slot(slot, ["shift", "vocal", "rehearse"][index])
		session.commit_week(session.state.plan)
		session.close_report()
	return session
