class_name TraitWords
extends RefCounted
## 把天賦的實際效果寫成玩家看得懂的文字。文字由規則資料產生，因此不會和實際效果不同。


## 種類與稀有度，例如「稀有天賦」。
static func kind(rules: Traits, item: Traits.Trait) -> String:
	match item.kind:
		Traits.Kind.CORE:
			return "核心天賦"
		Traits.Kind.NEGATIVE:
			return "弱點"
	return "%s天賦" % rules.rarity_of(item).name


## 每個效果一行。還沒有對應課程的能力會明白寫出來。
static func effects(catalog: Catalog, item: Traits.Trait) -> Array[String]:
	var lines: Array[String] = []
	for effect: Traits.Effect in item.effects:
		var is_every: bool = effect.abilities.size() == Abilities.IDS.size()
		var target: String = "所有課程" if is_every else "%s課程" % _names(effect.abilities)
		lines.append("%s%s的成長 %+d%%" % [_condition(catalog, effect), target, effect.percent])
		var closed: Array[String] = effect.abilities.filter(func(ability: String) -> bool: return not catalog.has_course(ability))
		if not closed.is_empty() and not is_every:
			lines.append("%s課程還沒有開放" % _names(closed))
	return lines


static func _names(abilities: Array[String]) -> String:
	return "、".join(abilities.map(func(ability: String) -> String: return Abilities.NAMES[ability]))


static func _condition(catalog: Catalog, effect: Traits.Effect) -> String:
	match effect.when:
		Traits.When.LESSON_FROM:
			return "每週第 %d 堂課起，" % effect.amount
		Traits.When.LESSON_UNTIL:
			return "每週第一堂課，" if effect.amount == 1 else "每週前 %d 堂課，" % effect.amount
		Traits.When.SWITCHED:
			return "和這週上一堂課不同種類時，"
		Traits.When.STREAK:
			return "這週緊接著上同一種課時，"
		Traits.When.TIRED:
			return "疲勞達到 %d 時，" % catalog.tired_fatigue
		Traits.When.BELOW:
			return "能力不到 %d 時，" % effect.amount
		Traits.When.ABOVE:
			return "能力達到 %d 後，" % effect.amount
	return ""
