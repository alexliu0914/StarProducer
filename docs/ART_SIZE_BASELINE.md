# 美術與 APK 容量基準
**這是套用 ART-OPT-002 之前的基準。** 套用後的 APK 為 51.60 MiB，見 [ART_COMPRESSION_REPORT](ART_COMPRESSION_REPORT.md) 的「正式套用」。

2026-12-28 於 main `e5a391d10fcb05bb8c9b0c783ddaad1aacf72f50` 量測。Godot 4.7.2、Android Debug、arm64-v8a。

**標示**：MEASURED 為實際量得，ESTIMATED 為模型估算，SIMULATED 為模擬測試，NOT VERIFIED 為尚未驗證。
## 結論
* APK 為 **52.90 MiB**。引擎占 51.8%，字型占 32.1%，全部美術只占 10.7%。目前最大的可控項目是**字型**，不是圖片。
* 54 張美術草稿與 7 張核准原圖都沒有進入 APK。
* 沒有完全重複的素材。3 張圖示疑似未使用，合計 5 KB。
* 圖片真正的成本在記憶體：匯入後 5.6 MiB 的七張圖，解碼後是 49.7 MiB。
## 五種不同的容量
這五個數字量的是不同的東西，不可互相替代。

|量測對象|大小|標示|說明|
|---|---:|---|---|
|Git 歷史，main 可到達的物件|248.9 MiB|MEASURED|`git rev-list --objects --disk-usage origin/main`。大部分是 `docs/` 的截圖與影片|
|Git 歷史，只屬於 `art/source-archive` 的物件|135.3 MiB|MEASURED|備份分支另外增加的部分|
|工作目錄中的 `docs/`|164.5 MiB|MEASURED|不進入 APK|
|美術草稿 54 張 PNG|138.3 MiB|MEASURED|只在備份分支，不在 main|
|核准原圖 7 張 PNG|15.8 MiB|MEASURED|`art_sources/p13b/`，不匯入、不打包|
|遊戲美術 7 張 WebP|10.5 MiB|MEASURED|`assets/art/`，無損|
|Godot 匯入後，全部資源|22.6 MiB|MEASURED|`.godot/imported/` 的 ctex 與 fontdata，含測試樣本|
|Godot 匯入後，七張美術|5.6 MiB|MEASURED|背景 3.88、人物 1.75|
|APK|52.90 MiB|MEASURED|55,468,948 位元組|
|解碼後的貼圖，七張全部載入|49.7 MiB|MEASURED|Godot 的 `Image.get_data_size()`。遊戲在畫面穩定時最多載入 3 張，換場途中 4 張|
|手機的 RAM 與 VRAM|—|NOT VERIFIED|PENDING DEVICE VALIDATION|

工作目錄與 APK 的大小可用 `tools/art/size_report.sh` 重現。
## APK 組成
MEASURED，在本機以 `tools/build_android.sh` 建置，逐檔拆解。每個位元組都有歸類，合計等於檔案大小。

|類別|檔案數|占用 MiB|占比|解壓後 MiB|
|---|---:|---:|---:|---:|
|引擎（`libgodot_android.so`、`libc++`、ICU）|3|27.42|51.8%|78.54|
|字型|3|16.96|32.1%|16.96|
|背景|5|3.88|7.3%|3.88|
|Android 執行檔與資源|96|2.32|4.4%|6.23|
|角色|2|1.75|3.3%|1.75|
|程式|91|0.29|0.6%|0.29|
|遊戲資料|8|0.08|0.2%|0.43|
|檔頭、對齊與簽章|—|0.07|0.1%|0.07|
|場景與主題|14|0.05|0.1%|0.06|
|圖示|20|0.04|0.1%|0.04|
|匯入對應表|139|0.04|0.1%|0.06|
|其他（字型授權）|1|0.00|0.0%|0.00|
|音樂與音效|0|0.00|0.0%|0.00|

`.ctex` 與 `.fontdata` 在 APK 內是「儲存」而不是「壓縮」。前者由 Godot 的副檔名清單決定，後者因為已是壓縮過的資源。因此**匯入後的大小就是 APK 的占用**，兩邊的位元組數相同。
### 與官方建置的對照
MEASURED。[Actions 52291075964](https://github.com/alexliu0914/StarProducer/actions/runs/52291075964) 以官方的 build-tools 與固定金鑰，在同一台主機建置 main `e5a391d` 與本分支的 APK。兩者都是 **55,468,948 位元組**、382 個檔案，與本機相同。因此本次改動沒有增加 APK 容量。逐檔報告在該次執行的 `apk-size-report` 成品。
## 占用最大的 20 個檔案
|檔案|占用位元組|解壓後|儲存方式|
|---|---:|---:|---|
|`lib/arm64-v8a/libgodot_android.so`|25,465,279|76,181,608|deflated|
|`assets/fonts/NotoSerifTC-Black.otf`|7,346,299|7,346,299|stored|
|`assets/fonts/NotoSansTC-Bold.otf`|5,298,378|5,298,378|stored|
|`assets/fonts/NotoSansTC-Regular.otf`|5,142,372|5,142,372|stored|
|`icudt_godot.dat`|2,827,777|4,797,472|deflated|
|`classes.dex`|1,960,045|5,711,532|deflated|
|`assets/art/backgrounds/city_map.webp`|1,061,920|1,061,920|stored|
|`assets/art/characters/mu/default/body.webp`|1,054,346|1,054,346|stored|
|`assets/art/backgrounds/riverside.webp`|876,680|876,680|stored|
|`assets/art/backgrounds/office.webp`|865,374|865,374|stored|
|`assets/art/characters/yuan/default/body.webp`|782,132|782,132|stored|
|`assets/art/backgrounds/title.webp`|699,016|699,016|stored|
|`assets/art/backgrounds/theatre.webp`|568,872|568,872|stored|
|`lib/arm64-v8a/libc++_shared.so`|454,850|1,374,336|deflated|
|`data/story.json`|72,713|379,655|deflated|
|`classes7.dex`|58,427|137,052|deflated|
|`resources.arsc`|38,980|38,980|stored|
|`res/mipmap-xxxhdpi-v4/icon_foreground.webp`|33,010|33,010|stored|
|`res/mipmap/icon_foreground.webp`|33,010|33,010|stored|
|`classes4.dex`|27,734|64,160|deflated|
## 重複與疑似未使用
* 完全重複（SHA-256 相同）：0 組。
* 疑似未使用：`icon_check`、`icon_schedule`、`icon_warning`。清單有記載，程式與場景沒有用到。`schedule` 可能供 P1.4 的行程畫面使用。**只列出，不刪除。**

判斷方式：尋找 `res://` 路徑與 uid、清單 ID 是否出現在程式或資料，以及 `char_%s_%s_body` 這類格式字串能否組出該 ID。
## 底稿是否進入 APK
MEASURED，結果為沒有。APK 內的圖片已改名為雜湊檔名，只看檔名不能判斷，因此逐項核對：
1. 每個檔案的 SHA-256 與底稿的校驗碼比對，清單在 `tools/art/source_archive.sha256`。量測基準時為 61 張，之後隨備份分支更新，目前為 `f02bad2` 的 73 張，重新核對的結果相同。
2. 每張匯入的圖片由套件內的 `.import` 對應表追溯到原始路徑，必須位於 `assets/`、匯入成貼圖，且不可與草稿同名。Godot 的 Image 匯入器會保留整張原圖，因此列為錯誤。
3. `assets.sparsepck` 的檔案目錄與 ZIP 內容雙向核對路徑、大小與 MD5。
4. 巢狀的 PCK 或 ZIP 會展開檢查。加密或無法讀取的套件一律視為錯誤。

限制：草稿若先轉檔、改名，再以清單中的檔名放進 `assets/art/`，工具無法分辨它與正式素材。這一步仍靠審查。
## 解碼後的記憶體
MEASURED 的部分是 Godot 回報的貼圖資料大小。多數顯示卡會把 RGB8 補成每像素 4 位元組，背景實際可能是 8.0 MiB，屬 ESTIMATED。

|圖片|格式|含 mipmap|
|---|---|---:|
|背景 1672×941|RGB8|6.00 MiB|
|人物 1136×1704|RGBA8|9.85 MiB|
|圖示 96×96|RGBA8|0.05 MiB|

載入方式與人數增加後的估算見 [ART_MEMORY_STRATEGY](ART_MEMORY_STRATEGY.md)。
## 容量目標的評估
2026-12-28 專案擁有者決定背景改為 900 KiB、頭像匯入尺寸改為 512×512，其餘不變。`city_map` 套用後為 1,015 KiB，是已知的 WARNING，不為它放寬門檻。下表是決定前的評估。

目標記在 `tools/art/art_budget.json`。放在 `tools/` 而不是 `data/`，因為 `data/*.json` 會打包進 APK。單檔目標以**匯入後**的大小計算。

|種類|目標|目前|評估|
|---|---:|---:|---|
|一般場景背景|500 KiB|556～1,037 KiB|**偏低**。品質 85 才大致達到，但暗部已有色塊。改為 900 KiB|
|角色立繪|600 KiB|764～1,030 KiB|合理。改用品質 95 後為 228～382 KiB|
|表情局部差分|80 KiB|未交付|合理。模擬圖無損約 52 KiB|
|角色頭像|50 KiB|未交付|NOT VERIFIED。需搭配縮小匯入尺寸|
|劇情 CG|800 KiB|未交付|NOT VERIFIED。與背景同尺寸，建議比照背景|
|UI 圖示|20 KiB|1～9.3 KiB|合理|

APK 的 100 MiB 初期目標還有 47 MiB。角色數量增加後的容量見 [CHARACTER_LAYERING_POC](CHARACTER_LAYERING_POC.md)。
## 重現
```bash
tools/build_android.sh
python3 tools/art/analyze_apk.py build/android/StarProducer-debug.apk --json build/art/package.json
python3 tools/art/audit_assets.py --json build/art/audit.json
python3 tools/art/check_art_budget.py --audit build/art/audit.json --package build/art/package.json
```
