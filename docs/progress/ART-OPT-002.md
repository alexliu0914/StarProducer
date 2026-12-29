# ART-OPT-002：正式壓縮設定，2026-12-28，已合併（PR #20，main `5b02aaf`）
分支 `claude/art-opt-002`，由 main `7328784` 建立，2026-12-29 同步到 main `66e12e5`。只改匯入設定、檢查工具與文件，**沒有修改遊戲程式、數值、存檔、原始 PNG 與 WebP**。
### 完成範圍
* 兩張人物改為 Lossy 0.95，背景維持 0.95，WebP 編碼器用最高強度。
* APK 由 55,468,948 降為 54,104,980 位元組（−1.30 MiB）。透明度逐像素不變，臉部 41 dB 以上。
* 壓縮設定寫進 `tools/art/art_budget.json` 並由工具檢查，二次有損改為 ERROR。
* 背景目標 900 KiB、頭像匯入尺寸 512。`city_map` 1,015 KiB 是已知的 WARNING。
### 重現指令
```bash
rm -rf .godot/imported && tools/verify.sh
tools/build_android.sh
python3 tools/art/experiments/release_compare.py 基準專案目錄 . build/art/release
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|遊戲測試 606 項（新增 1 項）、工具測試 81 項、金鑰測試 18 項|PASS|本機 `tools/verify.sh`|
|品質 0.90 會被測試擋下|PASS|暫時改設定後確認|
|Linux、Windows、Android|以 PR 的檢查為準||
|手機實機|PENDING DEVICE VALIDATION|未執行|
### 畫面位置
`docs/images/art-opt-002/`，套用前後的人物與遊戲畫面。
### 獨立審查
兩輪共 5 項成立，全部修正並補上測試：未登記種類的圖片也會擋下二次有損、專案設定的平台覆寫、會改變畫面的匯入選項，以及實驗表格的重現方式。
### 限制與下一步
* 頭像尚未交付。512×512 能否達到 50 KiB 的目標還不知道，交付後再決定壓縮方式。
* 字型精簡暫緩。
* 專案擁有者於 2026-12-29 核准把無損強度由 100 改為 99，但不在這個 PR。加入第一批正式覆蓋圖時另開變更，範圍見 ART-OPT-003（PR #21）的 EXPRESSION_OVERLAY「已決定」。
