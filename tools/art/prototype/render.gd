extends SceneTree
## 在獨立專案中繪製覆蓋圖原型與對照組，輸出畫面供 overlay_acceptance.py 比較。需要顯示環境。

const ExpressionFigure = preload("res://expression_figure.gd")

## 名稱: [畫面大小, 立繪高度, 人物定位點, 對應到立繪的位置]。與遊戲的地點畫面、720p 對話及 S23 Ultra 對話相同。
## full1440 是 S23 Ultra 的地點畫面。small 比遊戲的任何畫面都小，只用來檢查較小的 mipmap。
const VIEWS: Dictionary[String, Array] = {
	"full720": [Vector2(1280, 720), 470.0, Vector2(0.615, 0.825), Vector2(0.5, 0.9635)],
	"small": [Vector2(1280, 720), 240.0, Vector2(0.615, 0.825), Vector2(0.5, 0.9635)],
	"full1440": [Vector2(3088, 1440), 940.0, Vector2(0.615, 0.825), Vector2(0.5, 0.9635)],
	"bust720": [Vector2(1280, 720), 1620.6, Vector2(0.6137, 0.4391), Vector2(0.5478, 0.1462)],
	"bust1440": [Vector2(3088, 1440), 3241.3, Vector2(0.6137, 0.4391), Vector2(0.5478, 0.1462)],
}
const MARGIN: float = 16.0

var _output: String


## 分兩次繪製的對照組，用來證明半透明時會疊濃。
class TwoDraws extends Control:
	var figure: Texture2D
	var patch: Texture2D
	var rect: Rect2
	var area: Rect2

	func _draw() -> void:
		draw_texture_rect(figure, rect, false)
		draw_texture_rect(patch, Rect2(rect.position + area.position * rect.size, area.size * rect.size), false)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_output = OS.get_cmdline_user_args()[0]
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://jobs.json"))
	var layout: Dictionary = {}
	# 每批同時繪製，減少等待的影格。
	for start: int in range(0, jobs.size(), 24):
		var views: Array[SubViewport] = []
		for job: Dictionary in jobs.slice(start, start + 24):
			views.append(_prepare(job, layout))
		await RenderingServer.frame_post_draw
		for index: int in views.size():
			views[index].get_texture().get_image().save_png(_output.path_join(jobs[start + index]["name"] + ".png"))
			views[index].queue_free()
		await process_frame
	FileAccess.open(_output.path_join("layout.json"), FileAccess.WRITE).store_string(JSON.stringify(layout))
	quit(0)


## 只繪製覆蓋圖附近，但人物的位置與大小和整個畫面時完全相同，包含小數部分。
func _prepare(job: Dictionary, layout: Dictionary) -> SubViewport:
	var view: Array = VIEWS[job["view"]]
	var size: Vector2 = Vector2(view[1] * 1136.0 / 1704.0, view[1])
	var figure: Rect2 = Rect2(view[0] * view[2] - size * view[3], size)
	var ratio: float = size.x / 1136.0
	var shown: Rect2 = _rect(job["window"])
	var window: Rect2 = Rect2(figure.position + shown.position * ratio, shown.size * ratio).grow(MARGIN)
	window = Rect2(window.position.floor(), window.size.ceil())
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(window.size)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.add_child(_background(job["background"], view[0], -window.position))
	# 貼圖可以只是立繪的一部分，畫在它原本的位置上。
	var region: Rect2 = _rect(job["region"])
	var rect: Rect2 = Rect2(figure.position - window.position + region.position * ratio, region.size * ratio)
	var placed: Rect2 = _rect(job["area"])
	var area: Rect2 = Rect2((placed.position - region.position) / region.size, placed.size / region.size)
	var node: Control
	var patch: Texture2D = load(job["patch"]) if job["patch"] else null
	if job["draw"] == "twice":
		node = TwoDraws.new()
		node.figure = load(job["figure"])
		node.patch = patch
		node.rect = rect
		node.area = area
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		node = ExpressionFigure.new()
		node.show_look(load(job["figure"]), patch, area)
		node.figure_rect = rect
	node.modulate = Color(job["tint"][0], job["tint"][1], job["tint"][2], job["opacity"])
	viewport.add_child(node)
	root.add_child(viewport)
	# 同一種畫面大小可以有不同的裁切範圍，各自記錄位置。
	layout[job.get("layout", job["view"])] = [figure.position.x - window.position.x, figure.position.y - window.position.y, ratio]
	return viewport


func _rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])


func _background(name: String, screen: Vector2, offset: Vector2) -> Control:
	if name in ["white", "black"]:
		var plain: ColorRect = ColorRect.new()
		plain.color = Color.WHITE if name == "white" else Color.BLACK
		plain.size = Vector2(4096, 4096)
		return plain
	var scene: TextureRect = TextureRect.new()
	scene.texture = load("res://%s.webp" % name)
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scene.position = offset
	scene.size = screen
	return scene
