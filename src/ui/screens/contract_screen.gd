class_name ContractScreen
extends GameScreen
## 簽約確認。P1.3A 只展示畫面，不呼叫 GameSession.sign_artist，也不會觸發存檔。

var _artist: Catalog.Artist


func _setup() -> void:
	var location: PrototypeStory.Location = context.story.locations[params["location"]]
	var catalog: Catalog = context.content.catalog
	_artist = catalog.artists[location.artist_id]
	(%Background as ArtView).asset_id = location.background
	(%Character as CharacterView).show_character(_artist.id, "determined")
	setup_top_bar(%TopBar)
	%PartyLabel.text = "立約人　%s" % _artist.name
	%CompanyShare.text = "%d%%" % catalog.share_percent
	%ArtistShare.text = "%d%%" % (100 - catalog.share_percent)
	%TermsLabel.text = "課程費與每週租金由公司負擔。"
	%ThinkButton.pressed.connect(go_back)
	%SignButton.icon = context.art.texture("icon_sign")
	%SignButton.pressed.connect(_ask)
	%ThinkButton.grab_focus(true)


func _ask() -> void:
	var others: Array[String] = []
	for artist: Catalog.Artist in context.content.catalog.artists.values():
		if artist != _artist:
			others.append(artist.name)
	modal.confirm("和%s簽約？" % _artist.name,
		"簽約後不能更換人選。\n%s會加入對手「%s」。" % ["、".join(others), context.story.rival], "確認簽約", _finish, "再想一下")


func _finish() -> void:
	modal.confirm("畫面原型到這裡", "正式簽約會在之後的版本接上。這次沒有改變遊戲進度，也沒有寫入存檔。",
		"回到工作室", restart_at.bind(Routes.OFFICE), "留在這裡")
