# 測試
## 執行
```bash
tools/verify.sh
```
本機與 CI 使用同一支腳本。任何一步失敗都回傳非零。
|步驟|確認內容|
|---|---|
|匯入|全新 checkout 可匯入資源，腳本無編譯錯誤|
|啟動|headless 開啟標題畫面 30 影格並印出「啟動完成」|
|資料驗證|`data/opening.json` 通過，重複 ID 的樣本必須被拒|
|測試|`tests/test_*.gd` 全數通過，刻意失敗的樣本必須回傳非零|
|測試金鑰|`tools/test_debug_keystore.sh`，14 種情境。需要 JDK，CI 缺少時視為失敗，本機缺少時標示未驗證|

Godot 遇到腳本錯誤時仍可能以 0 結束。`tools/common.sh` 的 `run_godot` 因此也檢查輸出，出現 `ERROR` 即視為失敗。
## 單獨執行
```bash
GODOT=.toolchain/godot-4.7.2-stable/godot
$GODOT --headless --path . --script res://tools/validate_data.gd -- res://data/opening.json
$GODOT --headless --path . --script res://tests/run_tests.gd
```
## 檢查測試是否有效
```bash
tools/check_mutations.py
```
在暫存副本逐項改壞規則與金鑰檢查，任何一項沒被測試抓到就回傳非零。需要 Python 3 與 JDK，不在 CI 內。修改清單列出的程式時，要同步更新清單。
## 新增測試
在 `tests/` 建立 `test_名稱.gd`，繼承 `TestCase`，方法以 `test_` 開頭，可使用 `await`。沒有執行任何斷言的測試視為失敗。
## 固定種子
`test_seeded_rng.gd` 記錄種子 42 的前八個結果。升級引擎後若此測試失敗，代表舊存檔的後續亂數會改變，須先決定存檔相容做法，不可直接改掉數字。
## 畫面檢查
需要顯示環境，雲端以 Xvfb 執行。輸出目錄須先存在。
```bash
mkdir -p /tmp/shots
xvfb-run -a -s "-screen 0 1700x800x24" $GODOT --path . --audio-driver Dummy \
  --rendering-driver opengl3 --resolution 1600x720 \
  --script res://tools/capture_title.gd -- /tmp/shots 20x9
```
