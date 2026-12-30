class_name TraitIcon
extends Control
## 天賦的圖示：圖案代表內容，外框與下方的標記代表種類與稀有度。全部以線條繪製，不使用圖片。
## 還沒揭露的一律是相同的問號，沒有顏色、形狀或數量可以推測。

## 圖案的線條，座標以圖示邊長為 1。每一筆為連續的 x、y。
const MOTIFS: Dictionary[String, Array] = {
	"flame": [[0.5, 0.12, 0.68, 0.36, 0.76, 0.58, 0.66, 0.8, 0.5, 0.88, 0.34, 0.8, 0.24, 0.58, 0.36, 0.42, 0.42, 0.54, 0.5, 0.12]],
	"beat": [[0.32, 0.86, 0.42, 0.16, 0.58, 0.16, 0.68, 0.86, 0.32, 0.86], [0.5, 0.7, 0.76, 0.24]],
	"wave": [[0.16, 0.42, 0.16, 0.58], [0.3, 0.3, 0.3, 0.7], [0.44, 0.16, 0.44, 0.84], [0.58, 0.3, 0.58, 0.7], [0.72, 0.38, 0.72, 0.62], [0.86, 0.45, 0.86, 0.55]],
	"camera": [[0.14, 0.3, 0.34, 0.3, 0.4, 0.2, 0.6, 0.2, 0.66, 0.3, 0.86, 0.3, 0.86, 0.78, 0.14, 0.78, 0.14, 0.3]],
	"ribbon": [[0.14, 0.34, 0.24, 0.2, 0.38, 0.18, 0.48, 0.3, 0.48, 0.5, 0.52, 0.7, 0.62, 0.82, 0.76, 0.8, 0.86, 0.66], [0.62, 0.24, 0.82, 0.18]],
	"eye": [[0.1, 0.5, 0.3, 0.3, 0.5, 0.24, 0.7, 0.3, 0.9, 0.5, 0.7, 0.7, 0.5, 0.76, 0.3, 0.7, 0.1, 0.5]],
	"book": [[0.5, 0.26, 0.34, 0.18, 0.12, 0.2, 0.12, 0.76, 0.34, 0.74, 0.5, 0.82, 0.66, 0.74, 0.88, 0.76, 0.88, 0.2, 0.66, 0.18, 0.5, 0.26, 0.5, 0.82]],
	"drop": [[0.5, 0.14, 0.68, 0.44, 0.74, 0.62, 0.66, 0.78, 0.5, 0.86, 0.34, 0.78, 0.26, 0.62, 0.32, 0.44, 0.5, 0.14]],
	"bulb": [[0.4, 0.62, 0.4, 0.76, 0.6, 0.76, 0.6, 0.62], [0.44, 0.88, 0.56, 0.88]],
	"mask": [[0.18, 0.22, 0.5, 0.3, 0.82, 0.22, 0.8, 0.56, 0.66, 0.78, 0.5, 0.86, 0.34, 0.78, 0.2, 0.56, 0.18, 0.22], [0.32, 0.46, 0.43, 0.46], [0.57, 0.46, 0.68, 0.46], [0.38, 0.62, 0.5, 0.7, 0.62, 0.62]],
	"bubble": [[0.14, 0.2, 0.86, 0.2, 0.86, 0.66, 0.5, 0.66, 0.34, 0.84, 0.34, 0.66, 0.14, 0.66, 0.14, 0.2], [0.3, 0.36, 0.7, 0.36], [0.3, 0.5, 0.56, 0.5]],
	"arrows": [[0.2, 0.36, 0.8, 0.36], [0.66, 0.22, 0.8, 0.36, 0.66, 0.5], [0.8, 0.66, 0.2, 0.66], [0.34, 0.52, 0.2, 0.66, 0.34, 0.8]],
	"note": [[0.4, 0.74, 0.4, 0.2, 0.76, 0.14, 0.76, 0.66]],
	"heart": [[0.5, 0.84, 0.2, 0.54, 0.14, 0.36, 0.24, 0.2, 0.4, 0.2, 0.5, 0.34, 0.6, 0.2, 0.76, 0.2, 0.86, 0.36, 0.8, 0.54, 0.5, 0.84]],
	"pen": [[0.16, 0.84, 0.22, 0.62, 0.7, 0.14, 0.86, 0.3, 0.38, 0.78, 0.16, 0.84], [0.6, 0.24, 0.76, 0.4]],
	"mic": [[0.38, 0.2, 0.46, 0.12, 0.54, 0.12, 0.62, 0.2, 0.62, 0.46, 0.54, 0.54, 0.46, 0.54, 0.38, 0.46, 0.38, 0.2], [0.26, 0.44, 0.3, 0.58, 0.42, 0.66, 0.58, 0.66, 0.7, 0.58, 0.74, 0.44], [0.5, 0.66, 0.5, 0.86], [0.36, 0.86, 0.64, 0.86]],
	"star": [[0.5, 0.1, 0.6, 0.38, 0.9, 0.38, 0.66, 0.56, 0.75, 0.86, 0.5, 0.68, 0.25, 0.86, 0.34, 0.56, 0.1, 0.38, 0.4, 0.38, 0.5, 0.1]],
	"crown": [[0.14, 0.76, 0.14, 0.3, 0.34, 0.5, 0.5, 0.2, 0.66, 0.5, 0.86, 0.3, 0.86, 0.76, 0.14, 0.76]],
	"clock": [[0.5, 0.28, 0.5, 0.5, 0.66, 0.6]],
	"steps": [[0.12, 0.82, 0.34, 0.82, 0.34, 0.62, 0.54, 0.62, 0.54, 0.42, 0.74, 0.42, 0.74, 0.22, 0.9, 0.22]],
}
## 圖案中的圓：x、y、半徑。
const CIRCLES: Dictionary[String, Array] = {
	"camera": [[0.5, 0.54, 0.15]], "eye": [[0.5, 0.5, 0.12]], "bulb": [[0.5, 0.38, 0.25]], "note": [[0.3, 0.74, 0.1], [0.66, 0.66, 0.1]], "clock": [[0.5, 0.5, 0.37]],
}
const RARITY_COLORS: Dictionary[String, Color] = {
	"common": UiTokens.PAPER, "fine": UiTokens.SUCCESS, "rare": UiTokens.RARE, "epic": UiTokens.EPIC, "legendary": UiTokens.AMBER,
}

var item: Traits.Trait
## 稀有度由低到高的名次，1 開始。不是隨機天賦時為 0。
var rank: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(50, 62)
	resized.connect(queue_redraw)


## 沒有傳入天賦時為未揭露。
func show_trait(rules: Traits, known: Traits.Trait) -> void:
	item = known
	rank = rules.rarities.find(rules.rarity_of(known)) + 1 if known and known.kind == Traits.Kind.POSITIVE else 0
	queue_redraw()


static func color_of(known: Traits.Trait) -> Color:
	if known == null:
		return UiTokens.MUTED
	if known.kind == Traits.Kind.NEGATIVE:
		return UiTokens.CORAL
	return RARITY_COLORS[known.rarity] if known.kind == Traits.Kind.POSITIVE else UiTokens.PAPER_SHADE


## 在 canvas 的 corner 畫出邊長為 side 的線條圖案。課程的圖示也使用同一組圖案，見 ActivityIcon。
static func draw_motif(canvas: CanvasItem, motif: String, corner: Vector2, side: float, tint: Color, width: float) -> void:
	for stroke: Array in MOTIFS[motif]:
		var points: PackedVector2Array = []
		for index: int in range(0, stroke.size(), 2):
			points.append(corner + Vector2(stroke[index], stroke[index + 1]) * side)
		canvas.draw_polyline(points, tint, width, true)
	for circle: Array in CIRCLES.get(motif, []):
		canvas.draw_arc(corner + Vector2(circle[0], circle[1]) * side, circle[2] * side, 0, TAU, 24, tint, width, true)


func _draw() -> void:
	var side: float = minf(size.x, size.y - 12.0)
	var origin: Vector2 = Vector2((size.x - side) / 2.0, 0)
	var tint: Color = color_of(item)
	draw_rect(Rect2(origin, Vector2(side, side)), Color(UiTokens.INK, 0.7))
	draw_rect(Rect2(origin, Vector2(side, side)).grow(-1), Color(tint, 0.9 if item else 0.45), false, 2.0)
	if item == null:
		var font: Font = get_theme_font("font", "EmphasisLabel")
		draw_string(font, origin + Vector2(0, side * 0.7), "？", HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.56), tint)
		return
	var inner: float = side * 0.74
	var corner: Vector2 = origin + Vector2(side - inner, side - inner) / 2.0
	var width: float = maxf(side * 0.05, 2.0)
	draw_motif(self, item.icon, corner, inner, tint, width)
	_draw_mark(Vector2(size.x / 2.0, side + 7.0), tint)


## 核心為一條橫線，弱點為向下的三角形，隨機天賦以菱形數量代表稀有度。
func _draw_mark(at: Vector2, tint: Color) -> void:
	match item.kind:
		Traits.Kind.CORE:
			draw_line(at - Vector2(14, 0), at + Vector2(14, 0), tint, 4.0)
		Traits.Kind.NEGATIVE:
			draw_colored_polygon([at + Vector2(-7, -4), at + Vector2(7, -4), at + Vector2(0, 5)], tint)
		Traits.Kind.POSITIVE:
			for index: int in rank:
				var middle: Vector2 = at + Vector2((index - (rank - 1) / 2.0) * 11.0, 0)
				draw_colored_polygon([middle + Vector2(0, -5), middle + Vector2(4.5, 0), middle + Vector2(0, 5), middle + Vector2(-4.5, 0)], tint)
