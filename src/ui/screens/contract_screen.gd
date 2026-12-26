class_name ContractScreen
extends GameScreen
## 正式合約。條件是雙方談妥的結果，在這裡不能再改。簽約由 GameSession 執行，成功後自動存檔並進入專屬劇情。

var artist_id: String

var _share: int


func _setup() -> void:
	artist_id = params["artist"]
	var session: GameSession = context.service.session
	var catalog: Catalog = session.catalog
	_share = session.state.candidates[artist_id].talks.offer()
	(%Background as ArtView).asset_id = context.world.location_of(artist_id).background
	(%Character as CharacterView).show_character(artist_id)
	setup_top_bar(%TopBar)
	%PartyLabel.text = TalksScreen.parties(context, artist_id)
	(%ShareBar as ShareBar).setup(_share, catalog.artists[artist_id].name)
	%SampleLabel.text = TalksScreen.sample_text(context, artist_id, _share)
	%TermsLabel.text = "課程與每週租金由公司付，不分帳。"
	%PromisesLabel.text = _promises(session)
	%PromisesLabel.visible = not %PromisesLabel.text.is_empty()
	%WarningLabel.text = TalksScreen.rent_warning(catalog, _share)
	%WarningLabel.visible = not %WarningLabel.text.is_empty()
	# 付不出租金時，這一行改為更重要的提醒。
	%TermsLabel.visible = not %WarningLabel.visible
	%ThinkButton.pressed.connect(go_back)
	%SignButton.icon = context.art.texture("icon_sign")
	%SignButton.pressed.connect(_ask)
	%SignButton.disabled = not session.can_sign(artist_id)
	%ThinkButton.grab_focus(true)


## 玩家答應過的事。只是劇情約定，因此要說明白，不可讓玩家以為有數值效果。
func _promises(session: GameSession) -> String:
	var texts: Dictionary[String, String] = session.catalog.people.persons[artist_id].promises
	var lines: Array[String] = []
	for approach: String in session.promises_to(artist_id):
		lines.append("・%s" % texts[approach])
	return "" if lines.is_empty() else "你答應過的事（劇情約定，沒有數值效果）\n%s" % "\n".join(lines)


func _ask() -> void:
	var session: GameSession = context.service.session
	var warning: String = ""
	if ContractRules.cannot_cover_rent(session.catalog, _share):
		warning = "就算每週打工排滿，公司也只收 %s 元，付不出 %s 元租金。" % [UiTokens.money(ContractRules.best_weekly_income(session.catalog, _share)), UiTokens.money(session.catalog.rent)]
	modal.confirm("和%s簽約？" % session.catalog.artists[artist_id].name,
		"公司 %d%%，藝人 %d%%，四週內不能更改。\n簽約後不能更換人選，%s會加入對手「%s」。%s" % [_share, 100 - _share,
			session.catalog.artists[session.other_artist(artist_id)].name, context.world.rival, "\n" + warning if warning else ""],
		"確認簽約", _sign, "再想一下", not warning.is_empty())


## 規則層只接受一次簽約，而且分成必須等於談妥的條件，因此連按或過期的畫面都不會簽錯。
func _sign() -> void:
	match context.service.session.sign_artist(artist_id, _share):
		GameSession.Outcome.OK:
			%SignButton.disabled = true
			restart_at(Routes.DIALOGUE, {"artist": artist_id, "action": Story.SIGNED})
		GameSession.Outcome.REFUSED:
			replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": Story.REFUSE})
