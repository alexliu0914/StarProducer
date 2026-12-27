class_name ShareBar
extends Control
## 公司與藝人的分成比例。左邊是公司，右邊是藝人，長度就是比例。
## 只有放不下數字時，較窄的一邊才保留剛好放得下的寬度。

const HEIGHT: float = 60.0

var company_share: int = 50

var _artist_name: String
var _company: Label = Label.new()
var _artist: Label = Label.new()


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_company.name = "CompanyShare"
	_artist.name = "ArtistShare"
	for label: Label in [_company, _artist]:
		label.theme_type_variation = "PanelEmphasis"
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(label)
	resized.connect(_place)


func setup(share: int, artist_name: String) -> void:
	company_share = share
	_artist_name = artist_name
	_place()


func _place() -> void:
	var split: float = _split()
	_write(_company, "公司", company_share, split)
	_write(_artist, _artist_name, 100 - company_share, size.x - split)
	_company.position = Vector2.ZERO
	_company.size = Vector2(split, size.y)
	_artist.position = Vector2(split, 0)
	_artist.size = Vector2(size.x - split, size.y)
	queue_redraw()


## 兩邊的交界。
func _split() -> float:
	var room: float = _width("%d%%" % mini(company_share, 100 - company_share)) + size.y * UiTokens.SKEW * 1.5
	return clampf(size.x * company_share / 100.0, minf(room, size.x * 0.5), maxf(size.x - room, size.x * 0.5))


func _width(text: String) -> float:
	return _company.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _company.get_theme_font_size("font_size")).x


## 太窄時只寫比例，不縮小字級。
func _write(label: Label, party: String, share: int, width: float) -> void:
	var full: String = "%s %d%%" % [party, share]
	label.text = full if _width(full) + size.y * UiTokens.SKEW * 2.0 <= width else "%d%%" % share


func _draw() -> void:
	var split: float = _split()
	var lean: float = size.y * UiTokens.SKEW
	if split <= lean or size.x - split <= lean + 4:
		return
	draw_colored_polygon([Vector2.ZERO, Vector2(split + lean, 0), Vector2(split - lean, size.y), Vector2(0, size.y)], UiTokens.AMBER)
	draw_colored_polygon([Vector2(split + lean + 4, 0), Vector2(size.x, 0), size, Vector2(split - lean + 4, size.y)], UiTokens.TEAL)
