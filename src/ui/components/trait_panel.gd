class_name TraitPanel
extends VBoxContainer
## 一位人物的五項天賦與特質。點一下卡片，在下方看詳細說明。
## 已知的依得知的先後排在前面，還不知道的排在後面而且完全相同，因此看不出種類、稀有度或順序。

const COLUMNS: int = 3
const HIDDEN_NAME: String = "還不知道"
const HIDDEN_HINT: String = "試演、簽約和訓練之後，會慢慢發現。"
const RIVAL_HINT: String = "已經加入別的公司，現在沒有機會知道了。"
const EMPTY_HINT: String = "還看不出有什麼特別的天賦。"

var cards: Array[Button] = []

var _catalog: Catalog
var _hint: String
var _known: Array[Traits.Trait] = []
var _title: Label = Label.new()
var _body: Label = Label.new()
var _scroll: ScrollText = ScrollText.new()


func _init() -> void:
	add_theme_constant_override("separation", 8)


## can_learn 為是否還有機會發現其餘的天賦。
func setup(catalog: Catalog, known: Array[Traits.Trait], unknown: int, can_learn: bool) -> void:
	_hint = HIDDEN_HINT if can_learn else RIVAL_HINT
	_catalog = catalog
	_known = known
	var grid: GridContainer = GridContainer.new()
	grid.name = "Cards"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for index: int in known.size() + unknown:
		var card: Button = _create_card(known[index] if index < known.size() else null)
		card.name = "TraitCard%d" % index
		card.pressed.connect(select.bind(index))
		grid.add_child(card)
		cards.append(card)
	_title.name = "TraitTitle"
	_title.theme_type_variation = "EmphasisLabel"
	add_child(_title)
	_scroll.name = "TraitScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.name = "TraitBody"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	add_child(_scroll)
	select(0)


func select(index: int) -> void:
	for other: int in cards.size():
		cards[other].set_pressed_no_signal(other == index)
	_scroll.scroll_vertical = 0
	if index >= _known.size():
		_title.text = HIDDEN_NAME
		_title.add_theme_color_override("font_color", UiTokens.MUTED)
		_body.text = EMPTY_HINT + _hint if _known.is_empty() else _hint
		return
	var item: Traits.Trait = _known[index]
	_title.text = "%s　%s" % [item.name, TraitWords.kind(_catalog.traits, item)]
	_title.add_theme_color_override("font_color", TraitIcon.color_of(item))
	_body.text = "\n".join([item.text] + TraitWords.effects(_catalog, item))


func _create_card(item: Traits.Trait) -> Button:
	var card: Button = Button.new()
	card.toggle_mode = true
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(UiTokens.TOUCH, UiTokens.TOUCH)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -6
	card.add_child(row)
	var icon: TraitIcon = TraitIcon.new()
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.show_trait(_catalog.traits, item)
	row.add_child(icon)
	var words: VBoxContainer = VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", -4)
	row.add_child(words)
	for line: Array in [[item.name if item else HIDDEN_NAME, "Label", UiTokens.PAPER if item else UiTokens.MUTED], [TraitWords.kind(_catalog.traits, item) if item else "", "CaptionLabel", TraitIcon.color_of(item)]]:
		if line[0]:
			var label: Label = Label.new()
			label.text = line[0]
			label.theme_type_variation = line[1]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_color_override("font_color", line[2])
			words.add_child(label)
	# 名稱太長而換行時，卡片跟著長高，不會被裁掉。
	words.minimum_size_changed.connect(func() -> void: card.custom_minimum_size.y = maxf(UiTokens.TOUCH, words.get_combined_minimum_size().y + 8.0))
	return card
