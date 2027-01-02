# 開發指南
## 開始
需要 Linux x86_64、bash、curl、unzip。工具只裝進專案內的 `.toolchain/`，不改全機設定。
```bash
tools/install_godot.sh   # 安裝固定版本並核對 SHA512
tools/verify.sh          # 匯入、啟動、資料驗證、全部測試
.toolchain/godot-4.7.2-stable/godot --path .   # 有桌面環境時直接執行遊戲
```
在 Windows 開發時，從 Godot 官網下載 4.7.2 標準版（不是 .NET 版），匯入 `project.godot` 後按 F5。
## 固定版本
版本與雜湊集中在 `tools/versions.env`。引擎為 Godot 4.7.2 標準版，Compatibility Renderer，基準畫布 1280×720 橫向。4.8 於 2026-12-10 才發布，首輪先用已有兩次維護更新的 4.7 系列。
## 目錄
|路徑|內容|
|---|---|
|`src/domain`|純 `RefCounted` 規則，不碰畫面與檔案。`GameSession` 是唯一入口，`WeekRules` 結算一週|
|`src/services`|內容讀取與驗證、裝置設定、存檔。畫面以 `GameService` 為入口，見 [SAVE_SYSTEM](SAVE_SYSTEM.md)|
|`src/ui`、`scenes`|畫面與導覽，不計算規則。見 [UI_DESIGN](UI_DESIGN.md) 與 [SCREEN_FLOW](SCREEN_FLOW.md)|
|`data`|JSON 靜態內容|
|`assets`|字型、圖示、主題|
|`tests`|無畫面測試。`fixtures` 是刻意錯誤的資料與測試|
|`tools`|安裝、驗證、建置與截圖腳本|
## 約定
* 未標型別的宣告會直接編譯失敗，由 `project.godot` 的 `untyped_declaration=2` 強制執行。
* 規則需要隨機值時一律使用 `SeededRng`。種子與狀態以十進位字串存檔。
* `ContentValidator` 拒絕未知欄位。新增資料欄位時，同時更新驗證器、測試與 `docs/03-Architecture.md`。
* `.uid` 與 `.import` 檔需要提交。`.godot/` 不提交。
## 規則資料
數值都在 `data/opening.json`，課程與能力階段在 `data/courses.json`，見 [COURSE_SYSTEM](COURSE_SYSTEM.md)，能力的範圍、資質與等級在 `data/abilities.json`，調整平衡不必改程式。改變能力的產生規則時必須提高 `generation`，見 [ABILITY_SYSTEM](ABILITY_SYSTEM.md)。
|欄位|用途|
|---|---|
|`rules.final_week`|首月結束的週次|
|`rules.debt_grace_weeks`|負債後可再經營的週數|
|`rules.exhausted_fatigue`|動作前疲勞達此值就強制休息|
|`rules.tired_fatigue`|訓練前疲勞達此值，成長就乘上課程的 `tired_percent`|
|`rules.audition`|排練加分、計入格數、疲勞扣分除數、獲勝粉絲。P1.5 起使用|
|`actions[].weekly_limit`|每週可排格數，省略代表不限|
|`actions[].name`|顯示給玩家的名稱|
|`actions[].offered`|false 時不列為可以新排入的選項，已經排入的照常執行。省略代表可以|
|`actions[].event_only`|只能由事件安排，玩家不可自行排入|
|`events`|觸發條件、選項與效果。P1.5 起使用|
## 可逆假設
|假設|原因|
|---|---|
|較新、內容版本不同或無法升級的存檔一律拒絕覆寫，須先刪除該槽|規格只要求不可默默覆寫，未說明玩家如何重新使用該槽|
|一個自動槽，新遊戲會取代前一局的自動存檔|規格指定一個自動槽|
|存檔出現未知欄位視為損壞|避免下次存檔默默丟掉資料|
|套件名稱 `com.starproducer.game`|2026-12-31 原則上沿用，登記在 `tools/android_identity.env` 並於建置時核對。更改後無法覆蓋安裝，上架後不可改|
|能力值範圍 0～1000|現有上限為 900，規格未寫總上限|
|設定沒有音量選項|P0 沒有聲音，不放無作用的音量選項|
|只輸出 arm64-v8a|縮小測試包。需要 32 位元裝置時在 `export_presets.cfg` 開啟|
## 素材來源
|素材|來源與授權|
|---|---|
|`NotoSansTC-Regular.otf`、`NotoSansTC-Bold.otf`|[Noto CJK Sans2.004](https://github.com/notofonts/noto-cjk/tree/Sans2.004)，SIL OFL 1.1，全文在 `assets/fonts/OFL.txt`，隨遊戲一併匯出|
|`NotoSerifTC-Black.otf`|[Noto CJK Serif2.003](https://github.com/notofonts/noto-cjk/tree/Serif2.003)，SIL OFL 1.1，授權全文相同|
|`art_sources/`|核准的美術原圖，只供製作，不匯入也不打包|
|`assets/art/`|正式美術，由 `tools/art/build_official_art.py` 產生|
|`assets/placeholder/`|原創介面圖示，由 `tools/placeholder_art/generate.py` 產生，不是正式美術|
|遊戲圖示|本專案原創 SVG|
