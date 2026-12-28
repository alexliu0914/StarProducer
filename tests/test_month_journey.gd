extends SaveTestCase
## 整合驗收：由真實劇情談成合約，再經營完首月。途中每一步都存讀檔，金額依 docs/02-Rules.md 手算。

const SHARES: Array[int] = [50, 55, 60, 65, 70, 75, 80, 85]
const MAIN_ABILITY: Dictionary[String, String] = {"mu": "sing", "yuan": "act"}

var _content: ContentLoader = ContentLoader.load_all()


func test_every_deal_with_mu_lasts_the_whole_month() -> void:
	_play_every_deal("mu")


func test_every_deal_with_yuan_lasts_the_whole_month() -> void:
	_play_every_deal("yuan")


func _play_every_deal(id: String) -> void:
	var deals: Dictionary[int, Playthrough] = Playthrough.deals(_content.story, _content.catalog, id)
	for share: int in SHARES:
		var label: String = "%s %d%%" % [id, share]
		if not deals.has(share):
			check(false, "%s 沒有談成的路線" % label)
			continue
		var session: GameSession = _reload(deals[share].session, label + " 簽約後")
		var contract: Dictionary = dump(StateAccess.artist(session.state).contract)
		var loyalty: int = StateAccess.artist(session.state).loyalty
		var ability: int = StateAccess.artist(session.state).abilities[MAIN_ABILITY[id]]
		for week: int in range(1, 5):
			fill_week(session)
			session = _reload(session, "%s 第 %d 週排程" % [label, week])
			var preview: Variant = dump(session.preview(session.state.plan))
			check_eq(session.commit_week(session.state.plan), GameSession.Outcome.OK, "%s 第 %d 週結算" % [label, week])
			check(dump(session.report(week)) == preview, "%s 第 %d 週的週報與預覽相同" % [label, week])
			session = _reload(session, "%s 第 %d 週週報" % [label, week])
			# 六份打工共 30,000 元，兩堂課 3,000 元，租金 8,000 元。
			check_eq(StateAccess.cash(session.state), 60000 + week * (300 * share - 11000), "%s 第 %d 週現金" % [label, week])
			# 每堂課 12 點，乘上能力階段與天賦的倍率後加總，最後才捨去零頭。不到 400 時效率 100%，跨過之後的部分 75%。
			var position: int = ability * 1000000
			for page: Array in session.state.ledger.values():
				for entry: LedgerEntry in page:
					if entry.stat:
						var growth: int = 12 * entry.effect * 10000
						if position < 400000000:
							var room: int = 400000000 - position
							@warning_ignore("integer_division")
							position += growth if growth <= room else room + (growth - room) * 75 / 100
						else:
							@warning_ignore("integer_division")
							position += growth * 75 / 100
						check(entry.effect > 100, "%s 的核心天賦讓主能力成長更快" % label)
			@warning_ignore("integer_division")
			check_eq(StateAccess.artist(session.state).abilities[MAIN_ABILITY[id]], position / 1000000, "%s 第 %d 週主能力" % [label, week])
			session.close_report()
		session = _reload(session, label + " 月底")
		check_eq([session.state.phase, session.is_bankrupt()], [GameState.Phase.FINISHED, false], "%s 正常走完首月" % label)
		check(dump(StateAccess.artist(session.state).contract) == contract and StateAccess.artist(session.state).loyalty == loyalty, "%s 的合約與忠誠度沒有改變" % label)
		var paid: int = 0
		for page: Array in session.state.ledger.values():
			for entry: LedgerEntry in page:
				paid += entry.income + entry.artist_income
		check_eq(paid, 120000, "%s 雙方所得相加等於總收入" % label)


## 存檔再讀回，內容必須完全相同。之後以讀回的遊戲繼續。
func _reload(session: GameSession, label: String) -> GameSession:
	var result: LoadResult = SaveCodec.decode(body_of(session), session.catalog)
	check_eq(result.errors, PackedStringArray(), label)
	check_same(result.session, session, label)
	return result.session
