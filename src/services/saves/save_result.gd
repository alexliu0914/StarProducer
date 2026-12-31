class_name SaveResult
extends RefCounted
## 存檔結果。只有 SAVED 保證新進度已寫入，其他結果都保留原有進度。

enum Status {
	SAVED,
	NO_GAME, ## 目前沒有遊戲
	PROTECTED, ## 槽內有無法辨識但可能有效的存檔，須先由玩家刪除
	INVALID_STATE, ## 遊戲狀態不合法，屬程式錯誤
	IO_ERROR, ## 寫入或改名失敗，例如空間不足
}
## 失敗的原因，決定玩家可以怎麼處理。
enum Cause {
	NONE,
	NO_SPACE, ## 儲存空間不足。同一個磁碟的其他欄位通常也寫不進去
	ORIGINAL, ## 無法另存槽內的舊檔，因此沒有取代它
	NOT_VERIFIED, ## 寫入後讀不回來，或內容不同。新檔沒有採用
	WRITE, ## 其他寫入或改名的錯誤
	UNREADABLE, ## 槽內的檔案暫時讀不到，稍後可以再試
	PROTECTED, ## 槽內的存檔受保護，再試一次也不會改變
	INVALID_STATE, ## 遊戲狀態無法存檔，換欄位也一樣
}

var status: Status
var detail: String
var cause: Cause


func _init(result_status: Status, result_detail: String = "", result_cause: Cause = Cause.NONE) -> void:
	status = result_status
	detail = result_detail
	cause = result_cause
