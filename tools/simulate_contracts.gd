extends SceneTree
## 開發用：以正式結算規則模擬素人合約的八種公司分成，輸出 Markdown。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_contracts.gd -- 輸出.md

const SHARES: Array[int] = [50, 55, 60, 65, 70, 75, 80, 85]
const WEEKS: int = 4
const LONG_RUN: int = 260
## 每種經營方式的格子：打工、上課、排練。打工每週最多 6 次。
const PLANS: Dictionary[String, Array] = {
	"全休息": [[], [], []],
	"合法最大工作量：每週 6 份打工": [[0, 3, 6, 9, 12, 15], [], []],
	"工作與課程混合：每週 4 份打工、2 堂課": [[0, 3, 6, 9], [1, 4], []],
	"原始標準攻略：每週 6 份打工、2 堂課、2 格排練": [[0, 3, 6, 9, 12, 15], [1, 4], [7, 10]],
}
const LESSONS: Dictionary[String, Array] = {"mu": ["vocal", "sing"], "yuan": ["drama", "act"]}


func _initialize() -> void:
	var lines: PackedStringArray = ["# 素人合約的四週經濟模擬", "",
		"由 `tools/simulate_contracts.gd` 以正式結算規則產生，請重新執行工具而不是修改這份文件。",
		"開局 60,000 元、每週租金 8,000 元、打工每次 5,000 元、課程每堂 1,500 元，都沒有修改。兩位新人的金額相同，能力欄為各自的主能力，由 320 開始。", ""]
	for plan: String in PLANS:
		lines.append_array(["## %s" % plan, "", "|公司分成|總收入|公司收入|藝人收入|課程費用|租金|四週後現金|四週後主能力|四週內破產|長期（%d 週）|" % LONG_RUN, "|---|---|---|---|---|---|---|---|---|---|"])
		for share: int in SHARES:
			var row: String = _row("mu", share, PLANS[plan])
			if row != _row("yuan", share, PLANS[plan]):
				push_error("兩位新人的結果不同")
			lines.append(row)
		lines.append("")
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _row(artist_id: String, share: int, slots: Array) -> String:
	var demo: GameSession = _play(artist_id, share, slots, WEEKS)
	var company: int = 0
	var artist: int = 0
	var lessons: int = 0
	var rent: int = 0
	for week: int in demo.state.ledger:
		for entry: LedgerEntry in demo.state.ledger[week]:
			company += entry.income
			artist += entry.artist_income
			if entry.reason == LedgerEntry.Reason.RENT:
				rent += entry.expense
			else:
				lessons += entry.expense
	var long: GameSession = _play(artist_id, share, slots, LONG_RUN)
	return "|%d%%|%d|%d|%d|%d|%d|%d|%d|%s|%s|" % [share, company + artist, company, artist, lessons, rent, demo.state.cash,
		demo.state.artist.abilities[LESSONS[artist_id][1]], "是" if demo.is_bankrupt() else "否",
		"第 %d 週破產" % long.state.week if long.is_bankrupt() else "剩 %d 元" % long.state.cash]


func _play(artist_id: String, share: int, slots: Array, weeks: int) -> GameSession:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = weeks
	var session: GameSession = GameSession.new_game(catalog, 42)
	Scout.sign(session, artist_id, share)
	while session.state.phase != GameState.Phase.FINISHED:
		for index: int in slots.size():
			for slot: int in slots[index]:
				session.set_slot(slot, ["shift", LESSONS[artist_id][0], "rehearse"][index])
		session.commit_week(session.state.plan)
		session.close_report()
	return session
