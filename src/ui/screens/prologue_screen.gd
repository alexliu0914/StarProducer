class_name PrologueScreen
extends GameScreen
## 開場劇情。整個畫面都可點，逐頁顯示。

var _page: int = 0
var _pages: Array[String] = []
var _fade: Tween


func _setup() -> void:
	(%Background as ArtView).asset_id = context.world.prologue_background
	var catalog: Catalog = context.content.catalog
	for page: String in context.world.prologue_pages:
		_pages.append(page.format({"cash": UiTokens.money(catalog.starting_cash), "rent": UiTokens.money(catalog.rent)}))
	%AdvanceButton.pressed.connect(advance)
	%SkipButton.pressed.connect(_finish)
	%AdvanceButton.grab_focus(true)
	_show_page()


func advance() -> void:
	if _page == _pages.size() - 1:
		_finish()
		return
	_page += 1
	_show_page()


func _show_page() -> void:
	%StoryLabel.text = _pages[_page]
	%PageLabel.text = "%d／%d" % [_page + 1, _pages.size()]
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(%StoryLabel, "modulate:a", 1.0, 0.5).from(0.0)


func _finish() -> void:
	restart_at(Routes.OFFICE)
