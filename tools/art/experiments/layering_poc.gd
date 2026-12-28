extends SceneTree
## 表情分層的技術驗證。在獨立專案中以遊戲相同的繪圖方式疊合圖層，輸出畫面與量測值。
## 只由 layering.py 呼叫，需要顯示環境。不使用也不修改正式的角色顯示系統。

const EXPRESSIONS: Array[String] = ["neutral", "happy", "confident", "tired", "down", "surprised"]
## 名稱: [畫面大小, 立繪高度]。依序為地點畫面、720p 對話半身，以及 S23 Ultra 原始解析度的對話半身。
const VIEWS: Dictionary[String, Array] = {
	"full_720p": [Vector2i(1280, 720), 470.0], "bust_720p": [Vector2i(1280, 720), 1620.6], "bust_s23": [Vector2i(3088, 1440), 3241.3],
}
const PATCH_SHADER: String = """
shader_type canvas_item;
uniform sampler2D patch : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 area;
void fragment() {
	vec2 at = (UV - area.xy) / area.zw;
	vec4 top = texture(patch, at);
	float inside = step(0.0, at.x) * step(at.x, 1.0) * step(0.0, at.y) * step(at.y, 1.0);
	COLOR = vec4(mix(COLOR.rgb, top.rgb, top.a * inside), COLOR.a);
}
"""

var _output: String
var _spec: Dictionary
var _results: Dictionary = {"renders": {}, "switch_ms": {}, "memory": {}}


class Figure extends Control:
	var layers: Array[Texture2D] = []
	var rects: Array[Rect2] = []

	func _draw() -> void:
		for index: int in layers.size():
			draw_texture_rect(layers[index], rects[index], false)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_output = OS.get_cmdline_user_args()[0]
	_spec = JSON.parse_string(FileAccess.get_file_as_string("res://spec.json"))
	for character: String in _spec["characters"]:
		await _measure_memory(character)
		await _measure_switching(character)
		for view: String in VIEWS:
			for scheme: String in _spec["schemes"]:
				for expression: String in EXPRESSIONS:
					await _render(character, view, scheme, expression)
	FileAccess.open(_output.path_join("godot.json"), FileAccess.WRITE).store_string(JSON.stringify(_results, " ", true))
	quit(0)


func _path(character: String, name: String) -> String:
	return "res://%s/%s.webp" % [character, name]


## 一種架構在某個表情需要的圖層：貼圖路徑，以及在立繪上的像素範圍。
func _layers(character: String, scheme: String, expression: String) -> Array:
	var whole: Rect2 = Rect2(0, 0, _spec["canvas"][0], _spec["canvas"][1])
	match scheme:
		"full":
			return [[_path(character, "full_" + expression), whole]]
		"parts", "parts_unaligned", "parts_thin", "parts_thin_clean":
			var layers: Array = [[_path(character, "clean" if scheme == "parts_thin_clean" else "base"), whole]]
			var areas: Dictionary = _spec["characters"][character]["parts_unaligned" if scheme == "parts_unaligned" else "parts"]
			for part: String in areas:
				layers.append([_path(character, "%s_%s_%s" % [_spec["schemes"][scheme], part, expression]), _rect(areas[part])])
			return layers
	return [[_path(character, "base95" if scheme == "overlay_95" else "base"), whole], [_path(character, "%s_%s" % [_spec["schemes"][scheme], expression]), _rect(_spec["characters"][character]["patch"])]]


func _rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])


func _build(character: String, scheme: String, expression: String, figure: Rect2) -> Figure:
	var node: Figure = Figure.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ratio: float = figure.size.x / _spec["canvas"][0]
	var layers: Array = _layers(character, scheme, expression)
	if scheme == "bake":
		node.layers = [_bake(layers)]
		node.rects = [figure]
		return node
	for layer: Array in layers:
		node.layers.append(load(layer[0]) as Texture2D)
		node.rects.append(Rect2(figure.position + layer[1].position * ratio, layer[1].size * ratio))
	if scheme == "shader":
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = Shader.new()
		material.shader.code = PATCH_SHADER
		material.set_shader_parameter("patch", node.layers[1])
		var area: Rect2 = layers[1][1]
		material.set_shader_parameter("area", Vector4(area.position.x / _spec["canvas"][0], area.position.y / _spec["canvas"][1],
			area.size.x / _spec["canvas"][0], area.size.y / _spec["canvas"][1]))
		node.material = material
		node.layers = [node.layers[0]]
		node.rects = [figure]
	return node


## 在記憶體中合成一張完整的立繪，重新產生 mipmap 後才上傳。
func _bake(layers: Array) -> ImageTexture:
	var image: Image = (load(layers[0][0]) as Texture2D).get_image()
	image.clear_mipmaps()
	for layer: Array in layers.slice(1):
		var patch: Image = (load(layer[0]) as Texture2D).get_image()
		patch.clear_mipmaps()
		patch.convert(Image.FORMAT_RGBA8)
		image.blend_rect(patch, Rect2i(Vector2i.ZERO, patch.get_size()), Vector2i(layer[1].position))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _render(character: String, view: String, scheme: String, expression: String) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = VIEWS[view][0]
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ground: ColorRect = ColorRect.new()
	ground.color = Color(0.2, 0.2, 0.25)
	ground.size = Vector2(viewport.size)
	viewport.add_child(ground)
	var height: float = VIEWS[view][1]
	var size: Vector2 = Vector2(height * _spec["canvas"][0] / _spec["canvas"][1], height)
	# 位置刻意不落在整數像素，與遊戲以比例定位的結果相同。
	var focus: Vector2 = Vector2(0.5, 0.5) if view.begins_with("full") else Vector2(0.5485, 0.148)
	var figure: Rect2 = Rect2(Vector2(viewport.size) * Vector2(0.6137, 0.4391) - size * focus, size)
	viewport.add_child(_build(character, scheme, expression, figure))
	root.add_child(viewport)
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	var face: Rect2 = _rect(_spec["characters"][character]["patch"]).grow(24)
	var ratio: float = size.x / _spec["canvas"][0]
	var area: Rect2i = Rect2i(Rect2(figure.position + face.position * ratio, face.size * ratio)).intersection(Rect2i(Vector2i.ZERO, viewport.size))
	var key: String = "%s-%s-%s-%s" % [character, view, scheme, expression]
	image.get_region(area).save_png(_output.path_join(key + ".png"))
	var calls: int = RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	# 扣掉底色的一次。
	_results["renders"][key] = calls - 1
	viewport.queue_free()
	await process_frame


## 同一位人物六種表情都留在記憶體時的貼圖用量。
func _measure_memory(character: String) -> void:
	for scheme: String in ["full", "overlay", "parts"]:
		await _settle()
		var before: int = _texture_memory()
		var held: Array[Texture2D] = []
		for expression: String in EXPRESSIONS:
			for layer: Array in _layers(character, scheme, expression):
				held.append(load(layer[0]) as Texture2D)
			if expression == "neutral":
				_results["memory"]["%s-%s-one" % [character, scheme]] = _texture_memory() - before
		_results["memory"]["%s-%s-six" % [character, scheme]] = _texture_memory() - before
		held.clear()


## 換到還沒載入的表情所需時間，含讀檔、解碼與上傳。取九次的中位數。
func _measure_switching(character: String) -> void:
	for scheme: String in ["full", "overlay", "parts", "bake"]:
		var base: Texture2D = load(_path(character, "base")) if scheme != "full" else null
		var samples: Array[float] = []
		for round_index: int in 9:
			var layers: Array = _layers(character, scheme, EXPRESSIONS[1 + round_index % 5])
			var started: int = Time.get_ticks_usec()
			var held: Array[Texture2D] = []
			if scheme == "bake":
				held.append(_bake(layers))
			else:
				for layer: Array in layers:
					held.append(load(layer[0]) as Texture2D)
			RenderingServer.force_sync()
			samples.append((Time.get_ticks_usec() - started) / 1000.0)
			held.clear()
			await _settle()
		samples.sort()
		_results["switch_ms"]["%s-%s" % [character, scheme]] = samples[4]
		base = null


func _settle() -> void:
	for frame: int in 3:
		await process_frame


func _texture_memory() -> int:
	RenderingServer.force_sync()
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
