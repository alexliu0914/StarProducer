class_name ContractScreen
extends GameScreen
## 正式簽約。條件讀取正式資料，簽約由 GameSession 執行，成功後自動存檔並進入專屬劇情。

var artist_id: String


func _setup() -> void:
	artist_id = params["artist"]
	var session: GameSession = context.service.session
	var catalog: Catalog = session.catalog
	(%Background as ArtView).asset_id = context.world.location_of(artist_id).background
	(%Character as CharacterView).show_character(artist_id, "determined")
	setup_top_bar(%TopBar)
	%PartyLabel.text = "立約人　%s" % catalog.artists[artist_id].name
	%CompanyShare.text = "%d%%" % catalog.share_percent
	%ArtistShare.text = "%d%%" % (100 - catalog.share_percent)
	%TermsLabel.text = "課程費用與每週 %s 元租金由公司付。\n首月只能簽下一位新人。" % UiTokens.money(catalog.rent)
	%ThinkButton.pressed.connect(go_back)
	%SignButton.icon = context.art.texture("icon_sign")
	%SignButton.pressed.connect(_ask)
	%SignButton.disabled = not session.can_sign(artist_id)
	%ThinkButton.grab_focus(true)


func _ask() -> void:
	var session: GameSession = context.service.session
	modal.confirm("和%s簽約？" % session.catalog.artists[artist_id].name,
		"簽約後不能更換人選。\n%s會加入對手「%s」。" % [session.catalog.artists[session.other_artist(artist_id)].name, context.world.rival],
		"確認簽約", _sign, "再想一下")


## 規則層只接受一次簽約，因此連按也不會重複執行。
func _sign() -> void:
	match context.service.session.sign_artist(artist_id):
		GameSession.Outcome.OK:
			%SignButton.disabled = true
			restart_at(Routes.DIALOGUE, {"artist": artist_id, "action": Story.SIGNED})
		GameSession.Outcome.REFUSED:
			# 願意看合約不代表願意簽。由對方親口說明，之後回到談簽約之前的地方。
			replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": Story.REFUSE})
