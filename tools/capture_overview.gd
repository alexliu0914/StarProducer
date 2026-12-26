extends SceneTree
## 把 capture_screens 產生的截圖拼成一張附標題的總覽。需要顯示環境。
## 用法：godot --script res://tools/capture_overview.gd -- 截圖目錄 輸出檔案

const COLUMNS: int = 3
const TILE_WIDTH: int = 960
const CAPTION: int = 64
const GAP: int = 24


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for screen_name: String in ScreenGallery.NAMES:
		var image: Image = Image.load_from_file(arguments[0].path_join(screen_name + ".png"))
		var height: int = roundi(TILE_WIDTH * image.get_height() / float(image.get_width()))
		image.resize(TILE_WIDTH, height, Image.INTERPOLATE_LANCZOS)
		var tile: VBoxContainer = VBoxContainer.new()
		var caption: Label = Label.new()
		caption.theme_type_variation = "EmphasisLabel"
		caption.text = "%s　%s" % [screen_name.get_slice("-", 0), ScreenGallery.NAMES[screen_name]]
		caption.custom_minimum_size.y = CAPTION
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(caption)
		var view: TextureRect = TextureRect.new()
		view.texture = ImageTexture.create_from_image(image)
		tile.add_child(view)
		grid.add_child(tile)
	var viewport: SubViewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var back: ColorRect = ColorRect.new()
	back.color = UiTokens.INK
	viewport.add_child(back)
	viewport.add_child(grid)
	grid.position = Vector2(GAP, GAP)
	root.add_child(viewport)
	await process_frame
	viewport.size = grid.get_combined_minimum_size() + Vector2(GAP, GAP) * 2.0
	back.size = viewport.size
	for frame: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var error: Error = viewport.get_texture().get_image().save_png(arguments[1])
	print("%s %s" % [arguments[1], error_string(error)])
	quit(0 if error == OK else 1)
