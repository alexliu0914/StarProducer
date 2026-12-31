class_name PreviewWords
extends RefCounted
## 執行前的文字，2026-12-31 核准。這時還沒有結算，因此都說「結算後將」，不使用週報的說法。

const ILLEGAL: String = "請先修正標示的行程，才能預覽這週。"
const RESTING: String = "這週將全程休息，仍需支付租金。"
const BANKRUPT_TITLE: String = "這週結束後公司將會破產"
const CHANGED_TITLE: String = "預覽已經更新"
const CHANGED: String = "行程或公司的狀況和剛才的預覽不同，因此還沒有執行。\n請重新確認這週的預覽。"


## 草稿存不進去時仍然可以繼續，但要一直看得到，而且只說做得到的事。
static func not_saved(result: SaveResult) -> String:
	if SaveWords.can_retry(result):
		return "行程還沒保存。\n可以繼續，執行後會再試著保存。"
	if SaveWords.can_save_elsewhere(result):
		return "行程還沒保存。\n可以繼續，之後要另存到其他欄位。"
	return "行程還沒保存。\n目前的狀態無法存檔。"


## 負債、破產與最後一週。沒有需要說的時為空字串。is_brief 為大字模式放得下一行的精簡版本，意思相同。
static func forecast(outlook: WeekOutlook, is_brief: bool = false) -> String:
	var debt: String = _debt(outlook)
	match outlook.standing():
		WeekOutlook.Standing.IN_DEBT:
			return "這週結算後將負債 %s 元，記得安排收入。" % debt
		WeekOutlook.Standing.LAST_CHANCE:
			if is_brief:
				return "結算後將負債 %s 元，下週若仍負債就會破產。" % debt
			return "這週結算後將負債 %s 元，下週若仍有負債，公司將會破產。" % debt
		WeekOutlook.Standing.BANKRUPT:
			return "這週結算後將負債 %s 元，公司將會破產。" % debt
		WeekOutlook.Standing.ENDED:
			return "這是最後一週，執行後將進入首月結算。"
		WeekOutlook.Standing.ENDED_IN_DEBT:
			return "這是最後一週，結算後仍將負債 %s 元。" % debt
	return ""


static func bankruptcy(outlook: WeekOutlook) -> String:
	return "結算後公司將負債 %s 元，已超過負債寬限。\n執行後，本局遊戲將結束。\n你可以回去調整行程，增加收入或減少支出。" % _debt(outlook)


static func _debt(outlook: WeekOutlook) -> String:
	return UiTokens.money(-outlook.report.cash_end)
