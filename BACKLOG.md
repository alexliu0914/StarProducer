# 待辦
## P1 順序
1. ~~P1.1 遊戲核心、養成公式、時間系統~~
2. ~~P1.2 存檔、讀檔與自動備份~~
3. P1.3 探索、角色介紹、簽約。
   * ~~P1.3A UI 架構、美術規格與畫面原型~~
   * 接上正式簽約：`ContractScreen._finish` 改呼叫 `GameSession.sign_artist`，另一位新人寫入 `rival_id`，存檔升級到第 2 版。
   * 探索進度目前在 `PrototypeState`，正式化時移入 `GameState`。
   * 補上試演，讓玩家由試演得知主能力。能力在試演前是否隱藏待企劃確認。
   * 自動存檔失敗時提醒玩家，訊號為 `GameService.autosaved`。
   * ~~P1.3B 第一輪：五張場景與兩位新人的全身立繪~~
   * 十張表情與兩張頭像，由 ChatGPT 製作，規格見 [ART_DIRECTION](docs/ART_DIRECTION.md)。
4. P1.4 每週行程介面、預覽與週報。
   * Android 進入背景時呼叫 `GameService.autosave()`，保存排程草稿。
5. P1.5 徵選、固定對手與合演事件，補上 398 分、446 分、100000 元的樣例測試。
   * 鎖定格需記在 `GameState`，並讓 `check_plan` 放行。目前排入 `joint` 一律回傳 `EVENT_ONLY`。
   * 驗證器補上事件間的關係：效果週次晚於觸發週、加分週有徵選、次數不超過鎖定格數、鎖定的動作為 `event_only`。
6. P1.6 首月完整遊玩與 APK 驗收。
## 待企劃確認
* 正式套件名稱。目前為 `com.starproducer.game`，上架後不能更改。
## 待專案擁有者操作
* 已完成：GitHub Secret `ANDROID_DEBUG_KEYSTORE_BASE64`，P1.3A 的 Actions 建置已使用固定金鑰。
## 驗證缺口
* Android 實機：冷啟動時間、幀率與正式美術的記憶體用量。操作、瀏海、翻轉與飛航模式已在 P1.3A 由使用者確認。
* 存檔：Android 實機的強制關閉與空間不足，以及斷電後的恢復。一般存讀檔已在 P1.3A 由使用者確認。
* Windows 實機：視窗、全螢幕與字體顯示。
## 後續
* 延長 `final_week` 或調整開局數值前，先決定舊存檔如何升級，見 [SAVE_FORMAT](docs/SAVE_FORMAT.md)。
* 長期存檔效能，最晚在開放第 2 年前處理，目前只記錄不實作：
  * 先在 Android 實機量測 52、520、1560 週的存讀檔時間，再決定以下做法。
  * 背景非同步存檔，讓寫入離開主執行緒。
  * 歷史帳本分段保存，例如每年一個檔案。
  * 增量寫入，每週只追加新的一頁。
  * 目標是存檔時主執行緒停頓低於一個影格。
* 遊戲內授權頁，列出 Godot 與 Noto Sans TC。發布前必須完成。
* 正式簽章與上架流程，屬發布階段。
