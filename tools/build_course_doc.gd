extends SceneTree
## 開發用：由 data/courses.json 產生 docs/COURSE_CATALOG.md。加上 --check 只檢查文件是否和資料一致。

const PATH: String = "res://docs/COURSE_CATALOG.md"


func _initialize() -> void:
	var text: String = _build(ContentLoader.load_catalog().catalog)
	if "--check" in OS.get_cmdline_user_args():
		if FileAccess.get_file_as_string(PATH) != text:
			push_error("docs/COURSE_CATALOG.md 與資料不同，請執行 tools/build_course_doc.gd")
			quit(1)
			return
		print("課程清單與資料一致")
	else:
		FileAccess.open(PATH, FileAccess.WRITE).store_string(text)
	quit()


func _build(catalog: Catalog) -> String:
	var lines: PackedStringArray = ["# 全部培訓課程", "",
		"由 `tools/build_course_doc.gd` 從 `data/courses.json` 產生，請修改資料後重新執行工具。規則見 [COURSE_SYSTEM](COURSE_SYSTEM.md)。", "",
		"## 能力階段的學習效率", "|能力|效率|", "|---|---|"]
	var stages: Array[Courses.Stage] = catalog.courses.stages
	for index: int in stages.size():
		lines.append("|%d～%d|%d%%|" % [stages[index].from, stages[index + 1].from - 1 if index + 1 < stages.size() else Abilities.MAXIMUM, stages[index].percent])
	lines.append_array(["", "## 課程，%d 種" % catalog.courses.all.size(), "「每點費用」以效率與天賦都是 100% 計算。",
		"|排序|名稱|ID|能力|等級|門檻|費用|基礎成長|疲勞|疲勞時成長|每點費用|圖示|開放|說明|", "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"])
	for course: Courses.Course in catalog.courses.all:
		lines.append("|%d|%s|`%s`|%s|%s|%d|%d 元|%d|+%d|%d%%|%d 元|`%s`|%s|%s|" % [course.order, course.name, course.id, Abilities.NAMES[course.ability], Courses.LEVELS[course.level],
			course.requires, course.cost, course.gain, course.fatigue, course.tired_percent, roundi(float(course.cost) / course.gain), course.icon, "是" if course.is_open else "否", course.text])
	return "\n".join(lines) + "\n"
