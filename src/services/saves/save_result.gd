class_name SaveResult
extends RefCounted
## 存檔結果。只有 SAVED 代表新進度已寫入，其他結果都保留原有存檔。

enum Status {
	SAVED,
	NO_GAME, ## 目前沒有遊戲
	PROTECTED, ## 槽內有無法辨識但可能有效的存檔，須先由玩家刪除
	INVALID_STATE, ## 遊戲狀態不合法，屬程式錯誤
	IO_ERROR, ## 寫入或改名失敗，例如空間不足
}

var status: Status
var detail: String


func _init(result_status: Status, result_detail: String = "") -> void:
	status = result_status
	detail = result_detail
