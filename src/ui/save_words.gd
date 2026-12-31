class_name SaveWords
extends RefCounted
## 存檔失敗的說明，以及這種失敗還可以怎麼處理。每一句都說明原有的存檔沒有改變或受到保護。
## 換行放在句子結束的地方，任何螢幕都不會拆開詞語。

const PROBLEMS: Dictionary[SaveResult.Cause, String] = {
	SaveResult.Cause.NONE: "這份進度還沒有存到任何欄位。",
	SaveResult.Cause.NO_SPACE: "儲存空間不足，請清出空間後再試。\n原有存檔保持不變。",
	SaveResult.Cause.ORIGINAL: "無法另外保留舊的存檔，因此沒有取代它。\n原有存檔沒有改變。",
	SaveResult.Cause.NOT_VERIFIED: "寫入之後讀回的內容不對，因此沒有採用。\n原有存檔沒有改變。如果一直這樣，\n請先不要關閉遊戲，並檢查儲存空間。",
	SaveResult.Cause.WRITE: "檔案寫不進去。原有存檔沒有改變。",
	SaveResult.Cause.UNREADABLE: "自動欄位的檔案暫時讀不到，稍後可以再試。\n原有存檔沒有改變。",
	SaveResult.Cause.PROTECTED: "自動欄位已有受保護的存檔。\n請另存其他欄位，或前往存檔畫面封存。",
	SaveResult.Cause.INVALID_STATE: "目前的遊戲狀態無法存檔，換欄位也一樣。\n原有存檔沒有改變。",
}


## 玩家自己選的欄位存不進去時的說明。
static func explain(result: SaveResult) -> String:
	match result.status:
		SaveResult.Status.NO_GAME:
			return "目前沒有進行中的遊戲。"
		SaveResult.Status.PROTECTED:
			return "這個欄位裡有目前讀不出來的存檔。為了不毀掉它，請換一個欄位，或先封存。"
	return problem(result)


## 自動存檔的問題。還沒有任何存檔結果時，result 為 null。
static func problem(result: SaveResult) -> String:
	return PROBLEMS[_cause_of(result)]


## 再存一次有沒有可能成功。
static func can_retry(result: SaveResult) -> bool:
	return not _cause_of(result) in [SaveResult.Cause.PROTECTED, SaveResult.Cause.INVALID_STATE]


static func can_save_elsewhere(result: SaveResult) -> bool:
	return _cause_of(result) != SaveResult.Cause.INVALID_STATE


static func _cause_of(result: SaveResult) -> SaveResult.Cause:
	return result.cause if result else SaveResult.Cause.NONE
