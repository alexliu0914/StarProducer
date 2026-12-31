class_name ScreenGallery
extends RefCounted
## 依固定順序開啟每個主要畫面，供版面測試與截圖共用。使用獨立的存檔目錄。

const DIRECTORY: String = "user://gallery_saves"
const SETTINGS_PATH: String = "user://gallery_settings.json"
## 這個種子的江沐禾有節奏感與絕對音感，以正式結算上兩週歌唱課就會發現。
const LEARNING_SEED: int = 13
const READ_LOG_PATH: String = "user://gallery_read_log.json"
## 截圖檔名與標題。
const NAMES: Dictionary[String, String] = {
	"01-title": "標題畫面",
	"01b-new-game-warning": "新遊戲提醒",
	"02-prologue": "開場劇情",
	"03-office": "工作室：尚未簽約",
	"03b-settings": "設定",
	"03c-end-day": "結束今日探索",
	"03d-office-third-day": "工作室：準備期第 3 天",
	"04-city-map": "城市探索地圖",
	"05-riverside": "河岸廣場：剛遇見",
	"05b-riverside-observed": "河岸廣場：觀察並交談後",
	"05c-riverside-ready": "河岸廣場：試演後",
	"06-theatre": "小劇場：剛遇見",
	"06b-theatre-talked": "小劇場：交談後",
	"07-dialogue-mu": "人物對話：江沐禾",
	"07b-dialogue-yuan": "人物對話：許知遠",
	"07c-dialogue-choices": "對話選項",
	"07d-meet-mu": "初次相遇：江沐禾",
	"07e-meet-yuan": "初次相遇：許知遠",
	"07f-studio-mu": "來工作室錄音：江沐禾",
	"07g-mother-yuan": "陪媽媽看戲：許知遠",
	"07h-history": "對話紀錄",
	"07i-skip-read": "快轉讀過的台詞",
	"08-profile-mu-unknown": "人物資料：剛遇見",
	"08b-profile-mu-talked": "人物資料：交談後",
	"08c-profile-mu-auditioned": "人物資料：試演後",
	"08d-profile-yuan-auditioned": "人物資料：許知遠試演後",
	"08g-notes-mu-full": "人物情報：江沐禾的全部情報",
	"08h-notes-yuan-full": "人物情報：許知遠的全部情報",
	"08i-radar-unknown": "能力：六項都還不知道",
	"08e-candidates-partial": "新人筆記：比較中",
	"08f-candidates-ready": "新人筆記：兩位都試演過",
	"09-audition-mu": "試演：江沐禾",
	"09b-audition-mu-reveal": "試演揭露：歌藝",
	"09c-audition-yuan-reveal": "試演揭露：演技",
	"09d-review-yuan": "試演後評價",
	"10-invite-mu": "簽約邀請",
	"10b-terms-mu": "開出條件：江沐禾",
	"10c-terms-yuan": "開出條件：許知遠",
	"10d-talks-mu": "談判桌：江沐禾",
	"10e-talks-raise": "談判桌：準備提出更高的分成",
	"10f-talks-concede": "談判桌：準備讓利到 50%",
	"10g-talks-yuan": "談判桌：許知遠",
	"10h-talks-final": "談判桌：反提案用完",
	"10i-propose-confirm": "提出反提案之前的確認",
	"10j-concern-mu": "詢問顧慮：江沐禾",
	"10k-direction-yuan": "說明培養方向：許知遠",
	"10l-reply-countered": "對方改提折衷的條件",
	"10m-reply-broke": "談判破裂",
	"10n-reopen": "隔天重新接觸",
	"10o-top-mu": "談到 85%：江沐禾的疑慮",
	"10p-top-yuan": "談到 85%：許知遠的疑慮",
	"10q-talks-top": "談判桌：目前談到 85%",
	"10r-talks-old": "談判桌：舊存檔的 25% 條件",
	"11-contract-mu": "正式合約：江沐禾",
	"11b-contract-yuan": "正式合約：許知遠",
	"11c-contract-confirm": "簽約確認視窗",
	"11d-contract-risk": "舊存檔：公司 25% 的風險提示",
	"11e-contract-yuan-risk": "舊存檔：公司 25% 的合約",
	"11f-contract-top": "正式合約：公司 85%",
	"12-signed-mu": "簽約成功：江沐禾",
	"12b-signed-yuan": "簽約成功：許知遠",
	"12c-autosave-failed": "自動存檔失敗",
	"13-office-mu": "簽約後的工作室：江沐禾",
	"13b-office-yuan": "簽約後的工作室：許知遠",
	"13c-profile-signed": "能力：江沐禾完整六項，外圈 500",
	"13h-profile-yuan": "能力：許知遠完整六項",
	"13i-profile-thousand": "能力：手動改用 1000",
	"13j-profile-grown": "能力：實際結算一週後的成長",
	"13k-profile-forced": "能力：超過 500，自動改用 1000（測試數值）",
	"08j-traits-unknown": "天賦：五項都還不知道",
	"08k-traits-auditioned": "天賦：試演後知道一項",
	"13m-traits-mu": "天賦：江沐禾簽約後",
	"13n-traits-yuan": "天賦：許知遠簽約後",
	"13o-traits-learned": "天賦：訓練後發現隨機天賦",
	"13p-traits-legendary": "天賦：全部揭露，史詩與傳奇（指定的天賦）",
	"13q-traits-negative": "天賦：弱點的說明（指定的天賦）",
	"13l-profile-longest": "能力：最長的文字，全部 1000（測試數值）",
	"13d-empty-riverside": "簽約後的河岸廣場",
	"13e-rival-place": "對手所在的小劇場",
	"13f-rival-dialogue": "與對手對話",
	"13g-rival-first-meeting": "初次見面就是對手",
	"15-schedule-empty": "本週行程：全部休息",
	"15b-schedule-mu": "本週行程：江沐禾",
	"15c-schedule-yuan": "本週行程：許知遠",
	"15d-schedule-over": "本週行程：第 4 堂超過每週堂數",
	"15e-schedule-tired": "本週行程：疲勞過高",
	"15f-schedule-debt": "本週行程：公司會欠錢",
	"15g-schedule-bankrupt": "本週行程：公司會破產",
	"15j-schedule-stopped": "本週行程：課程全部因資金不足停課",
	"15k-schedule-full": "本週行程：21 格都有活動",
	"15h-fill": "連續填入：選好活動",
	"15i-fill-refused": "連續填入：不能排入",
	"16-pick": "選活動",
	"16b-pick-advanced": "選活動：還沒解鎖的進階課程",
	"16c-pick-professional": "選活動：還沒解鎖的專業課程",
	"16d-pick-over": "選活動：第 4 堂的限制",
	"16e-pick-fill": "選活動：連續填入",
	"16f-pick-disrupts": "選活動：會影響後面的格子",
	"16g-pick-debt": "選活動：打工改成休息會欠錢",
	"16h-pick-bankrupt": "選活動：打工改成休息會破產",
	"17-report": "週報：升級",
	"17b-report-abilities": "週報明細：能力與雷達圖",
	"17c-report-money": "週報明細：資金",
	"17d-report-fatigue": "週報明細：疲勞",
	"17e-report-days": "週報明細：每天做了什麼",
	"17f-report-debt": "週報：升級但是欠錢",
	"17g-report-debt-days": "週報明細：大部分的課停掉",
	"17h-report-many": "週報：六項能力都升級",
	"17i-report-many-abilities": "週報明細：六項能力都升級",
	"17j-report-stopped": "週報：課程全部停掉",
	"17k-report-worked": "週報：打工的一週",
	"17l-report-rested": "週報：休息的一週",
	"17m-report-last": "週報：最後一週",
	"17n-report-bankrupt": "週報：破產",
	"17o-report-unsaved": "週報：還沒保存",
	"17p-report-problem": "還沒保存：空間不足",
	"17q-report-protected": "還沒保存：自動槽受保護",
	"17r-report-yuan": "週報：許知遠",
	"17s-report-crowded": "週報：兩項升級、發現天賦、欠錢而且還沒保存",
	"17t-report-long-days": "週報明細：最長的課名都停掉",
	"17u-report-not-verified": "還沒保存：讀回驗證失敗",
	"17w-report-in-debt": "週報：一般負債（寬限較長的局）",
	"18-ending": "首月結束",
	"18b-ending-debt": "首月結束：還有欠款",
	"18c-ending-bankrupt": "破產",
	"18d-ending-unsaved": "首月結束：還沒保存",
	"18e-ending-leave": "還沒保存時離開的確認",
	"18f-saves-only": "由週報另存",
	"18g-saved-elsewhere": "手動另存成功",
	"18h-ending-no-practice": "首月結束：整個月沒有上課",
	"18i-ending-abilities": "首月結束：能力（大字模式另外一頁）",
	"19-preview": "執行前確認：正常",
	"19b-preview-over": "執行前確認：超過每週堂數，仍可執行",
	"19c-preview-tired": "執行前確認：太累而停課",
	"19d-preview-last-chance": "執行前確認：最後機會",
	"19e-preview-bankrupt": "執行前確認：會破產",
	"19f-preview-confirm": "執行前確認：破產的二次確認",
	"19g-preview-resting": "執行前確認：全部休息",
	"19h-schedule-illegal": "本週行程：不能執行的行程",
	"19i-preview-week-4": "執行前確認：第 4 週",
	"19j-preview-week-4-debt": "執行前確認：第 4 週會負債",
	"19k-preview-week-4-bankrupt": "執行前確認：第 4 週會破產",
	"19l-preview-many": "執行前確認：六項都成長、停課與負債",
	"19m-preview-unsaved": "執行前確認：行程還沒保存",
	"19n-preview-in-debt": "執行前確認：一般負債（寬限較長的局）",
	"14-saves": "存檔與讀檔",
	"14b-load-problems": "讀檔（各種狀態）",
	"14c-recover-backup": "從備份恢復",
	"14d-recover-interrupted": "中斷存檔恢復",
}

## 截圖用的固定回答，沒有列出的選第一個。
const PICKS: Dictionary[String, String] = {
	"mu_first_ask": "song", "mu_first_song_ask": "wait", "mu_again_kids": "dinner", "mu_audition_how": "enjoy", "mu_audition_pick": "original", "mu_review_ask": "eyes",
	"yuan_first_ask": "differ", "yuan_first_differ_ask": "keep", "yuan_again_read": "stop", "yuan_again_turn": "role", "yuan_audition_open": "free", "yuan_audition_ask": "improv",
}

## 展示用的一週：課程 7、打工 6、休息 8。
const WEEK: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "vocal": [1, 7, 13], "idea_sparks": [4, 16], "posture": [10, 19]}
## 一週有升級、有發現天賦，歌藝多排一堂。
const GOOD_WEEK: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "speech_basics": [1, 7, 13], "vocal": [4, 10, 16, 19], "idea_sparks": [18]}
## 完全不打工，第 3 週首次負債，第 4 週破產。
const HARD_WEEK: Dictionary[String, Array] = {"vocal": [0, 3, 6], "drama": [1, 4, 7], "posture": [9, 12, 15], "rhythm_basics": [10, 13, 16], "speech_basics": [18, 19], "idea_sparks": [20]}
const ACTING_WEEK: Dictionary[String, Array] = {"shift": [0, 3, 6, 9, 12, 15], "drama": [1, 7, 13], "speech_basics": [4, 16], "posture": [10, 19]}

var shell: AppShell
var store: SaveStore


static func create(parent: Node, library: ArtLibrary = ArtLibrary.new(), files: SaveFiles = null) -> ScreenGallery:
	var gallery: ScreenGallery = ScreenGallery.new()
	gallery.store = SaveStore.new(DIRECTORY, files if files else SaveFiles.new())
	gallery.clean()
	gallery._write_sample_saves()
	gallery.shell = (load("res://scenes/app.tscn") as PackedScene).instantiate()
	gallery.shell.context = UiContext.new(gallery.store, SettingsStore.new(SETTINGS_PATH), library, ReadLog.new(READ_LOG_PATH))
	# 測試會送出關閉視窗的通知，不可真的結束程式。
	gallery.shell.quit = func() -> void: pass
	parent.add_child(gallery.shell)
	gallery.shell.context.motion.instant = true
	return gallery


## 等到換場結束，或超過兩秒。
static func settled(shell: AppShell) -> void:
	var limit: int = Time.get_ticks_msec() + 2000
	while (shell.transition.is_blocking() or shell._changing) and Time.get_ticks_msec() < limit:
		await shell.get_tree().process_frame


## 開啟指定畫面並停在可檢查的狀態。每次都是新的遊戲，探索進度由正式劇情推進。
func show(screen_name: String) -> void:
	var service: GameService = shell.context.service
	service.start_new_game(42)
	shell.context.history.clear()
	shell.context.radar_mode = RadarChart.Mode.AUTO
	# 探索會自動存檔，先清掉上一個畫面留下的內容。
	store.delete(SaveStore.Slot.EXPLORE)
	match screen_name:
		"01-title":
			shell.open(Routes.TITLE, {}, true)
		"01b-new-game-warning":
			shell.open(Routes.TITLE, {}, true)
			shell.screen.get_node("%StartButton").pressed.emit()
		"02-prologue":
			shell.open(Routes.PROLOGUE, {}, true)
			shell.screen.get_node("%AdvanceButton").pressed.emit()
			shell.screen._fade.kill()
			shell.screen.get_node("%StoryLabel").modulate.a = 1.0
		"03-office":
			shell.open(Routes.OFFICE, {}, true)
		"03b-settings":
			shell.open(Routes.OFFICE, {}, true)
			shell.screen.modal.show_settings()
		"03c-end-day":
			play("mu", [Story.MEET])
			shell.open(Routes.OFFICE, {}, true)
			shell.screen.ask_to_end_day()
		"03d-office-third-day":
			play("mu", [Story.MEET, Story.TALK])
			service.session.end_day()
			shell.open(Routes.OFFICE, {}, true)
		"04-city-map":
			shell.open(Routes.CITY_MAP)
			shell.screen.select(shell.context.world.locations["riverside"])
		"05-riverside":
			play("mu", [Story.MEET])
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"05b-riverside-observed":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"05c-riverside-ready":
			play("mu")
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"06-theatre":
			play("yuan", [Story.MEET])
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"06b-theatre-talked":
			play("yuan", [Story.MEET, Story.TALK])
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"07-dialogue-mu":
			play("mu", [Story.MEET])
			shell.context.service.session.end_day()
			_read_until("mu", Story.TALK, "mu_again_errand2")
		"07b-dialogue-yuan":
			play("yuan", [Story.MEET])
			shell.context.service.session.end_day()
			_read_until("yuan", Story.TALK, "yuan_again_tree1")
		"07c-dialogue-choices":
			play("yuan", [Story.MEET])
			shell.context.service.session.end_day()
			_read_until("yuan", Story.TALK, "yuan_again_watch")
		"07d-meet-mu":
			_read_until("mu", Story.MEET, "mu_first_ask")
		"07e-meet-yuan":
			_read_until("yuan", Story.MEET, "yuan_first_open5")
		"07f-studio-mu":
			_play_until("mu", "mu_record")
			_read_until("mu", Story.TALK, "mu_studio_train")
		"07g-mother-yuan":
			_play_until("yuan", "yuan_favor")
			_read_until("yuan", Story.TALK, "yuan_matinee_ask")
		"07h-history":
			_read_until("mu", Story.MEET, "mu_first_song_ask", ["song"])
			shell.screen.modal.show_history(shell.context.history)
		"07i-skip-read":
			_read_until("mu", Story.MEET, "mu_first_ask")
			shell.open(Routes.DIALOGUE, {"artist": "mu", "action": Story.MEET})
			shell.screen._finish_typing()
		"08g-notes-mu-full":
			_play_until("mu", "mu_idle")
			shell.open(Routes.PROFILE, {"artist": "mu"})
			shell.screen.show_tab(ProfileScreen.Tab.NOTES)
		"08h-notes-yuan-full":
			_play_until("yuan", "yuan_idle")
			shell.open(Routes.PROFILE, {"artist": "yuan"})
			shell.screen.show_tab(ProfileScreen.Tab.NOTES)
		"08i-radar-unknown":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			shell.open(Routes.PROFILE, {"artist": "mu"})
			shell.screen.show_tab(ProfileScreen.Tab.ABILITIES)
		"08-profile-mu-unknown":
			play("mu", [Story.MEET])
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08b-profile-mu-talked":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08c-profile-mu-auditioned":
			play("mu")
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"08d-profile-yuan-auditioned":
			play("yuan")
			shell.open(Routes.PROFILE, {"artist": "yuan"})
		"08e-candidates-partial":
			play("mu", [Story.MEET, Story.OBSERVE])
			shell.open(Routes.CANDIDATES)
		"08f-candidates-ready":
			play("mu")
			play("yuan")
			shell.open(Routes.CANDIDATES)
		"09-audition-mu":
			play("mu", [Story.MEET, Story.TALK])
			_read_until("mu", Story.AUDITION, "mu_audition_original1", ["enjoy", "original"])
		"09b-audition-mu-reveal":
			play("mu", [Story.MEET, Story.TALK])
			_read_until("mu", Story.AUDITION, "mu_audition_end", ["enjoy", "original"])
		"09c-audition-yuan-reveal":
			play("yuan", [Story.MEET, Story.TALK])
			_read_until("yuan", Story.AUDITION, "yuan_audition_end", ["free", "improv"])
		"09d-review-yuan":
			play("yuan", [Story.MEET, Story.TALK])
			_read_until("yuan", Story.AUDITION, "yuan_review_ask", ["free", "improv"])
		"10-invite-mu":
			play("mu")
			_read_until("mu", Story.INVITE, "mu_invite_ask")
		"10b-terms-mu":
			_reach_table("mu", 75)
			_read_until("mu", Story.TERMS, "mu_terms_why")
		"10c-terms-yuan":
			_reach_table("yuan", 75)
			_read_until("yuan", Story.TERMS, "yuan_terms_offer_ask")
		"10d-talks-mu":
			_open_table("mu", 70)
		"10e-talks-raise":
			_open_table("mu", 70)
			_press("%MoreButton", 2)
		"10f-talks-concede":
			_open_table("mu", 60)
			_press("%LessButton", 2)
		"10g-talks-yuan":
			_open_table("yuan", 65)
		"10h-talks-final":
			_open_table("yuan", 65, [ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.COUNTERED, ContractTalks.Kind.HELD])
		"10i-propose-confirm":
			_open_table("mu", 70)
			_press("%MoreButton", 1)
			_press("%CounterButton", 1)
		"10j-concern-mu":
			_reach_table("mu", 70)
			_read_until("mu", Story.CONCERN, "mu_worry_song_ask")
		"10k-direction-yuan":
			_reach_table("yuan", 70)
			_read_until("yuan", Story.DIRECTION, "yuan_plan_three_ask")
		"10l-reply-countered":
			_reach_table("yuan", 70, [ContractTalks.Kind.COUNTERED])
			_read_until("yuan", Story.REPLY, "yuan_meet_warm_offer1")
		"10m-reply-broke":
			_reach_table("mu", 70, [ContractTalks.Kind.STRAINED, ContractTalks.Kind.BROKE])
			_read_until("mu", Story.REPLY, "mu_break_open2")
		"10n-reopen":
			_reach_table("yuan", 70, [ContractTalks.Kind.STRAINED, ContractTalks.Kind.BROKE])
			service.session.end_day()
			_read_until("yuan", Story.INVITE, "yuan_talks_broke_ask")
		"10o-top-mu":
			_reach_table("mu", 85, [ContractTalks.Kind.ACCEPTED])
			_read_until("mu", Story.REPLY, "mu_yes_top_ask")
		"10p-top-yuan":
			_reach_table("yuan", 85, [ContractTalks.Kind.ACCEPTED])
			_read_until("yuan", Story.REPLY, "yuan_yes_top_ask")
		"10q-talks-top":
			_open_table("mu", 85, [ContractTalks.Kind.ACCEPTED])
		"10r-talks-old":
			_open_table("yuan", 25)
		"11-contract-mu":
			_reach_table("mu", 80)
			shell.open(Routes.CONTRACT, {"artist": "mu"})
		"11b-contract-yuan":
			_reach_table("yuan", 70)
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
		"11c-contract-confirm":
			_reach_table("yuan", 70)
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
			_press("%SignButton", 1)
		"11d-contract-risk":
			_reach_table("mu", 25)
			shell.open(Routes.CONTRACT, {"artist": "mu"})
			_press("%SignButton", 1)
		"11e-contract-yuan-risk":
			_reach_table("yuan", 25)
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
		"11f-contract-top":
			_reach_table("yuan", 85)
			shell.open(Routes.CONTRACT, {"artist": "yuan"})
		"12-signed-mu":
			sign_with("mu")
			_read_until("mu", Story.SIGNED, "mu_signed_hello")
		"12b-signed-yuan":
			sign_with("yuan")
			_read_until("yuan", Story.SIGNED, "yuan_signed_rival")
		"12c-autosave-failed":
			sign_with("mu")
			_read_until("mu", Story.SIGNED, "mu_signed_name")
			# 用說明最長的原因，順便檢查視窗放得下。
			shell._warned_session = service.session
			shell._save_problem = SaveResult.new(SaveResult.Status.IO_ERROR, "", SaveResult.Cause.NOT_VERIFIED)
			shell._report_save_problem()
		"13-office-mu":
			sign_with("mu")
			shell.open(Routes.OFFICE, {}, true)
		"13b-office-yuan":
			sign_with("yuan")
			shell.open(Routes.OFFICE, {}, true)
		"13c-profile-signed":
			sign_with("mu")
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"13h-profile-yuan":
			sign_with("yuan")
			shell.open(Routes.PROFILE, {"artist": "yuan"})
		"13i-profile-thousand":
			sign_with("mu")
			shell.open(Routes.PROFILE, {"artist": "mu"})
			shell.screen.get_node("%HighButton").pressed.emit()
		"13j-profile-grown":
			sign_with("mu")
			for slot: int in [0, 3, 6]:
				service.session.set_slot(slot, "vocal")
			for slot: int in [1, 4]:
				service.session.set_slot(slot, "drama")
			service.session.commit_week(service.session.state.plan)
			service.session.close_report()
			shell.open(Routes.PROFILE, {"artist": "mu"})
		"13k-profile-forced":
			sign_with("yuan")
			# 測試數值。目前的課程還練不到這麼高。
			service.session.state.artist.abilities["act"] = 612
			shell.open(Routes.PROFILE, {"artist": "yuan"})
		"08j-traits-unknown":
			play("mu", [Story.MEET, Story.OBSERVE, Story.TALK])
			_open_traits("mu")
		"08k-traits-auditioned":
			play("mu")
			_open_traits("mu")
		"13m-traits-mu":
			sign_with("mu")
			_open_traits("mu")
		"13n-traits-yuan":
			sign_with("yuan")
			_open_traits("yuan")
		"13o-traits-learned":
			_train_until_learned()
			_open_traits("mu")
			shell.screen.get_node("%Traits").select(service.session.known_traits("mu").size() - 1)
		"13p-traits-legendary":
			_assign_traits("yuan", ["all_rounder", "one_take"], "slow_starter")
			_open_traits("yuan")
			shell.screen.get_node("%Traits").select(2)
		"13q-traits-negative":
			_assign_traits("mu", ["musicality", "stage_charm"], "perfectionist")
			_open_traits("mu")
			shell.screen.get_node("%Traits").select(4)
		"13l-profile-longest":
			sign_with("yuan")
			service.session.set_slot(0, "drama")
			service.session.commit_week(service.session.state.plan)
			service.session.close_report()
			for ability: String in Abilities.IDS:
				service.session.state.artist.abilities[ability] = Abilities.MAXIMUM
			shell.open(Routes.PROFILE, {"artist": "yuan"})
		"13d-empty-riverside":
			sign_with("mu")
			shell.open(Routes.LOCATION, {"location": "riverside"})
		"13e-rival-place":
			sign_with("mu")
			shell.open(Routes.LOCATION, {"location": "theatre"})
		"13f-rival-dialogue":
			play("yuan", [Story.MEET])
			sign_with("mu")
			_read_until("yuan", Story.TALK, "yuan_rival_company")
		"13g-rival-first-meeting":
			sign_with("yuan")
			_read_until("mu", Story.TALK, "mu_rival_first_hello2")
		"15-schedule-empty":
			_open_schedule("mu", {})
		"15b-schedule-mu":
			_open_schedule("mu", WEEK)
		"15c-schedule-yuan":
			_open_schedule("yuan", ACTING_WEEK)
		"15d-schedule-over":
			_open_schedule("mu", {"vocal": [1, 4, 7, 10], "shift": [0, 3, 6, 9]})
		"15e-schedule-tired":
			_open_schedule("yuan", {"drama": [1, 4, 7], "posture": [2, 5, 8], "speech_basics": [10, 13, 16], "shift": [0, 3, 6, 9, 12, 15]})
		"15f-schedule-debt":
			sign_with("mu")
			service.session.state.cash = 9000
			_open_schedule("mu", {"vocal": [1, 4], "idea_sparks": [7]})
		"15g-schedule-bankrupt":
			sign_with("yuan")
			service.session.state.cash = -2000
			service.session.state.debt_weeks = 1
			_open_schedule("yuan", {"shift": [0]})
		"15j-schedule-stopped":
			sign_with("mu")
			service.session.state.cash = 900
			_open_schedule("mu", {"vocal": [1, 4], "idea_sparks": [7]})
		"15k-schedule-full":
			_open_schedule("yuan", {"shift": [0, 3, 6, 9, 12, 15], "drama": [1, 7, 13], "speech_basics": [4, 10, 16], "posture": [2, 8, 18], "vocal": [5, 11, 19], "rhythm_basics": [14, 17, 20]})
		"15h-fill", "15i-fill-refused":
			_open_schedule("mu", WEEK)
			_press("%FillButton", 1)
			_press("%Picker/Card_vocal", 1)
			_press("%ConfirmButton", 1)
			_press("%Board/Slot" + ("5" if screen_name == "15h-fill" else "19"), 1)
		"16-pick":
			_open_schedule("mu", WEEK)
			_press("%Board/Slot14", 1)
			_press("%Picker/Card_drama", 1)
		"16b-pick-advanced":
			_open_schedule("mu", WEEK)
			_press("%Board/Slot14", 1)
			_press("%Picker/Card_pop_singing", 1)
		"16c-pick-professional":
			_open_schedule("yuan", ACTING_WEEK)
			_press("%Board/Slot14", 1)
			_press("%Picker/Card_drama_master", 1)
		"16d-pick-over":
			_open_schedule("mu", WEEK)
			_press("%Board/Slot17", 1)
			_press("%Picker/Card_vocal", 1)
		"16e-pick-fill":
			_open_schedule("yuan", {})
			_press("%FillButton", 1)
			_press("%Picker/Card_drama", 1)
		"16f-pick-disrupts":
			_open_schedule("mu", {"vocal": [4, 7, 10]})
			_press("%Board/Slot1", 1)
			_press("%Picker/Card_vocal", 1)
		"16g-pick-debt", "16h-pick-bankrupt":
			sign_with("mu")
			service.session.state.cash = 5000
			service.session.state.debt_weeks = int(screen_name == "16h-pick-bankrupt")
			_open_schedule("mu", {"shift": [0]})
			_press("%Board/Slot0", 1)
			_press("%Picker/Card_rest", 1)
		"17-report", "17b-report-abilities", "17c-report-money", "17d-report-fatigue", "17e-report-days":
			_open_report("mu", GOOD_WEEK)
			_open_page(screen_name)
		"17r-report-yuan":
			_open_report("yuan", {"shift": [0, 3, 6, 9, 12, 15], "drama": [1, 7, 13], "speech_basics": [4, 16], "posture": [10, 19]})
		"17f-report-debt", "17g-report-debt-days":
			_open_report("mu", HARD_WEEK, 3)
			_open_page(screen_name)
		"17h-report-many", "17i-report-many-abilities":
			sign_with("mu")
			for ability: String in Abilities.IDS:
				service.session.state.artist.abilities[ability] = 395
				service.session.state.candidates["mu"].potential.caps[ability] = Abilities.MAXIMUM
			service.session.state.cash = 9000
			_open_report("mu", {"vocal": [0], "drama": [3], "rhythm_basics": [6], "posture": [9], "speech_basics": [12], "idea_sparks": [15]})
			_open_page(screen_name)
		"17s-report-crowded":
			sign_with("mu")
			service.session.state.cash = 12000
			for ability: String in ["sing", "speech"]:
				service.session.state.artist.abilities[ability] = 380
				service.session.state.candidates["mu"].potential.caps[ability] = Abilities.MAXIMUM
			_open_report("mu", {"speech_basics": [1, 7, 13], "vocal": [4, 10, 16], "idea_sparks": [18], "drama": [19]})
			_lose_copies(SaveResult.Cause.NO_SPACE)
		"17t-report-long-days":
			_open_report("mu", {"vocal_master": [0, 3, 6, 9, 12, 15, 18], "production": [1, 4, 7, 10, 13, 16, 19], "star_image": [2, 5, 8, 11, 14, 17, 20]})
			_open_page(screen_name)
		"17w-report-in-debt":
			sign_with("mu")
			service.session.state.frame = GameFrame.new(60000, 12, 3)
			service.session.state.cash = 9000
			_open_report("mu", {"vocal": [0, 3], "drama": [6]})
		"17j-report-stopped":
			sign_with("mu")
			service.session.state.cash = 100
			_open_report("mu", {"vocal": [0, 3], "drama": [6]})
		"17k-report-worked":
			_open_report("mu", {"shift": [0, 3, 6, 9, 12, 15]})
		"17l-report-rested":
			_open_report("mu", {})
		"17m-report-last":
			_open_report("mu", GOOD_WEEK, 4)
		"17n-report-bankrupt":
			_open_report("mu", HARD_WEEK, 4)
		"17o-report-unsaved", "17p-report-problem", "17q-report-protected", "17u-report-not-verified", "18f-saves-only", "18g-saved-elsewhere":
			_open_report("mu", HARD_WEEK, 3)
			var causes: Dictionary[String, SaveResult.Cause] = {"17q-report-protected": SaveResult.Cause.PROTECTED, "17u-report-not-verified": SaveResult.Cause.NOT_VERIFIED}
			_lose_copies(causes.get(screen_name, SaveResult.Cause.NO_SPACE))
			if screen_name != "17o-report-unsaved":
				_press("%UnsavedButton", 1)
			if screen_name in ["18f-saves-only", "18g-saved-elsewhere"]:
				_press("%ElsewhereButton", 1)
			if screen_name == "18g-saved-elsewhere":
				store.delete(SaveStore.Slot.MANUAL_3)
				shell.screen.refresh()
				_press("%%Tickets/Ticket%d" % SaveStore.Slot.MANUAL_3, 1)
		"18-ending", "18b-ending-debt", "18c-ending-bankrupt", "18d-ending-unsaved", "18e-ending-leave", "18h-ending-no-practice", "18i-ending-abilities":
			if screen_name == "18b-ending-debt":
				# 每週上五堂課而沒有打工，第 4 週剛好首次負債。
				_open_report("yuan", {"drama": [0, 6, 12], "speech_basics": [3, 9]}, 4)
			else:
				var weeks: Dictionary[String, Dictionary] = {"18c-ending-bankrupt": HARD_WEEK, "18h-ending-no-practice": {"shift": [0, 3, 6, 9]} as Dictionary[String, Array]}
				_open_report("mu", weeks.get(screen_name, GOOD_WEEK), 4)
			_press("%NextButton", 1)
			if screen_name in ["18d-ending-unsaved", "18e-ending-leave"]:
				_lose_copies(SaveResult.Cause.WRITE)
			if screen_name == "18i-ending-abilities":
				shell.screen.show_page(shell.screen.get_node("%Abilities"))
			if screen_name == "18e-ending-leave":
				shell.screen.ask_to_leave()
		"19-preview", "19b-preview-over", "19c-preview-tired", "19d-preview-last-chance", "19e-preview-bankrupt", "19f-preview-confirm", "19g-preview-resting", "19h-schedule-illegal", "19l-preview-many", "19m-preview-unsaved", "19n-preview-in-debt":
			var sources: Dictionary[String, String] = {"19b-preview-over": "15d-schedule-over", "19c-preview-tired": "15e-schedule-tired", "19d-preview-last-chance": "15f-schedule-debt", "19e-preview-bankrupt": "15g-schedule-bankrupt",
				"19f-preview-confirm": "15g-schedule-bankrupt", "19g-preview-resting": "15-schedule-empty", "19n-preview-in-debt": "15f-schedule-debt"}
			if screen_name == "19l-preview-many":
				sign_with("mu")
				service.session.state.cash = 14000
				_open_schedule("mu", {"vocal": [0, 3, 6], "drama": [1, 4], "posture": [7], "rhythm_basics": [10], "speech_basics": [13], "idea_sparks": [16, 19], "shift": [12, 15]})
			else:
				show(sources.get(screen_name, "15b-schedule-mu"))
			if screen_name == "19n-preview-in-debt":
				shell.context.service.session.state.frame = GameFrame.new(60000, 12, 3)
			if screen_name == "19h-schedule-illegal":
				shell.context.service.session.state.plan.slots[4] = "removed_course"
				shell.context.service.session.state.plan.slots[9] = "another_removed"
				_pretend_saved()
				shell.open(Routes.SCHEDULE, {}, true)
				return
			_pretend_saved()
			_press("%StartButton", 1)
			if screen_name == "19m-preview-unsaved":
				_lose_copies(SaveResult.Cause.NO_SPACE)
				shell.screen._write_preview()
			if screen_name == "19f-preview-confirm":
				_press("%RunButton", 1)
		"19i-preview-week-4", "19j-preview-week-4-debt", "19k-preview-week-4-bankrupt":
			# 前三週都以正式規則結算。
			var months: Dictionary[String, Dictionary] = {"19i-preview-week-4": GOOD_WEEK, "19j-preview-week-4-debt": {"drama": [0, 6, 12], "speech_basics": [3, 9]} as Dictionary[String, Array], "19k-preview-week-4-bankrupt": HARD_WEEK}
			_open_report("yuan" if screen_name == "19j-preview-week-4-debt" else "mu", months[screen_name], 3)
			service.session.close_report()
			_open_schedule(service.session.active_artist_id(), months[screen_name])
			_pretend_saved()
			_press("%StartButton", 1)
		"14-saves":
			play("mu")
			shell.open(Routes.SAVES, {"saving": true})
		"14b-load-problems":
			shell.open(Routes.SAVES)
			_show_problem_tickets()
		"14c-recover-backup":
			arrange_backup_recovery(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)
		"14d-recover-interrupted":
			arrange_interrupted_save(SaveStore.Slot.MANUAL_3)
			_ask_to_load(SaveStore.Slot.MANUAL_3)


## 把畫面與目前遊戲使用的劇情一起換成測試劇情。正在播放的場景隨即失效，要重新開啟對話。
func use_story(story: Story) -> void:
	shell.context.content.story = story
	shell.context.service.story = story
	if shell.context.service.session:
		shell.context.service.session.use_story(story)


## 以正式劇情推進目前遊戲，回答固定，預設走到試演結束。今天沒有新的內容可聊時，先換到下一天。
func play(artist_id: String, actions: Array = [Story.MEET, Story.OBSERVE, Story.TALK, Story.AUDITION]) -> void:
	var story: Story = shell.context.content.story
	var session: GameSession = shell.context.service.session
	for action: String in actions:
		if action == Story.TALK and session.is_signed(artist_id) == false and not story.has_news(session, artist_id):
			session.end_day()
		session.visit(artist_id)
		Playthrough.new(story, session, artist_id, _pick_for_show).play(action)


## week 為每項活動排在哪些格子。
func _open_schedule(artist_id: String, week: Dictionary) -> void:
	var session: GameSession = shell.context.service.session
	if session.active_artist_id().is_empty():
		sign_with(artist_id)
	for id: String in week:
		for slot: int in week[id]:
			session.set_slot(slot, id)
	# 展示的內容不寫入準備好的存檔槽。
	shell.context.service._saved_progress = GameService._progress_of(session)
	shell.open(Routes.SCHEDULE)


## 以正式規則結算 weeks 週，停在最後一週的週報。直接改過數值的內容存不進去，因此假裝已經保存。
func _open_report(artist_id: String, week: Dictionary, weeks: int = 1) -> void:
	var service: GameService = shell.context.service
	if service.session.active_artist_id().is_empty():
		sign_with(artist_id)
	for count: int in weeks:
		if count > 0:
			service.session.close_report()
		for id: String in week:
			for slot: int in week[id]:
				service.session.set_slot(slot, id)
		service.session.commit_week(service.session.current_plan())
	_pretend_saved()
	service.session.progressed.connect(_pretend_saved)
	shell.open(Routes.REPORT, {}, true)


func _pretend_saved() -> void:
	var service: GameService = shell.context.service
	service._saved_progress = GameService._progress_of(service.session)
	service._copies[SaveStore.Slot.AUTO] = service._saved_progress


## 讓畫面以為哪裡都沒有存到，不真的寫壞檔案。
func _lose_copies(cause: SaveResult.Cause) -> void:
	shell.context.service._copies.clear()
	shell.context.service.last_autosave = SaveResult.new(SaveResult.Status.IO_ERROR, "", cause)
	if shell.screen is OutcomeScreen:
		(shell.screen as OutcomeScreen).refresh_unsaved()


func _open_page(screen_name: String) -> void:
	var buttons: Dictionary[String, String] = {"abilities": "%AbilityFact", "money": "%MoneyFact", "fatigue": "%FatigueFact", "days": "%DaysFact"}
	for page: String in buttons:
		if screen_name.ends_with(page):
			_press(buttons[page], 1)


func _open_traits(artist_id: String) -> void:
	shell.open(Routes.PROFILE, {"artist": artist_id})
	shell.screen.show_tab(ProfileScreen.Tab.TRAITS)


func _train_until_learned() -> void:
	shell.context.service.start_new_game(LEARNING_SEED)
	sign_with("mu")
	var session: GameSession = shell.context.service.session
	for week: int in 2:
		for slot: int in [0, 3, 6, 9]:
			session.set_slot(slot, "vocal")
		session.commit_week(session.state.plan)
		session.close_report()


## 指定隨機天賦並全部揭露，用來展示不同稀有度。
func _assign_traits(artist_id: String, positives: Array[String], negative: String) -> void:
	var candidate: CandidateState = shell.context.service.session.state.candidates[artist_id]
	var traits: TraitSet = TraitSet.new()
	traits.generation = candidate.traits.generation
	traits.cores = candidate.traits.cores
	traits.positives = positives
	traits.negative = negative
	candidate.traits = traits
	sign_with(artist_id)
	for id: String in traits.ids():
		shell.context.service.session.state.candidates[artist_id].known_traits[id] = true


func _pick_for_show(journey: Playthrough, options: Array[Story.Option]) -> Story.Option:
	var wanted: String = PICKS.get(journey.chapters[-1].lines[-1].id, "")
	for option: Story.Option in options:
		if option.id == wanted:
			return option
	return options[0]


## 走到談判桌：以真實劇情相處，再直接談到指定的分成。replies 為之後發生過的回應。
func _reach_table(artist_id: String, share: int, replies: Array = []) -> void:
	_play_until(artist_id, "%s_idle" % artist_id)
	var session: GameSession = shell.context.service.session
	Playthrough.new(shell.context.content.story, session, artist_id, Playthrough.by_score(1)).play(Story.INVITE)
	var talks: ContractTalks = session.state.candidates[artist_id].talks
	# 新合約至少公司 50%，更低的條件只會出現在舊存檔。
	talks.terms = session.catalog.people.current_terms if share >= 50 else "trial"
	talks.basis = session.share_ceiling(artist_id)
	talks.moves.append(ContractTalks.Move.new(session.state.prep_day, ContractTalks.Kind.OPENED, share))
	talks.moves.append(ContractTalks.Move.new(session.state.prep_day, ContractTalks.Kind.HEARD, share))
	for kind: ContractTalks.Kind in replies:
		talks.moves.append(ContractTalks.Move.new(session.state.prep_day, kind, share, share + ContractRules.STEP))


func _open_table(artist_id: String, share: int, replies: Array = []) -> void:
	_reach_table(artist_id, share, replies)
	shell.open(Routes.TALKS, {"artist": artist_id})


func _press(path: String, times: int) -> void:
	for count: int in times:
		(shell.screen.get_node(path) as Button).pressed.emit()


## 每天聊一段，每次都選最能拉近關係的，直到接下來會播放指定的場景。
func _play_until(artist_id: String, scene_id: String) -> void:
	var story: Story = shell.context.content.story
	var session: GameSession = shell.context.service.session
	var journey: Playthrough = Playthrough.new(story, session, artist_id, Playthrough.by_score(1))
	journey.play(Story.MEET)
	for day: int in Playthrough.MAX_DAYS:
		journey.play(Story.OBSERVE)
		session.end_day()
		session.visit(artist_id)
		if story.scene_for(session, artist_id, Story.TALK).id == scene_id:
			return
		journey.play(Story.TALK)
		if not session.can_sign(artist_id):
			journey.play(Story.AUDITION)


## 簽約但不寫入自動存檔，避免改動準備好的存檔槽。
func sign_with(artist_id: String) -> void:
	play(artist_id)
	sign_quietly(artist_id)


func sign_quietly(artist_id: String) -> void:
	var service: GameService = shell.context.service
	service.session.progressed.disconnect(service.autosave)
	Scout.sign(service.session, artist_id, 70)
	service.session.progressed.connect(service.autosave)
	# 換頁時也不補存，否則會改動準備好的存檔槽，直接改過數值的展示狀態還會跳出存檔失敗。
	service._saved_progress = GameService._progress_of(service.session)


## 開啟對話並前進到指定節點，每句都完整顯示。
func _read_until(artist_id: String, action: String, step_id: String, picks: Array = []) -> void:
	shell.open(Routes.DIALOGUE, {"artist": artist_id, "action": action})
	var screen: DialogueScreen = shell.screen
	for guard: int in 400:
		if screen._player.step == null or screen._player.step.id == step_id:
			break
		if screen._player.is_waiting_for_choice():
			screen._choose(picks.pop_front() if not picks.is_empty() else screen._player.options()[0].id)
		else:
			screen.advance()
	screen._finish_typing()


func close() -> void:
	shell.queue_free()
	clean()


func clean() -> void:
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		store.delete(slot)
	DirAccess.remove_absolute(DIRECTORY)
	for path: String in [SETTINGS_PATH, READ_LOG_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## 正式檔損壞，備份停在第 2 週。
func arrange_backup_recovery(slot: SaveStore.Slot) -> void:
	var older: PackedByteArray = _sample(SaveStore.Slot.AUTO)
	store.delete(slot)
	_write(store.path(slot), "damaged".to_utf8_buffer())
	_write(store.path(slot, SaveStore.BACKUP), older)


## 存檔在最後一次改名前中斷：第 2 週已成為備份，第 3 週已完整寫入暫存檔。
func arrange_interrupted_save(slot: SaveStore.Slot) -> void:
	var older: PackedByteArray = _sample(SaveStore.Slot.AUTO)
	var newer: PackedByteArray = _sample(SaveStore.Slot.MANUAL_1)
	store.delete(slot)
	_write(store.path(slot, SaveStore.BACKUP), older)
	_write(store.path(slot, SaveStore.TEMPORARY), newer)


func _ask_to_load(slot: SaveStore.Slot) -> void:
	shell.open(Routes.SAVES)
	shell.screen.get_node("%%Tickets/Ticket%d" % slot).pressed.emit()


func _sample(slot: SaveStore.Slot) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(store.path(slot))


func _write(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## 同時顯示兩種恢復來源、暫時無法讀取、版本不同，以及大金額的進度。
func _show_problem_tickets() -> void:
	var catalog: Catalog = shell.context.content.catalog
	var recovered: LoadResult = store.load_slot(SaveStore.Slot.AUTO, catalog)
	recovered.status = LoadResult.Status.RECOVERED
	recovered.source = LoadResult.Source.INTERRUPTED
	var rich: LoadResult = store.load_slot(SaveStore.Slot.MANUAL_1, catalog)
	rich.status = LoadResult.Status.RECOVERED
	rich.source = LoadResult.Source.BACKUP
	rich.session.state.week = 520
	rich.session.state.cash = 123456789
	rich.session.state.phase = GameState.Phase.REPORT
	var exploring: LoadResult = LoadResult.new()
	exploring.status = LoadResult.Status.LOADED
	exploring.session = shell.context.service.session
	exploring.saved_at = recovered.saved_at
	var results: Array[LoadResult] = [recovered, rich,
		LoadResult.failed(LoadResult.Status.UNREADABLE, ""), LoadResult.failed(LoadResult.Status.INCOMPATIBLE_CATALOG, ""), exploring]
	for slot: SaveStore.Slot in SaveStore.Slot.values():
		var ticket: SaveTicket = shell.screen.get_node("%%Tickets/Ticket%d" % slot)
		ticket.show_slot(shell.context.art, catalog, SavesScreen.SLOT_NAMES[slot], results[slot])


## 依序為進行中、另一位藝人、損壞與空白。
func _write_sample_saves() -> void:
	var catalog: Catalog = ContentLoader.load_catalog().catalog
	for sample: Array in [[SaveStore.Slot.AUTO, "mu", 2], [SaveStore.Slot.MANUAL_1, "yuan", 3]]:
		var session: GameSession = GameSession.new_game(catalog, 42)
		Scout.sign(session, sample[1])
		while session.state.week < sample[2]:
			for slot: int in [0, 3, 6, 9, 12, 15]:
				session.set_slot(slot, "shift")
			session.commit_week(session.state.plan)
			session.close_report()
		store.save(sample[0], session)
	var damaged: FileAccess = FileAccess.open(store.path(SaveStore.Slot.MANUAL_2), FileAccess.WRITE)
	damaged.store_string("damaged")
