class_name IconView
extends TextureRect
## 單色圖示。素材為白色線條，顏色由這裡決定。


static func create(library: ArtLibrary, icon_id: String, edge: float, color: Color) -> IconView:
	var view: IconView = IconView.new()
	view.texture = library.texture(icon_id)
	view.custom_minimum_size = Vector2(edge, edge)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	view.modulate = color
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view
