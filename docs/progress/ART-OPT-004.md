# ART-OPT-004：美術交付規格與自動對齊研究，2026-12-28，已合併（PR #23，main `ea17b91`）
分支 `claude/art-opt-004`，由 main `7328784` 建立，2026-12-29 同步到 main `3a3f81d`（已含 PR #20、#21）與美術分支 `cdc1a73`。只新增文件、研究程式與測試，**沒有修改遊戲、原圖、正式素材與美術分支**。
### 完成範圍
* [CHARACTER_DELIVERY](../CHARACTER_DELIVERY.md)：四位角色與五套服裝的 ID、九種表情、定位、可直接載入 AI 工具的臉部遮罩、Alpha、提示詞範本與退件條件。
* [EXPRESSION_ALIGNMENT](../EXPRESSION_ALIGNMENT.md)：AI 重畫整張圖時的對齊、色偏修正與局部合成，以及哪些必須退件。
* [ART-OPT-PLAN](../ART-OPT-PLAN.md)：決策、各項工作的進度與接下來的工作。
* `tools/art/source_archive.sha256` 由 70 張更新為 78 張，新增的底稿也受到誤打包檢查保護。
### 重現指令
```bash
python3 -m unittest discover -s tools/art/tests
python3 tools/art/experiments/align_expression.py
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|遊戲測試 606 項、工具測試 145 項、金鑰測試 18 項|PASS|本機 `tools/verify.sh`|
|78 個模擬案例的判定|PASS（模擬圖）|包含頭歪、髮絲重畫、翻轉、換人等反例|
|Linux 與 Windows CI|以 PR 的檢查為準||
|真正的 AI 交付圖|未驗證|尚未交付|
### 畫面位置
`docs/images/art-opt-004/`，都是模擬圖，不是正式美術。
### 獨立審查
兩輪共 13 項成立，全部修正並補上測試。最重要的是耳環與瀏海在矩形範圍內被改掉時不會回報，也會進入成品，現在只採用臉部輪廓以內的像素。成品在輪廓以外與立繪逐像素相同。頭部移動的上限由 1.5 收緊為 0.8 像素。
### 下一步
整批驗收工具為 ART-OPT-004B，另外的 PR。唐心妍基礎立繪 V2 的外觀核准保留，技術驗收待修正，不登記例外。V3 與周以辰 V1 已由美術端交付，外觀核准，唯讀量測見 [CHARACTER_DELIVERY](../CHARACTER_DELIVERY.md) 與 [BACKLOG](../../BACKLOG.md)。
