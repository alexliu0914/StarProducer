class_name ThemeBuilder
extends RefCounted
## 把設計規格轉成 Godot 主題。只由 tools/build_theme.gd 與測試使用，遊戲讀取產生好的檔案。

const REGULAR: String = "res://assets/fonts/NotoSansTC-Regular.otf"
const BOLD: String = "res://assets/fonts/NotoSansTC-Bold.otf"
const DISPLAY: String = "res://assets/fonts/NotoSerifTC-Black.otf"


static func build() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = load(REGULAR)
	theme.default_font_size = UiTokens.SIZE_BODY
	theme.set_color("font_color", "Label", UiTokens.PAPER)
	# 亮色文字直接壓在場景上，以墨色描邊隔開燈光與樹葉。紙張上的深色文字不需要。
	theme.set_color("font_outline_color", "Label", Color(UiTokens.INK, 0.85))
	theme.set_constant("outline_size", "Label", UiTokens.TEXT_OUTLINE)
	_labels(theme)
	_buttons(theme)
	theme.set_stylebox("panel", "PanelContainer", _paper())
	theme.set_type_variation("SignPanel", "PanelContainer")
	theme.set_stylebox("panel", "SignPanel", _sign())
	theme.set_type_variation("TagPanel", "PanelContainer")
	theme.set_stylebox("panel", "TagPanel", _slab(UiTokens.AMBER, 26, 4))
	return theme


static func _labels(theme: Theme) -> void:
	# [名稱, 字型, 字級, 顏色]
	var styles: Array[Array] = [
		["CaptionLabel", REGULAR, UiTokens.SIZE_CAPTION, UiTokens.MUTED],
		["EmphasisLabel", BOLD, UiTokens.SIZE_EMPHASIS, UiTokens.PAPER],
		["HeadingLabel", DISPLAY, UiTokens.SIZE_HEADING, UiTokens.PAPER],
		["DisplayLabel", DISPLAY, UiTokens.SIZE_DISPLAY, UiTokens.PAPER],
		["HeroLabel", DISPLAY, UiTokens.SIZE_HERO, UiTokens.PAPER],
		["SpeakerLabel", DISPLAY, 32, UiTokens.INK],
		["SignLabel", DISPLAY, 30, UiTokens.INK],
		["PanelLabel", REGULAR, UiTokens.SIZE_BODY, UiTokens.INK],
		["PanelCaption", REGULAR, UiTokens.SIZE_CAPTION, Color(UiTokens.INK, 0.72)],
		["PanelEmphasis", BOLD, UiTokens.SIZE_EMPHASIS, UiTokens.INK],
		["PanelTitle", DISPLAY, UiTokens.SIZE_HEADING, UiTokens.INK],
	]
	for style: Array in styles:
		theme.set_type_variation(style[0], "Label")
		theme.set_font("font", style[0], load(style[1]))
		theme.set_font_size("font_size", style[0], style[2])
		theme.set_color("font_color", style[0], style[3])
		theme.set_constant("outline_size", style[0], UiTokens.TEXT_OUTLINE if (style[3] as Color).get_luminance() > 0.3 else 0)


static func _buttons(theme: Theme) -> void:
	theme.set_font("font", "Button", load(BOLD))
	theme.set_font_size("font_size", "Button", UiTokens.SIZE_EMPHASIS)
	theme.set_constant("h_separation", "Button", 14)
	theme.set_stylebox("focus", "Button", _focus())
	var glass: Color = Color(UiTokens.INK, 0.74)
	_button(theme, "Button", UiTokens.PAPER, {
		"normal": _outline(glass, Color(UiTokens.PAPER, 0.55)),
		"hover": _outline(Color(UiTokens.NIGHT, 0.95), UiTokens.AMBER),
		"pressed": _outline(Color(UiTokens.AMBER, 0.32), UiTokens.AMBER),
		"disabled": _outline(Color(UiTokens.INK, 0.5), Color(UiTokens.MUTED, 0.25)),
	})
	theme.set_color("font_disabled_color", "Button", Color(UiTokens.MUTED, 0.75))
	theme.set_color("icon_disabled_color", "Button", Color(UiTokens.MUTED, 0.6))
	_button(theme, "PrimaryButton", UiTokens.INK, {
		"normal": _raised(UiTokens.AMBER),
		"hover": _raised(UiTokens.AMBER_LIGHT),
		"pressed": _raised(UiTokens.AMBER.darkened(0.12)),
	})
	_button(theme, "PanelButton", UiTokens.INK, {
		"normal": _slab(UiTokens.PAPER_SHADE, 28, 8),
		"hover": _slab(UiTokens.PAPER_SHADE.lightened(0.35), 28, 8),
		"pressed": _slab(UiTokens.PAPER_SHADE.darkened(0.08), 28, 8),
		"disabled": _slab(UiTokens.PAPER_SHADE.lightened(0.45), 28, 8),
	})
	_button(theme, "DangerButton", Color.WHITE, {
		"normal": _raised(UiTokens.DANGER),
		"hover": _raised(UiTokens.DANGER.lightened(0.12)),
		"pressed": _raised(UiTokens.DANGER.darkened(0.12)),
	})
	_button(theme, "ChoiceButton", UiTokens.PAPER, {
		"normal": _choice(Color(UiTokens.INK, 0.84), UiTokens.AMBER),
		"hover": _choice(Color(UiTokens.DUSK, 0.95), UiTokens.AMBER_LIGHT),
		"pressed": _choice(Color(UiTokens.AMBER, 0.4), UiTokens.AMBER_LIGHT),
		"disabled": _choice(Color(UiTokens.INK, 0.6), Color(UiTokens.MUTED, 0.3)),
	})
	var clear: StyleBoxFlat = _slab(Color.TRANSPARENT, 14, 8)
	var lit: StyleBoxFlat = _slab(Color(UiTokens.PAPER, 0.14), 14, 8)
	for flat: String in ["DockButton", "IconButton"]:
		_button(theme, flat, UiTokens.PAPER, {"normal": clear, "hover": lit, "pressed": lit, "disabled": clear})
	theme.set_font_size("font_size", "DockButton", UiTokens.SIZE_CAPTION)
	# 整個畫面都可點的透明按鈕，以及自行繪製外觀的按鈕。
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	theme.set_type_variation("BareButton", "Button")
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed", "focus"]:
		theme.set_stylebox(state, "BareButton", empty)


static func _button(theme: Theme, type: String, font_color: Color, boxes: Dictionary) -> void:
	if type != "Button":
		theme.set_type_variation(type, "Button")
	for state: String in boxes:
		theme.set_stylebox(state, type, boxes[state])
	theme.set_stylebox("hover_pressed", type, boxes["pressed"])
	for state: String in ["", "hover_", "pressed_", "focus_", "hover_pressed_"]:
		theme.set_color("font_%scolor" % state, type, font_color)
		theme.set_color("icon_%scolor" % state if state else "icon_normal_color", type, font_color)


## 斜切色塊，所有可按元件的基礎形狀。
static func _slab(color: Color, side: float, vertical: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.skew = Vector2(UiTokens.SKEW, 0)
	box.set_corner_radius_all(5)
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box


static func _outline(color: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = _slab(color, 28, 8)
	box.set_border_width_all(2)
	box.border_color = border
	return box


static func _raised(color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = _slab(color, 30, 8)
	box.border_width_bottom = 6
	box.border_color = color.darkened(0.3)
	box.shadow_color = Color(UiTokens.INK, 0.45)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0, 5)
	return box


static func _choice(color: Color, edge: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = _slab(color, 30, 8)
	box.border_width_left = 9
	box.border_color = edge
	return box


static func _focus() -> StyleBoxFlat:
	var box: StyleBoxFlat = _outline(Color.TRANSPARENT, UiTokens.FOCUS)
	box.draw_center = false
	box.set_border_width_all(3)
	box.set_expand_margin_all(4)
	return box


static func _paper() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = UiTokens.PAPER
	box.set_corner_radius_all(8)
	box.border_width_top = 8
	box.border_color = UiTokens.AMBER
	box.content_margin_left = 40
	box.content_margin_right = 40
	box.content_margin_top = 30
	box.content_margin_bottom = 30
	box.shadow_color = Color(UiTokens.INK, 0.6)
	box.shadow_size = 28
	return box


## 月台燈箱：發光的紙白色招牌。
static func _sign() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = UiTokens.PAPER
	box.set_corner_radius_all(6)
	box.content_margin_left = 12
	box.content_margin_right = 24
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.shadow_color = Color(UiTokens.PAPER, 0.22)
	box.shadow_size = 16
	return box
