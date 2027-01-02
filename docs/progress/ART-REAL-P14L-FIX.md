# 許知遠 `growth3` 的頸部修正，給美術端（ChatGPT），p14l
2027-01-02。專案擁有者決定修正 p14i 的頸部瑕疵。**瑕疵來自開發端的第一版模板，p14i 的製作沒有問題。** 其餘全部維持 p14i，包含服裝、姿勢、臉與表情。

**p14i 保留不動，不可覆蓋。** 修正版放在 `p14l`。

![左為 p14i，中為可以改的範圍，右為工具算出的候選](../images/p14l/before-after.jpg)
## 要修什麼
座標為原圖像素，可以改的範圍是 [neck-fix-mask.png](../images/p14l/neck-fix-mask.png) 的白色，共 89 個像素。**以外的像素必須與 p14i 逐像素相同。**

|位置|問題|修成|
|---|---|---|
|右耳下方，x 484～487、y 188～202|舊的酒紅高領|去除。脖子右緣的亮邊由上往下連續，旁邊是透明背景|
|左側脖子，x 391～402、y 206～218|鋸齒|約 1.5 像素寬的柔邊，往下接到新外套的領子|

全部在臉部鎖定區以外，**不影響表情的沿用**。兩張圖要做完全相同的修正。
## 兩種做法，擇一
### 使用工具
```bash
mkdir -p /tmp/archive && git archive a2fc3ade41f49bcb03b983fbd0d06e849f6a570f p14i p14i-source | tar -x -C /tmp/archive
python3 tools/art/experiments/fix_p14i_neck.py /tmp/archive /tmp/p14l
```
輸出兩張**候選**，各改變 46 個像素，都在遮罩以內。顏色只取自 p14i、你的 `body-only.png` 與核准的立繪，沒有另外畫。同樣的輸入每次得到相同的像素；檔案的校驗碼會隨 Pillow 的版本改變，下表是 CI 使用的版本。

|檔案|候選的 SHA-256|
|---|---|
|`reference.png`|`78bba06e789f35646aff0bad2684ccba1b2871aeef0e920b2cf4b4b133f4170e`|
|`determined.png`|`06f08335b24566fb2d6439ac15cf726eeb7c07d009aace7d846642dfa52668a7`|

請放大看過。滿意可以直接作為 p14l 交付，不滿意就在遮罩以內手動修整。**檔案要由美術端交付才算正式，工具的輸出不是。**
### 手動修整
在遮罩以內修 `reference.png`，再把同一份結果套到 `determined.png`。不要重新疊模板，那會改到遮罩以外。
## 交付
```text
p14l/characters/yuan/growth3/reference.png
p14l/characters/yuan/growth3/determined.png
p14l/SHA256SUMS
p14l/delivery.json          {"simulated": false, "note": "由 p14i 修正頸部，註明使用工具或手動"}
```
## 重新驗收時會確認
|項目|標準|
|---|---|
|遮罩以外與 p14i 不同的像素|0|
|`head_template.py yuan/growth3 --check`|結束碼 0|
|臉部鎖定區與 `default`|0 個像素不同|
|`determined` 與 p14g 的來源比對|0 個像素不同|
|外觀與五個五官欄位|由專案擁有者重新確認，不沿用 p14i 的結果|
