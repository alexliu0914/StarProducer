class_name LocationScreen
extends GameScreen
## 可探索的地點。河岸廣場與小劇場共用，內容由資料決定。

var location: PrototypeStory.Location

@onready var _background: ArtView = %Background
@onready var _character: CharacterView = %Character


func _setup() -> void:
	location = context.story.locations[params["location"]]
	_background.asset_id = location.background
	setup_top_bar(%TopBar)
	(%TopBar as TopBar).show_place(context.art, location.name, location.icon, location.accent)
	_character.zoom = location.figure_height
	_character.show_character(location.artist_id)
	_background.resized.connect(_place_character)
	_place_character()
	var met: bool = context.prototype.talked.has(location.id)
	for entry: Array in [[%ObserveButton, "icon_eye"], [%TalkButton, "icon_talk"], [%ProfileButton, "icon_artist" if met else "icon_lock"]]:
		(entry[0] as Button).icon = context.art.texture(entry[1])
	%ObserveButton.pressed.connect(_observe)
	%TalkButton.pressed.connect(go_to.bind(Routes.DIALOGUE, params))
	%ProfileButton.pressed.connect(go_to.bind(Routes.PROFILE, params))
	%ProfileButton.disabled = not met
	%ProfileButton.text = "人物資料" if met else "聊過後看資料"
	%NarrationLabel.text = location.description
	%TalkButton.grab_focus(true)


func _observe() -> void:
	%NarrationLabel.text = location.observation


## 腳底對準場景圖上的站立點，換背景或螢幕比例時都會跟著移動。
func _place_character() -> void:
	if _background.size.x > 0.0 and _background.size.y > 0.0:
		_character.anchor = _background.to_view(location.stand) / _background.size
		_character.queue_redraw()
