extends SceneTree
## 開發用：以正式結算規則模擬 12、26、52 週的經營，輸出 Markdown。不修改任何資料。
## 用法：godot --headless --script res://tools/simulate_long_term.gd -- 輸出.md

const SHARES: Array[int] = [50, 55, 60, 65, 70, 75, 80, 85]
const CHECKPOINTS: Array[int] = [12, 26, 52]
const SHIFTS: Array[int] = [0, 3, 6, 9, 12, 15]
## 每種經營方式的 [打工, 上課, 排練] 格子，其餘休息。
const PLANS: Dictionary[String, Array] = {
	"標準攻略：6 份打工、2 堂課、2 格排練": [SHIFTS, [1, 4], [7, 10]],
	"工作與課程混合：4 份打工、2 堂課": [[0, 3, 6, 9], [1, 4], []],
	"訓練優先：2 份打工、9 堂課": [[0, 9], [1, 3, 4, 6, 7, 10, 12, 13, 15], []],
	"只上課：每天 1 堂，不工作": [[], [0, 3, 6, 9, 12, 15, 18], []],
	"高疲勞：6 份打工，其餘 15 格全部上課": [SHIFTS, [1, 2, 4, 5, 7, 8, 10, 11, 13, 14, 16, 17, 18, 19, 20], []],
	"全休息": [[], [], []],
}


func _initialize() -> void:
	var lines: PackedStringArray = ["# 長期經濟模擬：12、26、52 週", "",
		"由 `tools/simulate_long_term.gd` 以正式結算規則產生，請重新執行工具而不是修改這份文件。數值都沒有修改，只在模擬中把遊戲延長到 52 週。",
		"開局 60,000 元、每週租金 8,000 元、打工每次 5,000 元（每週最多 6 次）、課程每堂 1,500 元。主能力由 320 開始，上限 900。兩位新人的結果相同。",
		"徵選、作品與其他收入還沒有實作，因此只有打工收入。同一項能力每週最多 3 堂，超過的課由正式規則改為免費休息。破產後停止計算，標示破產的週次。", ""]
	for plan: String in PLANS:
		lines.append_array(["## %s" % plan, "",
			"|公司分成|12 週現金|26 週現金|52 週現金|12 週主能力|26 週|52 週|每週被迫休息（疲勞）|每週被迫休息（沒錢）|結果|", "|---|---|---|---|---|---|---|---|---|---|"])
		for share: int in SHARES:
			var row: String = _row("mu", share, PLANS[plan])
			if row != _row("yuan", share, PLANS[plan]):
				push_error("兩位新人的結果不同")
			lines.append(row)
		lines.append("")
	lines.append_array(_rescue())
	var file: FileAccess = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("\n".join(lines).strip_edges() + "\n")
	quit()


func _row(artist_id: String, share: int, slots: Array) -> String:
	var session: GameSession = _start(artist_id, share)
	var cash: Array[String] = []
	var ability: Array[String] = []
	var forced: Dictionary[LedgerEntry.Reason, int] = {LedgerEntry.Reason.EXHAUSTED: 0, LedgerEntry.Reason.NO_CASH: 0}
	while session.state.phase != GameState.Phase.FINISHED:
		var week: int = session.state.week
		_settle(session, artist_id, slots)
		for entry: LedgerEntry in session.state.ledger[week]:
			if forced.has(entry.reason):
				forced[entry.reason] += 1
		if week in CHECKPOINTS and not session.is_bankrupt():
			cash.append(str(StateAccess.cash(session.state)))
			ability.append(str(StateAccess.artist(session.state).abilities[_main(artist_id)]))
		session.close_report()
	while cash.size() < CHECKPOINTS.size():
		cash.append("—")
		ability.append("—")
	var weeks: float = session.state.week
	return "|%d%%|%s|%s|%.1f|%.1f|%s|" % [share, "|".join(cash), "|".join(ability),
		forced[LedgerEntry.Reason.EXHAUSTED] / weeks, forced[LedgerEntry.Reason.NO_CASH] / weeks,
		"第 %d 週破產，主能力 %d" % [session.state.week, StateAccess.artist(session.state).abilities[_main(artist_id)]] if session.is_bankrupt() else "撐過 52 週"]


## 資金用完之後才開始拚命工作，救不救得回來。
func _rescue() -> PackedStringArray:
	var lines: PackedStringArray = ["## 資金不足與救援", "",
		"先以左欄的方式經營到第一次負債，之後每週打工 6 次、不上課。首次負債有一週救援期。", "",
		"|負債前|公司分成|第一次負債|當時現金|下一週現金|結果|", "|---|---|---|---|---|---|"]
	for plan: String in ["全休息", "只上課：每天 1 堂，不工作", "訓練優先：2 份打工、9 堂課"]:
		for share: int in [50, 70, 85]:
			var session: GameSession = _start("mu", share)
			while session.state.phase != GameState.Phase.FINISHED and StateAccess.debt_weeks(session.state) == 0:
				_settle(session, "mu", PLANS[plan])
				session.close_report()
			if StateAccess.debt_weeks(session.state) == 0:
				lines.append("|%s|%d%%|沒有負債||||" % [plan, share])
				continue
			var first: Array = [session.state.week - 1, StateAccess.cash(session.state)]
			_settle(session, "mu", [SHIFTS, [], []])
			lines.append("|%s|%d%%|第 %d 週|%d|%d|%s|" % ([plan, share] + first + [StateAccess.cash(session.state), "破產" if session.is_bankrupt() else "救回"]))
	return lines


func _start(artist_id: String, share: int) -> GameSession:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	catalog.final_week = CHECKPOINTS[-1]
	var session: GameSession = Baseline.new_game(catalog, 42)
	Scout.sign(session, artist_id, share)
	return session


func _settle(session: GameSession, artist_id: String, slots: Array) -> void:
	for index: int in slots.size():
		for slot: int in slots[index]:
			session.set_slot(slot, ["shift", "vocal" if artist_id == "mu" else "drama", "rehearse"][index])
	session.commit_week(session.state.plan)


func _main(artist_id: String) -> String:
	return "sing" if artist_id == "mu" else "act"
