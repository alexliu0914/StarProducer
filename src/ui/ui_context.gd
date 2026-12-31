class_name UiContext
extends RefCounted
## 所有畫面共用的服務。畫面不自行建立服務，因此測試可以整組替換。

var settings: SettingsStore
var motion: Motion
var art: ArtLibrary
var content: ContentLoader
## 內容資料異常時為 null，此時只能停在標題畫面。
var service: GameService
var world: World
var read_log: ReadLog
var history: DialogueHistory = DialogueHistory.new()
## 玩家選擇的雷達圖刻度，離開遊戲前都有效。
var radar_mode: RadarChart.Mode = RadarChart.Mode.AUTO
## 新遊戲的種子。測試替換它，才能重現同一局。
var new_seed: Callable = func() -> int: return int(Time.get_unix_time_from_system() * 1000.0)


func _init(
	store: SaveStore = SaveStore.new(),
	settings_store: SettingsStore = SettingsStore.new(),
	library: ArtLibrary = ArtLibrary.new(),
	log: ReadLog = ReadLog.new(),
) -> void:
	settings = settings_store
	settings.load_settings()
	motion = Motion.new(settings)
	art = library
	content = ContentLoader.load_all()
	if content.story:
		service = GameService.new(content.catalog, store, content.story)
	world = World.load_world()
	read_log = log


## 目前遊戲的狀態。還沒開始遊戲時為 null。
func state() -> GameState:
	return service.session.state if service and service.session else null
