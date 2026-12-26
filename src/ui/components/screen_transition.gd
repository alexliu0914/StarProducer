class_name ScreenTransition
extends Control
## 換場：在換場期間擋住觸控，並以交叉淡化換到新畫面。
##
## 舊畫面的文字先淡出，新畫面的才淡入，因此不會交疊。背景相同時完全不動，不同時才在兩張
## 之間交叉淡化。不擷取畫面也不使用 Viewport，舊畫面在動畫結束時立即釋放。

## 文字與按鈕淡出占整段時間的比例，其餘用來淡入。
const OUT_SHARE: float = 0.45

## 結束今天時蓋在畫面上的暗色，0 為完全透明。
var _dark: float = 0.0:
	set(value):
		_dark = value
		queue_redraw()
## 新畫面載入完成的時刻，保護時間由此起算。
var _loaded_at: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_blocking() -> bool:
	return mouse_filter == Control.MOUSE_FILTER_STOP


## make 建立新畫面並放在舊畫面上方，discard 釋放舊畫面。seconds 為 0 時立即切換。
func play(old: GameScreen, make: Callable, discard: Callable, kind: Motion.Kind, seconds: float, guard_msec: int) -> void:
	var unlock_at: int = Time.get_ticks_msec() + guard_msec
	mouse_filter = Control.MOUSE_FILTER_STOP
	if old:
		# 離開中的畫面停在最後的樣子，不再更新也不能取得焦點。
		old.process_mode = Node.PROCESS_MODE_DISABLED
		old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if seconds <= 0.0 or old == null:
		if old:
			discard.call()
		make.call()
		if guard_msec > 0:
			# 載入可能比保護時間還久，因此從載入完成後才起算。
			await get_tree().process_frame
			unlock_at = Time.get_ticks_msec() + guard_msec
	elif kind == Motion.Kind.END_DAY:
		await _dim(make, discard, seconds)
	else:
		await _crossfade(old, make, discard, seconds)
	if seconds > 0.0 and old:
		unlock_at = _loaded_at + guard_msec
	while Time.get_ticks_msec() < unlock_at:
		await get_tree().process_frame
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 淡暗、更換、再亮起，表示時間經過。
func _dim(make: Callable, discard: Callable, seconds: float) -> void:
	var down: Tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	down.tween_property(self, "_dark", 1.0, seconds * OUT_SHARE)
	await down.finished
	discard.call()
	make.call()
	await _loaded()
	var up: Tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(self, "_dark", 0.0, seconds * (1.0 - OUT_SHARE))
	await up.finished


## 等載入造成的停頓過去。停頓會算進下一格的時間，只等一格的話，動畫一開始就會被跳過大半。
func _loaded() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_loaded_at = Time.get_ticks_msec()


## 同一個人站在同一個位置，例如談判桌與對話之間。
static func _has_same_character(old: GameScreen, fresh: GameScreen) -> bool:
	return old.has_node("Character") and fresh.has_node("Character") \
		and (old.get_node("Character") as CharacterView).looks_like(fresh.get_node("Character"))


## 另一個畫面有完全相同的暗角，例如談判桌與正式合約之間。
static func _is_same_scrim(layer: CanvasItem, other: GameScreen) -> bool:
	var twin: Node = other.get_node_or_null(NodePath(layer.name))
	return layer is Scrim and twin is Scrim and (layer as Scrim).looks_like(twin)


## 談判桌與正式合約都有同一張紙。舊的文字淡出後，新的還沒出現前，紙張不可消失，否則像閃一下。
## 襯底放在舊畫面裡，隨舊畫面一起釋放。
static func _keep_paper(old: GameScreen, fresh: GameScreen) -> void:
	var before: Control = old.get_node_or_null("%Paper")
	var after: Control = fresh.get_node_or_null("%Paper")
	if before == null or after == null:
		return
	var area: Rect2 = before.get_global_rect().intersection(after.get_global_rect())
	var paper: ContractPaper = ContractPaper.new()
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	old.add_child(paper)
	old.move_child(paper, old.safe_area.get_index())
	paper.position = area.position - old.global_position
	paper.size = area.size


## 文字與按鈕先出後進。人物全程互相淡化，中間不會空無一人。
## 暗角則先進後出，兩層半透明疊起來比單獨一層淺，同時淡化會讓畫面下緣忽然變亮。
func _crossfade(old: GameScreen, make: Callable, discard: Callable, seconds: float) -> void:
	var fresh: GameScreen = make.call()
	var from: ArtView = old.get_node("Background")
	var to: ArtView = fresh.get_node("Background")
	var is_same: bool = from.asset_id == to.asset_id and from.tint == to.tint
	var entering: Array[CanvasItem] = _layers(fresh)
	var stays: bool = is_same and _has_same_character(old, fresh)
	var shown: Array[float] = []
	for layer: CanvasItem in entering:
		shown.append(layer.modulate.a)
		layer.modulate.a = 0.0
	to.modulate.a = 0.0
	await _loaded()
	var leaving: Array[CanvasItem] = _layers(old)
	if stays:
		_keep_paper(old, fresh)
	# 兩張背景都放到人物與暗角之下，新背景淡入時才不會先蓋掉舊的暗角。
	from.z_index = -2
	to.z_index = -1
	var tween: Tween = create_tween().set_parallel()
	tween.tween_interval(seconds)
	var out: float = seconds * OUT_SHARE
	for layer: CanvasItem in leaving:
		if stays and (layer is CharacterView or _is_same_scrim(layer, fresh)):
			continue
		if layer is Scrim:
			tween.tween_property(layer, "modulate:a", 0.0, seconds - out).set_delay(out)
		else:
			tween.tween_property(layer, "modulate:a", 0.0, seconds if layer is CharacterView else out)
	for index: int in entering.size():
		var layer: CanvasItem = entering[index]
		if stays and (layer is CharacterView or _is_same_scrim(layer, old)):
			tween.tween_callback(layer.set_indexed.bind("modulate:a", shown[index])).set_delay(seconds)
		elif layer is Scrim:
			tween.tween_property(layer, "modulate:a", shown[index], out)
		elif layer is CharacterView:
			tween.tween_property(layer, "modulate:a", shown[index], seconds)
		else:
			tween.tween_property(layer, "modulate:a", shown[index], seconds - out).set_delay(out)
	if not is_same:
		tween.tween_property(to, "modulate:a", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	# 背景相同時整段都沒有動過，此時才由新畫面接手，看不出差別。
	to.modulate.a = 1.0
	to.z_index = 0
	discard.call()


## 背景以外的每一層：人物、暗角、介面與視窗。
func _layers(screen: GameScreen) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	for child: Node in screen.get_children():
		if child is CanvasItem and child.name != &"Background":
			result.append(child)
	return result


func _draw() -> void:
	if _dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiTokens.INK, _dark))
