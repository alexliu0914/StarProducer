class_name TitleScreen
extends GameScreen
## 標題畫面：新遊戲、讀檔、設定與離開。

## 供測試在加入場景前替換設定檔。
var settings: SettingsStore:
	get:
		return context.settings
	set(value):
		context = UiContext.new(SaveStore.new(), value)


func _setup() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version")
	%VersionLabel.text = "版本 %s　P1.3A 畫面原型" % version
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
	var body: String = "這是畫面原型，可以從開場走到簽約確認。正式簽約與每週行程會在之後的版本開放。"
	var warning: String = _autosave_warning()
	if warning:
		body += "\n\n" + warning
	modal.confirm("開發中", body, "開始新遊戲", _start, "返回")


## 自動存檔只有一份，新遊戲簽約後就會取代它，因此先告知玩家。
func _autosave_warning() -> String:
	var existing: LoadResult = context.service.inspect(SaveStore.Slot.AUTO)
	match existing.status:
		LoadResult.Status.EMPTY, LoadResult.Status.DAMAGED:
			return ""
		LoadResult.Status.LOADED, LoadResult.Status.RECOVERED:
			return "自動存檔裡有第 %d 週的進度。新遊戲簽下藝人後會取代它，想保留的話，請先讀取並存到手動存檔槽。" % existing.session.state.week
	return "自動存檔槽裡有目前無法讀取的存檔，新遊戲將無法自動存檔。請先到「讀取存檔」查看。"


func _start() -> void:
	context.prototype = PrototypeState.new()
	context.service.start_new_game(int(Time.get_unix_time_from_system() * 1000.0))
	restart_at(Routes.PROLOGUE)
