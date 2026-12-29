# ART-OPT-004B：整批美術交付驗收，2026-12-29，開發中
分支 `claude/art-opt-004b`，以 main `34c4966` 加上 PR #20、#21、#23 的整合結果為基礎。**還沒有建立 PR**：依賴的 PR 合併後，以最新 main 重新核對再建立。沒有修改遊戲、原圖、正式素材與既有工具的門檻。
### 依賴
|來源|使用的內容|
|---|---|
|PR #21（ART-OPT-003）|`overlays.py`、`build_overlays.py`、`expression_sets.json`：臉部輪廓、覆蓋圖檢查、整組完整性|
|PR #23（ART-OPT-004）|`align_expression.py`：對齊、只採用臉部與退件條件。`source_archive.sha256` 的 73 張底稿|
|PR #20（ART-OPT-002）|沒有直接使用，只確認合併後沒有衝突|
### 完成範圍
* 一次檢查整批交付：檔名、格式、校驗碼、設計稿誤交、重複檔案、基礎立繪定位、表情、九種表情互不替代、完整重組與缺圖。
* 視覺報告 `report.html`、機器可讀的 `report.json`，以及綁定檔案校驗碼的人工審核表。
* 模擬素材有明確標示，而且不可能被核准。
* 用法與限制見 [DELIVERY_ACCEPTANCE](../DELIVERY_ACCEPTANCE.md)。
### 重現指令
```bash
python3 -m unittest discover -s tools/art/tests
python3 tools/art/experiments/delivery_rehearsal.py
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|單元測試 35 項|PASS|本機，`test_accept_delivery.py`|
|全規模演練|PASS（模擬素材）|四位、五套、九種表情，179 張圖與 12 種錯誤全部與預期相同|
|真實表情素材|NOT VERIFIED|尚未交付|
|手機實機|PENDING DEVICE VALIDATION|未執行|
### 獨立審查
兩輪共 11 項成立，全部修正並補上測試。最重要的三項：重跑時可能刪除別人的目錄、更換基礎立繪後舊的核准仍然有效、人工審核紀錄可能遺失。
### 下一步
等待專案擁有者確認後才建立 PR。
