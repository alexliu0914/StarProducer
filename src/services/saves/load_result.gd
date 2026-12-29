class_name LoadResult
extends RefCounted
## 讀檔結果。只有 LOADED 與 RECOVERED 會帶有 session。

enum Status {
	LOADED,
	RECOVERED, ## 正式檔不可用，改由 source 指出的檔案讀出，原因在 errors
	EMPTY, ## 沒有存檔
	DAMAGED, ## 檔案損壞，且沒有可用的備份
	UNREADABLE, ## 檔案存在但系統無法讀取，例如暫時被其他程式鎖住。稍後再試
	NEWER_SCHEMA, ## 由較新版本的遊戲建立
	INCOMPATIBLE_CATALOG, ## 遊戲內容版本不同
	MIGRATION_FAILED, ## 仍然支援的舊格式，但升級失敗
	RETIRED_SCHEMA, ## 格式太舊，已經不再支援。不解讀內容，保護原檔
	REJECTED, ## 檔案完整（校驗碼正確），但內容不符合目前的規則。可能是規則或資料改動造成，因此保護原檔
}

enum Source {
	MAIN,
	INTERRUPTED, ## 上次存檔在最後一步前中斷，但新檔已完整寫入
	BACKUP,
}

var status: Status = Status.DAMAGED
var source: Source = Source.MAIN
var errors: PackedStringArray = []
var session: GameSession
## UTC Unix 秒數。
var saved_at: int
var game_version: String
## 檔案的格式版本。只有內容有效時才會填入。
var schema: int


static func failed(failed_status: Status, error: String) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	result.status = failed_status
	result.errors.append(error)
	return result
