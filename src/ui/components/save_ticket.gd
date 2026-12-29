class_name SaveTicket
extends Button
## 一個存檔槽，畫成票根。左側是槽名，右側是進度。

const TEAR: float = 104.0
## 附在資金後面的說明。安排行程是最常見的階段，不另外標示。
const PHASE_NOTES: Dictionary[GameState.Phase, String] = {
	GameState.Phase.PLANNING: "",
	GameState.Phase.REPORT: " 週報",
	GameState.Phase.FINISHED: " 結束",
}
## 沒有可顯示的進度時，標題與說明。
const STATUS_TEXTS: Dictionary[LoadResult.Status, Array] = {
	LoadResult.Status.EMPTY: ["空白欄位", ""],
	LoadResult.Status.DAMAGED: ["存檔損壞", "存檔和備份都讀不出來。"],
	LoadResult.Status.UNREADABLE: ["暫時無法讀取", "請稍後再試一次。"],
	LoadResult.Status.NEWER_SCHEMA: ["較新的存檔", "請先更新遊戲。"],
	LoadResult.Status.INCOMPATIBLE_CATALOG: ["版本不同的存檔", "這個版本無法讀取。"],
	LoadResult.Status.MIGRATION_FAILED: ["無法升級的存檔", "原檔已保留。"],
	LoadResult.Status.RETIRED_SCHEMA: ["不再支援的舊版存檔", "版本太舊，這個版本已經無法讀取。原檔沒有更動。"],
	LoadResult.Status.REJECTED: ["受保護的存檔", "與這個版本的規則不符，原檔沒有更動。"],
}

## RECOVERED 的來源。中斷的存檔可能是最新進度，不可稱為備份。
const RECOVERY_NAMES: Dictionary[LoadResult.Source, String] = {
	LoadResult.Source.BACKUP: "從備份恢復",
	LoadResult.Source.INTERRUPTED: "中斷存檔恢復",
}
## 備份代表正式檔出了問題，用警示色。中斷的存檔已完整救回，用一般強調色。
const RECOVERY_COLORS: Dictionary[LoadResult.Source, Color] = {
	LoadResult.Source.BACKUP: UiTokens.DANGER,
	LoadResult.Source.INTERRUPTED: UiTokens.DUSK,
}

@onready var _portrait: PortraitView = %Portrait


func _init() -> void:
	theme_type_variation = "BareButton"
	for changed: Signal in [focus_entered, focus_exited, mouse_entered, mouse_exited, resized, button_down, button_up]:
		changed.connect(queue_redraw)


func show_slot(library: ArtLibrary, catalog: Catalog, slot_name: String, result: LoadResult) -> void:
	%SlotLabel.text = slot_name
	var state: GameState = result.session.state if result.session else null
	_portrait.visible = state != null and state.artist != null
	# 沒有頭像時，讓文字離撕線遠一點。
	%Gap.visible = not _portrait.visible
	if state == null:
		%HeadlineLabel.text = STATUS_TEXTS[result.status][0]
		%DetailLabel.text = STATUS_TEXTS[result.status][1]
		%TimeLabel.text = ""
	else:
		_portrait.setup(library, state.artist.id if state.artist else "")
		%HeadlineLabel.text = "%s %s" % [TopBar.date_text(state), catalog.artists[state.artist.id].name if state.artist else "尚未簽約"]
		%DetailLabel.text = "%s 元%s" % [UiTokens.money(state.cash), _met_note(state) if state.phase == GameState.Phase.SCOUTING else PHASE_NOTES[state.phase]]
		%TimeLabel.text = _local_time(result.saved_at)
	%SourceLabel.visible = result.status == LoadResult.Status.RECOVERED
	if %SourceLabel.visible:
		%SourceLabel.text = RECOVERY_NAMES[result.source]
		%SourceLabel.add_theme_color_override("font_color", RECOVERY_COLORS[result.source])
	%DetailLabel.visible = not %DetailLabel.text.is_empty()
	%TimeLabel.visible = not %TimeLabel.text.is_empty()
	queue_redraw()


## 簽約前沒有藝人可顯示，改以見過幾位新人表示。
static func _met_note(state: GameState) -> String:
	var met: int = 0
	for candidate: CandidateState in state.candidates.values():
		met += int(candidate.has(CandidateState.Mark.MET))
	return "　見過 %d 位" % met if met else ""


## 存檔記錄 UTC 時間，顯示時換成裝置所在時區。
static func _local_time(unix_time: int) -> String:
	var bias: int = Time.get_time_zone_from_system()["bias"]
	return Time.get_datetime_string_from_unix_time(unix_time + bias * 60, true).left(16)


func _draw() -> void:
	var active: bool = has_focus(true) or is_hovered()
	var paper: Color = UiTokens.PAPER_SHADE.lerp(UiTokens.INK, 0.35) if disabled else UiTokens.PAPER
	if button_pressed:
		paper = UiTokens.PAPER_SHADE
	var rect: Rect2 = Rect2(Vector2.ZERO, size).grow(-4)
	Ticket.draw_on(self, rect, TEAR, UiTokens.AMBER if active and not disabled else paper, Color(UiTokens.INK, 0.35))
	if active and not disabled:
		Ticket.draw_on(self, rect.grow(-5), TEAR - 5, paper, Color(UiTokens.INK, 0.35))
