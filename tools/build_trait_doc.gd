extends SceneTree
## 開發用：由 data/traits.json 產生 docs/TRAIT_CATALOG.md。加上 --check 只檢查文件是否和資料一致。

const PATH: String = "res://docs/TRAIT_CATALOG.md"
const REVEALS: Dictionary[Traits.Reveal, String] = {Traits.Reveal.AUDITION: "試演", Traits.Reveal.SIGNING: "簽約"}

var _catalog: Catalog = ContentLoader.load_catalog().catalog


func _initialize() -> void:
	var text: String = _build()
	if "--check" in OS.get_cmdline_user_args():
		if FileAccess.get_file_as_string(PATH) != text:
			push_error("docs/TRAIT_CATALOG.md 與資料不同，請執行 tools/build_trait_doc.gd")
			quit(1)
			return
		print("天賦清單與資料一致")
	else:
		FileAccess.open(PATH, FileAccess.WRITE).store_string(text)
	quit()


func _build() -> String:
	var rules: Traits = _catalog.traits
	var lines: PackedStringArray = ["# 全部天賦與特質", "",
		"由 `tools/build_trait_doc.gd` 從 `data/traits.json` 產生，請修改資料後重新執行工具。規則見 [TRAIT_SYSTEM](TRAIT_SYSTEM.md)。",
		"六項能力都有課程，因此每一項都會在正式結算中生效，由 `test_courses.gd` 逐項檢查。", ""]
	var groups: Array[Array] = [["核心天賦", TraitRules.candidates(rules, Traits.Kind.CORE, "", [])]]
	for rarity: Traits.Rarity in rules.rarities:
		groups.append(["%s（%d%%）" % [rarity.name, rarity.weight], TraitRules.candidates(rules, Traits.Kind.POSITIVE, rarity.id, [])])
	groups.append(["弱點", TraitRules.candidates(rules, Traits.Kind.NEGATIVE, "", [])])
	for group: Array in groups:
		lines.append_array(["## %s，%d 種" % [group[0], group[1].size()], "|名稱|ID|類別|效果|揭露|不能同時擁有|", "|---|---|---|---|---|---|"])
		for id: String in group[1]:
			lines.append(_row(rules, rules.all[id]))
		lines.append("")
	return "\n".join(lines).strip_edges() + "\n"


func _row(rules: Traits, item: Traits.Trait) -> String:
	var others: Array = rules.conflicts.get(item.id, []).map(func(id: String) -> String: return rules.all[id].name)
	others.sort()
	return "|%s|`%s`|%s|%s|%s|%s|" % [item.name, item.id, Traits.CATEGORIES[item.category], "；".join(TraitWords.effects(_catalog, item)),
		"發揮作用 %d 堂課" % item.lessons if item.reveal == Traits.Reveal.LESSONS else REVEALS[item.reveal],
		"、".join(others) if others else "無"]
