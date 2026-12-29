extends Control
## 表情顯示原型：以一次繪製畫出立繪與覆蓋圖。只供技術驗證，正式遊戲沒有使用。
##
## 換場時遊戲會改變人物的透明度。分兩次畫時，半透明的臉會疊得比身體濃，因此在著色器內先混合成一張。

const SHADER: String = """
shader_type canvas_item;
uniform sampler2D patch : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 area;
// 變暗、上色與淡化的倍率。片段階段的 COLOR 已經乘過立繪，因此先在這裡取出，才能一起套用到臉。
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec2 at = (UV - area.xy) / area.zw;
	float inside = step(0.0, at.x) * step(at.x, 1.0) * step(0.0, at.y) * step(at.y, 1.0);
	// 在 if 之外取樣，mipmap 的層級才正確。
	vec4 top = texture(patch, at);
	vec4 below = texture(TEXTURE, UV);
	COLOR = vec4(mix(below.rgb, top.rgb, top.a * inside), below.a) * tint;
}
"""

## 立繪在這個元件內的範圍，由外部依腳底或臉部定位。
var figure_rect: Rect2:
	set(value):
		figure_rect = value
		queue_redraw()

static var _shader: Shader
## 必須保留參照，否則貼圖會被釋放。
var _figure: Texture2D


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_look(figure: Texture2D, patch: Texture2D, area: Rect2) -> void:
	_figure = figure
	material = null
	if patch:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var blend: ShaderMaterial = ShaderMaterial.new()
		blend.shader = _shader
		blend.set_shader_parameter("patch", patch)
		blend.set_shader_parameter("area", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
		material = blend
	queue_redraw()


func _draw() -> void:
	if _figure:
		draw_texture_rect(_figure, figure_rect, false)
