class_name LedgerWords
extends RefCounted
## 某一格為什麼改成休息的說明。選活動、預覽與週報使用同一份文字。


## cost 為原本排定的費用。course、當時的能力 value 與每週堂數 weekly_limit 只有課程需要。沒有改成休息時為空字串。
static func interruption(reason: LedgerEntry.Reason, cost: int, course: Courses.Course = null, value: int = 0, weekly_limit: int = 0) -> String:
	match reason:
		LedgerEntry.Reason.LOCKED:
			return "%s需要 %d，目前 %d" % [Abilities.NAMES[course.ability], course.requires, value]
		LedgerEntry.Reason.CAPPED:
			return "%s已經沒有成長空間" % Abilities.NAMES[course.ability]
		LedgerEntry.Reason.WEEKLY_LIMIT:
			return "%s這週已經上滿 %d 堂" % [Abilities.NAMES[course.ability], weekly_limit]
		LedgerEntry.Reason.NO_CASH:
			return "公司資金不足 %d 元" % cost
		LedgerEntry.Reason.EXHAUSTED:
			return "太累了，需要先休息"
	return ""
