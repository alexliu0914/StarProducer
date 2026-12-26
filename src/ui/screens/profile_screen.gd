class_name ProfileScreen
extends GameScreen
## 人物資料。能力取自正式內容資料，已簽約時顯示目前的能力。

const ABILITY_NAMES: Dictionary[String, String] = {"sing": "歌藝", "act": "演技"}


func _setup() -> void:
	var location: PrototypeStory.Location = context.story.locations[params["location"]]
	var artist: Catalog.Artist = context.content.catalog.artists[location.artist_id]
	var profile: PrototypeStory.Profile = context.story.profiles[artist.id]
	(%Background as ArtView).asset_id = location.background
	(%Character as CharacterView).show_character(artist.id, "smile")
	setup_top_bar(%TopBar)
	%NameLabel.text = artist.name
	%RoleLabel.text = "%d 歲　%s" % [artist.age, profile.role]
	%RoleLabel.add_theme_color_override("font_color", location.accent)
	%QuoteLabel.text = "「%s」" % profile.quote
	%DreamLabel.text = "夢想：%s" % profile.dream

	var signed: ArtistState = context.state().artist if context.state() else null
	var is_signed: bool = signed != null and signed.id == artist.id
	for ability: String in Catalog.ABILITIES:
		var meter: StatMeter = StatMeter.new()
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.setup(ABILITY_NAMES[ability], signed.abilities[ability] if is_signed else artist.abilities[ability], location.accent)
		%Abilities.add_child(meter)
	%SignButton.icon = context.art.texture("icon_sign")
	%SignButton.pressed.connect(go_to.bind(Routes.CONTRACT, params))
	if signed:
		%SignButton.disabled = true
		%SignButton.text = "已經簽約" if is_signed else "名額已滿"
	else:
		%SignButton.grab_focus(true)
