class_name ShareBar
extends Control
## 公司與藝人的分成比例。左邊是公司，右邊是藝人，長度就是比例，任何寬度都不調整。
## 寬度不足以把最小的 15% 寫在色塊裡時，文字改放在色塊上方。只看寬度決定，因此調整比例時版面不會跳動。

const HEIGHT: float = 60.0
## 目前合約制度中，最小的一邊。
const SMALLEST: int = 15
const GAP: float = 4.0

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


## 兩邊交界的位置。
func split() -> float:
	return size.x * company_share / 100.0


func _place() -> void:
	if _is_captioned():
		var room: float = size.x - _width("公司 %d%%" % company_share) - GAP * 4
		_write(_company, "公司", company_share, size.x)
		_write(_artist, _artist_name, 100 - company_share, room)
		_company.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_artist.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_company.position = Vector2.ZERO
		_company.size = Vector2(_width(_company.text), 0)
		_artist.size = Vector2(_width(_artist.text), 0)
		_artist.position = Vector2(size.x - _artist.size.x, 0)
	else:
		_write(_company, "公司", company_share, split() - size.y * UiTokens.SKEW * 2.0)
		_write(_artist, _artist_name, 100 - company_share, size.x - split() - size.y * UiTokens.SKEW * 2.0)
		_company.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_artist.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_company.position = Vector2.ZERO
		_company.size = Vector2(split(), size.y)
		_artist.position = Vector2(split(), 0)
		_artist.size = Vector2(size.x - split(), size.y)
	queue_redraw()


func _is_captioned() -> bool:
	return size.x * SMALLEST / 100.0 < _width("%d%%" % SMALLEST) + size.y * UiTokens.SKEW


func _width(text: String) -> float:
	return _company.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _company.get_theme_font_size("font_size")).x


## 太窄時只寫比例，不縮小字級。
func _write(label: Label, party: String, share: int, width: float) -> void:
	var full: String = "%s %d%%" % [party, share]
	label.text = full if _width(full) <= width else "%d%%" % share


func _draw() -> void:
	var top: float = _company.get_minimum_size().y + GAP if _is_captioned() else 0.0
	var height: float = size.y - top
	var lean: float = height * UiTokens.SKEW
	if height <= 0 or split() <= lean or size.x - split() <= lean + 4:
		return
	draw_colored_polygon([Vector2(0, top), Vector2(split() + lean, top), Vector2(split() - lean, size.y), Vector2(0, size.y)], UiTokens.AMBER)
	draw_colored_polygon([Vector2(split() + lean + 4, top), Vector2(size.x, top), size, Vector2(split() - lean + 4, size.y)], UiTokens.TEAL)
