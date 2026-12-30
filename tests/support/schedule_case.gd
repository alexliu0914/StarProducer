class_name ScheduleCase
extends TestCase
## 本週行程畫面的測試共用的操作：以真實按鈕進入、選活動與連續填入。

const AUTO: SaveStore.Slot = SaveStore.Slot.AUTO
const ONE: SaveStore.Slot = SaveStore.Slot.MANUAL_1
## 示範的 13 格：6 格打工、3 堂歌藝、2 堂創作、2 堂魅力。與 P1.4A 估算點擊次數時相同的數量。
const EXAMPLE: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "vocal": [1, 7, 13], "idea_sparks": [4, 16], "posture": [10, 19]}

var _gallery: ScreenGallery
var _viewport: SubViewport
var _taps: int = 0


class SwitchableFiles extends SaveFiles:
	var is_broken: bool = false
	var writes: int = 0

	func write(path: String, bytes: PackedByteArray) -> Error:
		writes += 1
		return ERR_FILE_CANT_WRITE if is_broken else super(path, bytes)


## 剛簽約，停在工作室，自動槽就是這一局。
func _signed(artist_id: String = "mu", files: SaveFiles = null) -> AppShell:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	tree.root.add_child(_viewport)
	_gallery = ScreenGallery.create(_viewport, ArtLibrary.new(), files)
	_gallery.show("13-office-mu" if artist_id == "mu" else "13b-office-yuan")
	_gallery.shell.context.service.autosave()
	await tree.process_frame
	return _gallery.shell


func _board(artist_id: String = "mu", files: SaveFiles = null) -> AppShell:
	var shell: AppShell = await _signed(artist_id, files)
	shell.open(Routes.SCHEDULE)
	await tree.process_frame
	return shell


func tear_down() -> void:
	SafeFrame.simulated_insets = Vector4.ZERO
	if _gallery:
		_gallery.clean()
		_viewport.queue_free()
		_gallery = null


func _session(shell: AppShell) -> GameSession:
	return shell.context.service.session


func _plan(shell: AppShell) -> Dictionary:
	return _session(shell).current_plan().slots


func _node(shell: AppShell, path: String) -> Node:
	return shell.screen.get_node_or_null("%" + path)


## 玩家看得到而且能按的按鈕才按得下去。
func _tap(shell: AppShell, path: String) -> bool:
	var button: Button = _node(shell, path)
	var is_ready: bool = button != null and button.is_visible_in_tree() and not button.disabled
	check(is_ready, "%s 應可按" % path)
	if is_ready:
		_taps += 1
		button.pressed.emit()
	return is_ready


func _slot(slot: int) -> String:
	return "Board/Slot%d" % slot


func _card(id: String) -> String:
	return "Picker/Card_%s" % id


func _text(shell: AppShell, label: String) -> String:
	var found: Node = _node(shell, label)
	return found.get("text") if (found is Label or found is Button) and (found as Control).is_visible_in_tree() else ""


## 畫面上看得到的全部文字。
func _texts(node: Node) -> String:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return ""
	var result: String = str(node.get("text")) + "\n" if node is Label or node is Button else ""
	for child: Node in node.get_children():
		result += _texts(child)
	return result


func _back(shell: AppShell) -> void:
	shell.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame


func _choose(shell: AppShell, slot: int, id: String) -> void:
	_tap(shell, _slot(slot))
	_tap(shell, _card(id))
	_tap(shell, "ConfirmButton")


func _fill_with(shell: AppShell, id: String) -> void:
	_tap(shell, "FillButton")
	_tap(shell, _card(id))
	_tap(shell, "ConfirmButton")


func _stored() -> GameSession:
	return _gallery.store.load_slot(AUTO, ContentLoader.load_catalog().catalog).session


## 等保護時間過去。以實際經過的時間判斷，機器忙碌時也不會提早。
func _until_ready(shell: AppShell) -> void:
	while Time.get_ticks_msec() <= shell.screen._ready_at:
		await tree.process_frame
