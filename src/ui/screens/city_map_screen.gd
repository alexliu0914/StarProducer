class_name CityMapScreen
extends GameScreen
## 城市探索地圖。標記位置以圖片比例記錄，會隨裁切一起移動。

var _selected: World.Location
var _pins: Dictionary[String, MapPin] = {}

@onready var _background: ArtView = %Background


func _setup() -> void:
	setup_top_bar(%TopBar)
	(%TopBar as TopBar).show_place(context.art, "潮川市", "icon_map", UiTokens.AMBER)
	_add_pin(context.world.studio)
	for location: World.Location in context.world.locations.values():
		_add_pin(location)
	_background.resized.connect(_place_pins)
	_place_pins()
	%TravelButton.pressed.connect(_travel)
	%TravelButton.disabled = true
	%EndDayButton.visible = context.service.is_exploring()
	%EndDayButton.pressed.connect(ask_to_end_day)
	(%Pins.get_child(-1) as MapPin).grab_focus(true)
	%PlaceLabel.text = "今晚去哪裡？"
	%DescriptionLabel.text = "點選地圖上的標記，看看那裡正在發生什麼。"


func select(location: World.Location) -> void:
	_selected = location
	for id: String in _pins:
		_pins[id].set_pressed_no_signal(id == location.id)
		_pins[id].queue_redraw()
	%PlaceLabel.text = location.name
	%DescriptionLabel.text = _description(location)
	%TravelButton.text = "回工作室" if location == context.world.studio else "前往"
	%TravelButton.disabled = false


## 依那裡的新人目前的身分換成對應的描述。
func _description(location: World.Location) -> String:
	var session: GameSession = context.service.session
	if session.is_signed(location.artist_id):
		return location.absent
	return location.rival if session.is_rival(location.artist_id) else location.description


func _add_pin(location: World.Location) -> void:
	var pin: MapPin = MapPin.new()
	pin.name = "Pin_%s" % (location.id if location.id else "studio")
	pin.setup(context.art, location.name, location.icon, location.accent)
	pin.pressed.connect(select.bind(location))
	%Pins.add_child(pin)
	_pins[location.id] = pin


func _place_pins() -> void:
	_pins[context.world.studio.id].point_at(_background.to_view(context.world.studio.map_position))
	for location: World.Location in context.world.locations.values():
		_pins[location.id].point_at(_background.to_view(location.map_position))


func _travel() -> void:
	if _selected == context.world.studio:
		go_back()
	else:
		visit(_selected)
