class_name PlaceSign
extends PanelContainer
## 月台燈箱樣式的地名招牌，標示目前所在的地方。

var _label: Label = Label.new()
var _row: HBoxContainer = HBoxContainer.new()
var _badge: PanelContainer = PanelContainer.new()


func _init() -> void:
	theme_type_variation = "SignPanel"
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 14)
	_label.theme_type_variation = "SignLabel"
	_row.add_child(_badge)
	_row.add_child(_label)
	add_child(_row)


func setup(library: ArtLibrary, text: String, icon_id: String, accent: Color) -> void:
	_label.text = text
	var disc: StyleBoxFlat = StyleBoxFlat.new()
	disc.bg_color = accent
	disc.set_corner_radius_all(28)
	disc.set_content_margin_all(8)
	_badge.add_theme_stylebox_override("panel", disc)
	for child: Node in _badge.get_children():
		child.queue_free()
	_badge.add_child(IconView.create(library, icon_id, 34, UiTokens.INK))
