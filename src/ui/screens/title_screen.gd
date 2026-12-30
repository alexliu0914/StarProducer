class_name TitleScreen
extends GameScreen
## 標題畫面：新遊戲、讀檔、設定與離開。


func _setup() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version")
	%VersionLabel.text = "版本 %s　P1.3E 開發版" % version
	%StartButton.pressed.connect(_ask_to_start)
	%LoadButton.pressed.connect(go_to.bind(Routes.SAVES, {"saving": false}))
	%SettingsButton.pressed.connect(modal.show_settings)
	%QuitButton.pressed.connect(_quit)
	%StartButton.grab_focus(true)
	if context.service == null:
		push_error("內容資料驗證失敗：%s" % "；".join(context.content.errors))
		%StartButton.disabled = true
		%LoadButton.disabled = true
		modal.notice("資料異常", "遊戲資料未通過檢查，請重新安裝。")
		return
	context.service.close_game()
	%LoadButton.disabled = SaveStore.Slot.values().all(_is_empty)
	print("StarProducer %s 啟動完成" % version)


## 標題是第一個畫面，返回鍵代表離開遊戲。桌面的 Esc 鍵不離開，避免誤觸。
func _on_back() -> void:
	if not Input.is_action_just_pressed("ui_cancel"):
		_quit()


func _quit() -> void:
	get_tree().quit()


func _is_empty(slot: SaveStore.Slot) -> bool:
	return context.service.inspect(slot).status == LoadResult.Status.EMPTY


func _ask_to_start() -> void:
	var note: String = "開發版本：目前可以探索城市、簽下一位新人並安排每週行程。執行行程與週報還沒有開放。"
	var warning: Array[String] = _autosave_warning()
	if warning.is_empty():
		modal.confirm("開發中", note, "開始新遊戲", _start, "返回")
	else:
		modal.confirm(warning[0], warning[1], "開始新遊戲", _start, "返回")


## 探索與自動存檔各只有一份，新遊戲會依序取代它們，因此先告知玩家。
## 回傳標題與說明，不需要提醒時為空。
func _autosave_warning() -> Array[String]:
	var replaced: Array[String] = []
	var blocked: Array[String] = []
	for slot: SaveStore.Slot in [SaveStore.Slot.EXPLORE, SaveStore.Slot.AUTO]:
		var existing: LoadResult = context.service.inspect(slot)
		match existing.status:
			LoadResult.Status.EMPTY, LoadResult.Status.DAMAGED:
				pass
			LoadResult.Status.LOADED, LoadResult.Status.RECOVERED:
				var origin: String = ""
				if existing.status == LoadResult.Status.RECOVERED:
					origin = "（%s）" % SaveTicket.RECOVERY_NAMES[existing.source]
				if slot == SaveStore.Slot.EXPLORE:
					replaced.append("探索存檔裡有還沒簽約的進度%s，新遊戲開始探索後就會被取代。" % origin)
				else:
					replaced.append("自動存檔裡有第 %d 週的進度%s，新遊戲簽下藝人後就會被取代。" % [existing.session.state.week, origin])
			_:
				blocked.append("「%s」" % SavesScreen.SLOT_NAMES[slot])
	if replaced.is_empty() and blocked.is_empty():
		return []
	# 兩個欄位各自寫入，一個讀不出來時，另一個仍會被取代，因此兩種說明都要給。
	var lines: Array[String] = []
	if not blocked.is_empty():
		lines.append("%s的欄位裡有目前讀不出來的檔案，不會被覆蓋，也無法自動存檔。請先到「讀取存檔」查看。" % "和".join(blocked))
	if not replaced.is_empty():
		lines.append_array(replaced)
		lines.append("想保留的話，請先讀取，再另存一份。")
	return ["新遊戲無法自動存檔" if not blocked.is_empty() else "自動存檔會被取代", "\n".join(lines)]


func _start() -> void:
	context.history.clear()
	context.service.start_new_game(int(Time.get_unix_time_from_system() * 1000.0))
	restart_at(Routes.PROLOGUE)
