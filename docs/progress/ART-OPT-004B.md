# ART-OPT-004B：整批美術交付驗收與真實基礎立繪評估，2026-12-29，已合併（PR #31，main `8bf4889`）
分支 `claude/art-opt-004b`，2026-12-29 同步到 main `ea17b91`（已含 PR #20、#21、#23）與美術分支 `7577e0a`。只新增工具、文件與測試，**沒有修改正式的 `CharacterView`、劇本、存檔、素材、核准原圖與美術分支，也沒有新增可簽約的藝人**。
### 完成範圍
* `accept_delivery.py`：一次檢查整批交付，包含檔名、格式、校驗碼、設計稿誤交、重複、基礎立繪定位、表情、九種表情互不替代、完整重組與缺圖。輸出視覺報告、JSON 與綁定檔案的人工審核表。
* `assess_base.py`：評估正式基礎立繪，檢查建議的臉部座標能不能用覆蓋圖製作表情。
* 兩張真實素材的結果見 [BASE_ASSESSMENT](../BASE_ASSESSMENT.md)。建議座標沒有登記到遊戲。
* `tools/art/source_archive.sha256` 更新為 79 張。
### 重現指令
```bash
python3 -m unittest discover -s tools/art/tests
python3 tools/art/experiments/delivery_rehearsal.py
python3 tools/art/assess_base.py zhou/default 立繪.png --output build/art/base
```
### 測試結果
|項目|狀態|證據|
|---|---|---|
|遊戲測試 606 項、工具測試 198 項、金鑰測試 18 項|PASS|本機 `tools/verify.sh`|
|唐心妍 V4、周以辰 V1 的基礎立繪|PASS，人工審核 PENDING|正式工具獨立量測|
|唐心妍的表情製作|**NOT_READY**|遠側的五官蓋不滿|
|周以辰的表情製作|READY，眼鏡必須固定|八種模擬表情通過|
|全規模演練|PASS（模擬素材）|四位、五套、九種表情，179 張圖與 12 種錯誤全部與預期相同|
|Linux、Windows、Android|以 PR 的檢查為準||
|真正的表情圖|NOT VERIFIED|尚未交付|
|手機實機|PENDING DEVICE VALIDATION|未執行|
### 畫面位置
`docs/images/art-opt-004b/`。
### 下一步
兩張立繪已於 2026-12-29 核准。唐心妍的表情做法由 [ART-OPT-005](ART-OPT-005.md) 製作原型。
