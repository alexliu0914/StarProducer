class_name Story
extends RefCounted
## 型別化的劇情。只接受已通過 StoryValidator 的資料，格式見 docs/DIALOGUE_SYSTEM.md。

enum ConditionType { MARK, CHOSE, READ, SIGNED, RIVAL, DID, ORDER, SETBACK, REPAIRED, RELATION, FACT, REVISITS }
enum EffectType { MARK, REVEAL, ACT, LEARN }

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
	"revisits": ConditionType.REVISITS,
}
const EFFECT_IDS: Dictionary[String, EffectType] = {
	"mark": EffectType.MARK,
	"reveal": EffectType.REVEAL,
	"act": EffectType.ACT,
	"learn": EffectType.LEARN,
}
## 玩家能對新人做的事。每種行動由符合條件的第一個場景回應。
const MEET: String = "meet"
const OBSERVE: String = "observe"
const TALK: String = "talk"
const AUDITION: String = "audition"
const INVITE: String = "invite"
const SIGNED: String = "signed"
## 只由其他場景接續，玩家不能直接開始。
const CHAINED: String = "chained"
const ACTIONS: Array[String] = [MEET, OBSERVE, TALK, AUDITION, INVITE, SIGNED, CHAINED]
## 場景結束後要去的畫面。空字串代表回到原處。
const EXITS: Array[String] = ["", "profile", "contract", "office"]
const NARRATOR: String = "narrator"
## 玩家自己說的話。
const PLAYER: String = "player"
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
	## 為 false 時條件反轉。
	var expected: bool = true


class Effect extends RefCounted:
	var type: EffectType
	var artist: String
	var mark: CandidateState.Mark
	var ability: String
	var approach: String
	var fact: String


class Option extends RefCounted:
	var id: String
	var label: String
	var next: String
	var exit: String
	var effects: Array[Effect] = []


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
	## 位於會留下記憶的場景時為真：第一次的選擇就是最後決定。
	var is_final: bool


class Scene extends RefCounted:
	var id: String
	var artist: String
	var action: String
	var when: Array[Condition] = []
	var steps: Array[Step] = []
	## 正常結束後接續的場景。
	var next_scene: String
	## 場景中有任何影響關係或情報的效果。重看時完整重演當時的路線，見 StoryPlayer。
	var is_remembered: bool


var scenes: Dictionary[String, Scene] = {}


static func from_data(data: Dictionary) -> Story:
	var story: Story = Story.new()
	for record: Dictionary in data["scenes"]:
		var scene: Scene = Scene.new()
		scene.id = record["id"]
		scene.artist = record["artist"]
		scene.action = record["action"]
		scene.when = _conditions(record)
		scene.next_scene = record.get("next_scene", "")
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
		story.scenes[scene.id] = scene
	return story


## 依資料順序，第一個符合條件的場景。沒有時回傳 null。
func scene_for(session: GameSession, artist_id: String, action: String) -> Scene:
	for scene: Scene in scenes.values():
		if scene.artist == artist_id and scene.action == action and session.meets(scene.when):
			return scene
	return null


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
	step.next = record.get("next", "")
	step.exit = record.get("exit", "")
	for item: Dictionary in record.get("choices", []):
		var option: Option = Option.new()
		option.id = item["id"]
		option.label = item["label"]
		option.next = item.get("next", "")
		option.exit = item.get("exit", "")
		option.effects = _effects(item)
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
