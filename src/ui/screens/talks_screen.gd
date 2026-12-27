class_name TalksScreen
extends GameScreen
## 談判桌。玩家在這裡調整提案，對方的回應由劇情播放。
## 能不能提案、對方如何回應都由 GameSession 決定，畫面只顯示已經知道的條件。

## 收入試算使用的總收入。
const SAMPLE_INCOME: int = 10000

var artist_id: String
## 玩家正在調整、還沒提出的公司分成。
var draft: int


func _setup() -> void:
	artist_id = params["artist"]
	(%Background as ArtView).asset_id = context.world.location_of(artist_id).background
	(%Character as CharacterView).show_character(artist_id)
	setup_top_bar(%TopBar)
	var session: GameSession = context.service.session
	draft = _talks().offer()
	%PartyLabel.text = parties(context, artist_id)
	%NameLabel.text = _artist_name()
	%StanceLabel.text = "%s還在等你回答。" % _artist_name() if _is_asked() else SpokenText.fill(context.content.story.stance_of(session, artist_id), session, artist_id)
	%LessButton.pressed.connect(_adjust.bind(-ContractRules.STEP))
	%MoreButton.pressed.connect(_adjust.bind(ContractRules.STEP))
	%ConcernButton.pressed.connect(_talk_about.bind(Story.CONCERN))
	%DirectionButton.pressed.connect(_talk_about.bind(Story.DIRECTION))
	%EndButton.pressed.connect(_ask_to_end)
	%PauseButton.pressed.connect(_talk_about.bind(Story.PAUSE))
	%CounterButton.pressed.connect(_ask_to_propose)
	%AcceptButton.icon = context.art.texture("icon_sign")
	%AcceptButton.pressed.connect(_accept)
	_show_draft()
	# 方向鍵左右依照畫面上的同一排移動。
	for row: Array in [[%LessButton, %MoreButton], [%ConcernButton, %DirectionButton, %EndButton], [%PauseButton, %CounterButton, %AcceptButton]]:
		for index: int in row.size() - 1:
			(row[index] as Button).focus_neighbor_right = (row[index] as Button).get_path_to(row[index + 1])
			(row[index + 1] as Button).focus_neighbor_left = (row[index + 1] as Button).get_path_to(row[index])
	%AcceptButton.grab_focus(true)


## 「公司名稱 × 藝人名稱」。
static func parties(ui: UiContext, id: String) -> String:
	return "%s × %s" % [ui.world.company, ui.content.catalog.artists[id].name]


## 以正式的分帳規則試算一筆收入。
static func sample_text(ui: UiContext, id: String, share: int) -> String:
	return "每 %s 元　公司得 %s　%s得 %s" % [UiTokens.money(SAMPLE_INCOME), UiTokens.money(RevenueShare.company_part(SAMPLE_INCOME, share)),
		ui.content.catalog.artists[id].name, UiTokens.money(RevenueShare.artist_part(SAMPLE_INCOME, share))]


## 排滿工作也付不出租金時的說明。沒有這個問題時為空字串。新合約至少 50%，因此只有舊存檔裡還在談的 25% 會看到。
static func rent_warning(catalog: Catalog, share: int) -> String:
	if not ContractRules.cannot_cover_rent(catalog, share):
		return ""
	return "打工排滿只收 %s 元，付不出 %s 元租金" % [UiTokens.money(ContractRules.best_weekly_income(catalog, share)), UiTokens.money(catalog.rent)]


func _talks() -> ContractTalks:
	return context.service.session.state.candidates[artist_id].talks


func _artist_name() -> String:
	return context.content.catalog.artists[artist_id].name


func _adjust(change: int) -> void:
	var terms: People.Terms = context.service.session.terms_of(artist_id)
	draft = clampi(draft + change, ContractRules.lowest_share(terms), ContractRules.highest_share(terms))
	_show_draft()


func _show_draft() -> void:
	var catalog: Catalog = context.content.catalog
	var terms: People.Terms = context.service.session.terms_of(artist_id)
	var offer: int = _talks().offer()
	var left: int = context.service.session.counters_left(artist_id)
	(%ShareBar as ShareBar).setup(draft, _artist_name())
	%DraftLabel.text = "%s的條件　公司 %d%%" % [_artist_name(), offer] if draft == offer else "你的提案　公司 %d%%（目前公司 %d%%）" % [draft, offer]
	%SampleLabel.text = sample_text(context, artist_id, draft)
	%WarningLabel.text = rent_warning(catalog, draft)
	# 保留位置只改透明度，調整時按鈕才不會在手指下移動。
	%WarningLabel.modulate.a = 0.0 if %WarningLabel.text.is_empty() else 1.0
	%CountersLabel.text = "反提案剩 %d 次" % left
	# 到底之後只變淡、不停用。停用會讓焦點移走，連按的下一次就會按到別的按鈕。
	_show_limit(%LessButton, draft <= ContractRules.lowest_share(terms))
	_show_limit(%MoreButton, draft >= ContractRules.highest_share(terms))
	%AcceptButton.text = "接受 %d%%" % offer
	%CounterButton.disabled = draft == offer or (draft > offer and left == 0)
	%CounterButton.text = "反提案"
	if draft > offer:
		%CounterButton.text = "提出 %d%%" % draft if left > 0 else "不能再提高了"
	elif draft < offer:
		%CounterButton.text = "讓利到 %d%%" % draft


## 中途離開了對方的問題。要先回答，才能接受、再提案或結束談判。
func _is_asked() -> bool:
	return context.content.story.is_waiting_for_answer(context.service.session, artist_id)


func _accept() -> void:
	if _is_asked():
		_talk_about(Story.REPLY)
	else:
		go_to(Routes.CONTRACT, {"artist": artist_id})


## 提高會用掉一次機會，讓利則一定會被接受，因此都先確認。
func _ask_to_propose() -> void:
	if _is_asked():
		_talk_about(Story.REPLY)
		return
	var offer: int = _talks().offer()
	if draft > offer:
		modal.confirm("提出公司 %d%%？" % draft, "會用掉一次反提案，之後剩 %d 次。\n要求太高時，對方可能會不高興，\n甚至今天就不談了。" % (context.service.session.counters_left(artist_id) - 1), "提出", _propose.bind(_talks().moves.size()), "再想一下")
	else:
		modal.confirm("讓利到公司 %d%%？" % draft, "%s會拿到 %d%%。不會用掉反提案的次數，\n但是要再提高，就得重新反提案。" % [_artist_name(), 100 - draft], "讓利", _propose.bind(_talks().moves.size()), "再想一下")


func _propose(turn: int) -> void:
	if context.service.session.propose(artist_id, draft, turn) == GameSession.Outcome.OK:
		_talk_about(Story.REPLY)


func _ask_to_end() -> void:
	if _is_asked():
		_talk_about(Story.REPLY)
		return
	modal.confirm("結束這次談判？", "今天不能再談。\n之後可以重新提起，條件與剩餘次數都不變。", "結束談判", _end, "繼續談")


func _end() -> void:
	if context.service.session.end_talks(artist_id) == GameSession.Outcome.OK:
		_talk_about(Story.END_TALKS)


## 人物與背景不動，只換成對話。說完會回到這裡。
func _talk_about(action: String) -> void:
	replace_with(Routes.DIALOGUE, {"artist": artist_id, "action": action})


## 到底時換成停用的外觀。焦點框不變淡，鍵盤與手把才看得出停在哪裡。
static func _show_limit(button: Button, is_at_limit: bool) -> void:
	for style: String in ["normal", "hover", "pressed"]:
		button.remove_theme_stylebox_override(style)
		if is_at_limit:
			button.add_theme_stylebox_override(style, button.get_theme_stylebox("disabled"))
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.remove_theme_color_override(color)
		if is_at_limit:
			button.add_theme_color_override(color, button.get_theme_color("font_disabled_color"))
