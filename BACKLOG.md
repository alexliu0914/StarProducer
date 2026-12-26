# 待辦
## P1 順序
1. ~~P1.1 遊戲核心、養成公式、時間系統~~
2. ~~P1.2 存檔、讀檔與自動備份~~
3. P1.3 探索、角色介紹、簽約，另一位新人加入對手並寫入 `rival_id`。存檔須升級到第 2 版。
   * 標題畫面接上存讀檔。新遊戲會取代自動存檔，須先提醒玩家。
   * 顯示 `RECOVERED` 等讀檔結果與自動存檔失敗，建議文字見 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md)。
4. P1.4 每週行程介面、預覽與週報。
   * Android 進入背景時呼叫 `GameService.autosave()`，保存排程草稿。
5. P1.5 徵選、固定對手與合演事件，補上 398 分、446 分、100000 元的樣例測試。
   * 鎖定格需記在 `GameState`，並讓 `check_plan` 放行。目前排入 `joint` 一律回傳 `EVENT_ONLY`。
   * 驗證器補上事件間的關係：效果週次晚於觸發週、加分週有徵選、次數不超過鎖定格數、鎖定的動作為 `event_only`。
6. P1.6 首月完整遊玩與 APK 驗收。
## 待企劃確認
* 正式套件名稱。目前為 `com.starproducer.game`，上架後不能更改。
## 待專案擁有者操作
* 設定 GitHub Secret `ANDROID_DEBUG_KEYSTORE_BASE64`，步驟見 [BUILD](docs/BUILD.md)。
## 驗證缺口
* Android 實機：冷啟動、飛航模式、觸控、返回鍵、瀏海安全區。
* 存檔：Android 實機的讀寫、強制關閉與空間不足，以及斷電後的恢復。
* Windows 實機：視窗、全螢幕與字體顯示。
## 後續
* 延長 `final_week` 或調整開局數值前，先決定舊存檔如何升級，見 [SAVE_FORMAT](docs/SAVE_FORMAT.md)。
* 多年存檔改在背景執行緒寫入，或只追加新的一週。最晚在開放第 2 年前處理，先以手機實測決定。
* 遊戲內授權頁，列出 Godot 與 Noto Sans TC。發布前必須完成。
* 正式簽章與上架流程，屬發布階段。
