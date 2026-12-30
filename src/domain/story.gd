class_name Story
extends RefCounted
## 型別化的劇情。只接受已通過 StoryValidator 的資料，格式見 docs/DIALOGUE_SYSTEM.md。

enum ConditionType { MARK, CHOSE, READ, SIGNED, RIVAL, DID, ORDER, SETBACK, REPAIRED, RELATION, FACT, VISITS, PASSED, AWAY, HURT_BY, REFUSED, START_OVER, OFFER, ASKED, LAST_MOVE, TALKS, LOYALTY }
## 合約談判的進度，供劇情選擇說法。都是玩家已經知道的事，不含隱藏的上限。
enum TalksState { STARTED, OPEN, CLOSED_TODAY, AGAIN, LAST_COUNTER, FINAL, STRAINED, BROKEN_BEFORE, PLAN_EXPLAINED, CANNOT_COVER_RENT, SAME_AGAIN, TODAY }
enum EffectType { MARK, REVEAL, ACT, LEARN, START_OVER }

const CONDITION_IDS: Dictionary[String, ConditionType] = {
	"mark": ConditionType.MARK,
	"chose": ConditionType.CHOSE,
	"read": ConditionType.READ,
	"signed": ConditionType.SIGNED,
	"rival": ConditionType.RIVAL,
	"did": ConditionType.DID,
	"order": ConditionType.ORDER,
	"setback": ConditionType.SETBACK,
	"repaired": ConditionType.REPAIRED,
	"relation": ConditionType.RELATION,
	"fact": ConditionType.FACT,
	"visits": ConditionType.VISITS,
	"passed": ConditionType.PASSED,
	"away": ConditionType.AWAY,
	"hurt_by": ConditionType.HURT_BY,
	"refused": ConditionType.REFUSED,
	"can_start_over": ConditionType.START_OVER,
	"offer": ConditionType.OFFER,
	"asked": ConditionType.ASKED,
	"last_move": ConditionType.LAST_MOVE,
	"talks": ConditionType.TALKS,
	"loyalty": ConditionType.LOYALTY,
}
const TALKS_IDS: Dictionary[String, TalksState] = {
	"started": TalksState.STARTED,
	"open": TalksState.OPEN,
	"closed_today": TalksState.CLOSED_TODAY,
	"again": TalksState.AGAIN,
	"last_counter": TalksState.LAST_COUNTER,
	"final": TalksState.FINAL,
	"strained": TalksState.STRAINED,
	"broken_before": TalksState.BROKEN_BEFORE,
	"plan_explained": TalksState.PLAN_EXPLAINED,
	"cannot_cover_rent": TalksState.CANNOT_COVER_RENT,
	"same_again": TalksState.SAME_AGAIN,
	"today": TalksState.TODAY,
}
const EFFECT_IDS: Dictionary[String, EffectType] = {
	"mark": EffectType.MARK,
	"reveal": EffectType.REVEAL,
	"act": EffectType.ACT,
	"learn": EffectType.LEARN,
	"start_over": EffectType.START_OVER,
}
## 玩家能對新人做的事。每種行動由符合條件的第一個場景回應。
const MEET: String = "meet"
const OBSERVE: String = "observe"
const TALK: String = "talk"
const AUDITION: String = "audition"
const INVITE: String = "invite"
const SIGNED: String = "signed"
## 看完合約後暫時不願意簽。
const REFUSE: String = "refuse"
## 對方說出疑慮，並開出條件。
const TERMS: String = "terms"
## 詢問對方在意的事。
const CONCERN: String = "concern"
## 說明公司打算怎麼培養對方。
const DIRECTION: String = "direction"
## 對提案的回應，以 last_move 條件區分。
const REPLY: String = "reply"
## 今天先談到這裡，條件保留。
const PAUSE: String = "pause"
## 玩家結束談判。
const END_TALKS: String = "end_talks"
## 只由其他場景接續，玩家不能直接開始。
const CHAINED: String = "chained"
const ACTIONS: Array[String] = [MEET, OBSERVE, TALK, AUDITION, INVITE, REFUSE, TERMS, CONCERN, DIRECTION, REPLY, PAUSE, END_TALKS, SIGNED, CHAINED]
## 談判桌上的對話，結束後一定回到談判桌。談判破裂的回應除外。
const TABLE_ACTIONS: Array[String] = [TERMS, CONCERN, DIRECTION, REPLY]
## 場景結束後要去的畫面。空字串代表回到原處。contract 開始或接續談判，table 直接回到談判桌。
const EXITS: Array[String] = ["", "profile", "contract", "table", "office"]
const NARRATOR: String = "narrator"
## 玩家自己說的話。
const PLAYER: String = "player"
## 客串角色，名字寫在節點的 name。
const GUEST: String = "guest"
const EXPRESSIONS: Array[String] = ["neutral", "smile", "surprised", "troubled", "determined"]
## next 使用此值代表提前結束場景。
const END: String = "end"


class Condition extends RefCounted:
	var type: ConditionType
	## 依類型為藝人或節點 ID。
	var target: String
	var mark: CandidateState.Mark
	var option: String
	var approach: String
	## order 條件中較晚發生的做法。
	var then: String
	var axis: String
	var fact: String
	var at_least: int
	var move: ContractTalks.Kind
	var talks: TalksState
	## 為 false 時條件反轉。
	var expected: bool = true

	func copy() -> Condition:
		var other: Condition = Condition.new()
		other.type = type
		other.target = target
		other.mark = mark
		other.option = option
		other.approach = approach
		other.then = then
		other.axis = axis
		other.fact = fact
		other.at_least = at_least
		other.move = move
		other.talks = talks
		other.expected = expected
		return other


class Effect extends RefCounted:
	var type: EffectType
	var artist: String
	var mark: CandidateState.Mark
	var ability: String
	var approach: String
	var fact: String

	func copy() -> Effect:
		var other: Effect = Effect.new()
		other.type = type
		other.artist = artist
		other.mark = mark
		other.ability = ability
		other.approach = approach
		other.fact = fact
		return other


class Option extends RefCounted:
	var id: String
	var label: String
	## 不符合時不顯示這個選項。
	var when: Array[Condition] = []
	var next: String
	var exit: String
	var effects: Array[Effect] = []

	func copy() -> Option:
		var other: Option = Option.new()
		other.id = id
		other.label = label
		other.next = next
		other.exit = exit
		other.when = Story._copy_conditions(when)
		other.effects = Story._copy_effects(effects)
		return other


class Step extends RefCounted:
	var id: String
	var speaker: String
	var expression: String
	var text: String
	## 不符合時略過此節點。
	var when: Array[Condition] = []
	## 第一次讀到時執行，之後不再執行。
	var effects: Array[Effect] = []
	var options: Array[Option] = []
	## 為真時只顯示一次。
	var once: bool
	var next: String
	var exit: String
	## 客串角色的名字。
	var guest_name: String
	## 新人不在玩家身邊，不顯示立繪。
	var is_offstage: bool
	## 位於會留下記憶的場景時為真：第一次的選擇就是最後決定。
	var is_final: bool
	## 談判桌上的對話。這時讓關係變好不會重新開價，見 GameSession.open_talks。
	var is_at_table: bool

	func copy() -> Step:
		var other: Step = Step.new()
		other.id = id
		other.speaker = speaker
		other.expression = expression
		other.text = text
		other.once = once
		other.next = next
		other.exit = exit
		other.guest_name = guest_name
		other.is_offstage = is_offstage
		other.is_final = is_final
		other.is_at_table = is_at_table
		other.when = Story._copy_conditions(when)
		other.effects = Story._copy_effects(effects)
		for option: Option in options:
			other.options.append(option.copy())
		return other


class Scene extends RefCounted:
	var id: String
	var artist: String
	var action: String
	var when: Array[Condition] = []
	var steps: Array[Step] = []
	## 正常結束後接續的場景。
	var next_scene: String
	## 為真時是一段新的相處，同一位新人每天最多推進一段。
	var is_daily: bool
	## 發生的地點 ID。空字串代表新人平常所在的地方。
	var place: String
	## 場景中有任何影響關係或情報的效果。重看時完整重演當時的路線，見 StoryPlayer。
	var is_remembered: bool

	## 包含全部節點，只需要 ID 或地點時使用 StoryPlayer 的 scene_id 與 place。
	func copy() -> Scene:
		var other: Scene = Scene.new()
		other.id = id
		other.artist = artist
		other.action = action
		other.next_scene = next_scene
		other.is_daily = is_daily
		other.place = place
		other.is_remembered = is_remembered
		other.when = Story._copy_conditions(when)
		for step: Step in steps:
			other.steps.append(step.copy())
		return other


## 新人筆記的「目前印象」，依序使用第一個符合條件的。
class Impression extends RefCounted:
	var artist: String
	var when: Array[Condition] = []
	var text: String


## 工作室。其他地點使用 world.json 的 ID。
const STUDIO: String = "studio"

var scenes: Dictionary[String, Scene] = {}
var impressions: Array[Impression] = []
## 談判桌上，對方目前的態度。依序使用第一個符合條件的。
var stances: Array[Impression] = []

## 節點 ID 在整份劇情中不重複。
var _steps: Dictionary[String, Step] = {}


static func from_data(data: Dictionary) -> Story:
	var story: Story = Story.new()
	for record: Dictionary in data["scenes"]:
		var scene: Scene = Scene.new()
		scene.id = record["id"]
		scene.artist = record["artist"]
		scene.action = record["action"]
		scene.when = _conditions(record)
		scene.next_scene = record.get("next_scene", "")
		scene.place = record.get("place", "")
		scene.is_daily = record.get("daily", false)
		var nodes: Array = record["nodes"]
		for index: int in nodes.size():
			var step: Step = _step(nodes[index])
			# 省略 next 時接到下一個節點。
			if not step.next and not step.exit:
				step.next = nodes[index + 1]["id"] if index + 1 < nodes.size() else END
			for option: Option in step.options:
				if not option.next and not option.exit:
					option.next = step.next
			scene.steps.append(step)
			scene.is_remembered = scene.is_remembered or _leaves_memory(step)
		for step: Step in scene.steps:
			step.is_final = scene.is_remembered
			step.is_at_table = scene.action in TABLE_ACTIONS
			story._steps[step.id] = step
		story.scenes[scene.id] = scene
	story.impressions = _remarks(data.get("impressions", []))
	story.stances = _remarks(data.get("stances", []))
	return story


static func _remarks(records: Array) -> Array[Impression]:
	var result: Array[Impression] = []
	for record: Dictionary in records:
		var impression: Impression = Impression.new()
		impression.artist = record["artist"]
		impression.when = _conditions(record)
		impression.text = record["text"]
		result.append(impression)
	return result


## 正式的節點，沒有時為 null。只供規則使用，畫面由 StoryPlayer 取得副本。
func find_step(step_id: String) -> Step:
	return _steps.get(step_id)


## 影響關係的節點先前已決定的正式選項。還沒決定，或該選項已從劇情移除時為 null。
## 只供規則使用，外部由 GameSession.decided_option 取得副本。
static func decided_in(step: Step, progress: StoryProgress) -> Option:
	if step.is_final:
		for option: Option in step.options:
			if progress.choices.get(step.id, "") == option.id:
				return option
	return null


## 先接續還沒看完的段落，否則為依資料順序第一個符合條件的場景。沒有時回傳 null。
## 對提案的回應只屬於當時的提案，之後的條件不同就不再接續。
func scene_for(session: GameSession, artist_id: String, action: String) -> Scene:
	var candidates: Array = scenes.values().filter(func(scene: Scene) -> bool: return scene.artist == artist_id and scene.action == action)
	for scene: Scene in candidates:
		if _is_unfinished(session, scene) and (action != REPLY or session.meets(scene.when)):
			return scene
	for scene: Scene in candidates:
		if session.meets(scene.when) and not _is_waiting_for_tomorrow(session, scene):
			return scene
	return null


## 對方回應目前的提案時問了問題，玩家還沒回答。不看有沒有開始聽，因此中途強制關閉再讀回也一樣。
func is_waiting_for_answer(session: GameSession, artist_id: String) -> bool:
	var reply: Scene = scene_for(session, artist_id, REPLY)
	return reply != null and reply.is_remembered


## 會留下記憶的段落看到一半就離開。說過的話可能已經改變了關係，因此不再檢查進入條件，一定可以接著看完。
func _is_unfinished(session: GameSession, scene: Scene) -> bool:
	if session.state.phase != GameState.Phase.SCOUTING or not scene.is_remembered or not _was_started(session, scene):
		return false
	return _chain(scene).any(func(part: Scene) -> bool: return part.is_remembered and not _was_finished(session, part))


## 簽約的劇情還沒看完就中斷了，可以從頭重看。只在第 1 週還沒結算時提供，之後不再提起。
func can_replay_signing(session: GameSession) -> bool:
	if session.state.phase != GameState.Phase.PLANNING or not session.state.ledger.is_empty():
		return false
	var scene: Scene = scene_for(session, session.active_artist_id(), SIGNED)
	return scene != null and _chain(scene).any(func(part: Scene) -> bool: return not _was_finished(session, part))


func _was_started(session: GameSession, scene: Scene) -> bool:
	return scene.steps.any(func(step: Step) -> bool: return session.state.story.read.has(step.id))


## 沿著當時的路線走一次。由第 2 版升級的進度只有最後一句，也視為看完。
func _was_finished(session: GameSession, scene: Scene) -> bool:
	var progress: StoryProgress = session.state.story
	if progress.read.has(scene.steps[-1].id):
		return true
	var next: String = scene.steps[0].id
	for step: Step in scene.steps:
		if step.id != next:
			continue
		if progress.skipped.has(step.id):
			next = step.next
			continue
		if not progress.read.has(step.id):
			return false
		next = step.next
		if not step.options.is_empty():
			var decided: Option = decided_in(step, progress)
			if decided == null:
				return false
			next = decided.next
	return true


## 這個場景與它依序接續的場景。
func _chain(scene: Scene) -> Array[Scene]:
	var result: Array[Scene] = [scene]
	while result[-1].next_scene:
		result.append(scenes[result[-1].next_scene])
	return result


## 今天已經和這位新人有過一段新的相處，包含接續的部分。沒看完的由 _is_unfinished 接續，不會走到這裡。
func _is_waiting_for_tomorrow(session: GameSession, scene: Scene) -> bool:
	return scene.is_daily and scenes.values().any(func(other: Scene) -> bool:
		# 可以重複的每日一段（重新來過）由自己的條件限制，先離開再回來仍可以繼續。
		return other.is_daily and (other != scene or scene.is_remembered) and other.artist == scene.artist and _was_played_today(session, other))


func _was_played_today(session: GameSession, scene: Scene) -> bool:
	return _chain(scene).any(func(part: Scene) -> bool:
		return part.steps.any(func(step: Step) -> bool: return session.days_since_read(step.id) == 0))


## 交談是否有還沒聊過的內容。每日一段以外的都是平常的閒聊，隨時可以重複。
func has_news(session: GameSession, artist_id: String) -> bool:
	var scene: Scene = scene_for(session, artist_id, TALK)
	return scene != null and scene.is_daily


## 今天沒有新的內容，但是結束今天之後會有。
func has_news_tomorrow(session: GameSession, artist_id: String) -> bool:
	var tomorrow: GameSession = GameSession.new(session.catalog, session.state.copy(), null)
	tomorrow.end_day()
	return not has_news(session, artist_id) and has_news(tomorrow, artist_id)


## 對這位新人目前的印象。還沒有印象時為空字串。
func impression_of(session: GameSession, artist_id: String) -> String:
	return _first_remark(impressions, session, artist_id)


## 談判桌上，這位新人現在想說的話。
func stance_of(session: GameSession, artist_id: String) -> String:
	return _first_remark(stances, session, artist_id)


static func _first_remark(remarks: Array[Impression], session: GameSession, artist_id: String) -> String:
	for remark: Impression in remarks:
		if remark.artist == artist_id and session.meets(remark.when):
			return remark.text
	return ""


static func _copy_conditions(conditions: Array[Condition]) -> Array[Condition]:
	var result: Array[Condition] = []
	for condition: Condition in conditions:
		result.append(condition.copy())
	return result


static func _copy_effects(effects: Array[Effect]) -> Array[Effect]:
	var result: Array[Effect] = []
	for effect: Effect in effects:
		result.append(effect.copy())
	return result


static func _leaves_memory(step: Step) -> bool:
	var effects: Array[Effect] = step.effects.duplicate()
	for option: Option in step.options:
		effects.append_array(option.effects)
	return effects.any(func(effect: Effect) -> bool: return effect.type in [EffectType.ACT, EffectType.LEARN])


static func _step(record: Dictionary) -> Step:
	var step: Step = Step.new()
	step.id = record["id"]
	step.speaker = record["speaker"]
	step.expression = record["expression"]
	step.text = record["text"]
	step.when = _conditions(record)
	step.effects = _effects(record)
	step.once = record.get("once", false)
	step.guest_name = record.get("name", "")
	step.is_offstage = record.get("offstage", false)
	step.next = record.get("next", "")
	step.exit = record.get("exit", "")
	for item: Dictionary in record.get("choices", []):
		var option: Option = Option.new()
		option.id = item["id"]
		option.label = item["label"]
		option.next = item.get("next", "")
		option.exit = item.get("exit", "")
		option.effects = _effects(item)
		option.when = _conditions(item)
		step.options.append(option)
	return step


static func _conditions(record: Dictionary) -> Array[Condition]:
	var result: Array[Condition] = []
	for item: Dictionary in record.get("when", []):
		var condition: Condition = Condition.new()
		condition.type = CONDITION_IDS[item["type"]]
		condition.target = item.get("artist", item.get("node", ""))
		condition.option = item.get("option", "")
		condition.expected = item.get("is", true)
		condition.approach = item.get("approach", item.get("first", ""))
		condition.then = item.get("then", "")
		condition.axis = item.get("axis", "")
		condition.fact = item.get("fact", "")
		condition.at_least = item.get("at_least", 0)
		if item.has("mark"):
			condition.mark = CandidateState.MARK_IDS.find_key(item["mark"])
		if item.has("move"):
			condition.move = ContractTalks.KIND_IDS.find_key(item["move"])
		if item.has("state"):
			condition.talks = TALKS_IDS[item["state"]]
		result.append(condition)
	return result


static func _effects(record: Dictionary) -> Array[Effect]:
	var result: Array[Effect] = []
	for item: Dictionary in record.get("effects", []):
		var effect: Effect = Effect.new()
		effect.type = EFFECT_IDS[item["type"]]
		effect.artist = item["artist"]
		effect.ability = item.get("ability", "")
		effect.approach = item.get("approach", "")
		effect.fact = item.get("fact", "")
		if item.has("mark"):
			effect.mark = CandidateState.MARK_IDS.find_key(item["mark"])
		result.append(effect)
	return result
