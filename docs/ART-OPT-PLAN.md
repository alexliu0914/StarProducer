# ART-OPT-002 到 004 計畫與進度
2026-12-29。[PR #18](https://github.com/alexliu0914/StarProducer/pull/18) 已合併，六項問題與後續三項決策都已由專案擁有者決定。各項使用獨立的 PR。2026-12-30 第一批三張正式表情圖全部 REJECT。2026-12-31 四位藝人各有一張正式核准。

標示：MEASURED 為實際量得，ESTIMATED 為估算，NOT VERIFIED 為尚未驗證。
## 已核准的決策
|項目|決定|
|---|---|
|壓縮|人物 Lossy 0.95，周以辰為 0.98，背景維持 0.95，編碼器最高強度（方案 G1），原始檔維持無損，禁止二次有損，字型暫緩|
|表情|方案 B：基礎立繪加局部臉部覆蓋圖，優先無損|
|頭部|正式立繪固定頭部位置、髮型輪廓、肩膀、身體、服裝與道具。低頭的設計稿保留作為情緒參考與特殊劇情 CG|
|正式表情|九種：`neutral`、`smile`、`happy`、`confident`、`determined`、`tired`、`disappointed`、`troubled`、`surprised`，互不替代|
|無損強度|由 100 改為 99 已核准。PR #20 維持 100，加入第一批正式覆蓋圖時另開變更|
|`neutral` 覆蓋圖|每套服裝都使用。每套規劃九張，包含 `neutral`。一張都沒有時顯示原始立繪|
|設計稿|四位的九種表情都已核准。不等於正式覆蓋圖已交付|
|方向|唐心妍與周以辰的正式立繪朝畫面左側，核准的朝右設計稿保留|
|基礎立繪|一律為 `neutral`，周以辰也不微笑。缺少表情時顯示 `neutral`|
|容量|背景 900 KiB、立繪 600 KiB、覆蓋圖 80 KiB、頭像匯入 512×512。`city_map` 的 WARNING 保留|
|人物高度|基礎立繪目標 1,510 像素，合格 1,500～1,525，全部藝人相同，不登記例外。遊戲中的身高差異另外處理|
|唐心妍 V2|外觀核准保留，技術驗收待修正，不作為正式基礎立繪，不修改或覆蓋。V4 取代，見下方|
|個別品質|臉部未達 40 dB 的藝人，採用符合門檻的最低可用品質，保留 600 KiB 的目標|
|覆蓋方案|全部藝人統一使用顏色延伸到輪廓的做法，2026-12-30 核准，見 [EDGE_OVERLAY](EDGE_OVERLAY.md)|
|壓縮雜訊|逐藝人、尺寸、色版、位置與品質記錄在 `noise_baseline.json`。新增或變大就失敗，驗收不會自動更新，沒有共用的容許值|
|五官殘影|與正確的重組畫面相差超過 12 階的像素一律為 0，自動對齊後相同，所有藝人相同|
|參考稿|表情設計稿與五階段造型只供設計，不裁切、不直接套用|
|實機|PENDING DEVICE VALIDATION|
|首發範圍|2026-12-31：每位 `default`、`growth3`、`growth5` 三套，共 12 張立繪、96 張額外表情、108 張覆蓋圖。`growth2`、`growth4` 延後到未來 Patch，設計稿全部保留，見 [LAUNCH_SCOPE](LAUNCH_SCOPE.md)。跨服裝共用表情只有研究計畫，見 [EXPRESSION_SHARING_PLAN](EXPRESSION_SHARING_PLAN.md)|
## 進度
|項目|內容|狀態|
|---|---|---|
|002|正式壓縮設定、設定檢查、前後 APK|PR #20，已合併|
|003|覆蓋圖工具、顯示原型與驗收方式|PR #21，已合併|
|004 規格與研究|[交付規格](CHARACTER_DELIVERY.md)、[自動對齊](EXPRESSION_ALIGNMENT.md)|PR #23，已合併|
|004B|整批驗收工具，串接 003 的檢查與自動對齊|PR #31，已合併，見 [DELIVERY_ACCEPTANCE](DELIVERY_ACCEPTANCE.md)|
|005|側臉覆蓋圖原型：顏色延伸到人物輪廓|PR #34，已合併，見 [EDGE_OVERLAY](EDGE_OVERLAY.md)|
|006|正式工具導入新的覆蓋方案、零殘影、試作登記、個別品質與異常基準|PR #38，已合併，見 [ART-OPT-006 紀錄](progress/ART-OPT-006.md)|
|真實素材|第一次驗收，三張|全部 REJECT，見 [p14a 紀錄](progress/ART-REAL-P14A.md)|
|007A|五個必填的五官審核欄位|PR #41，已合併，見 [ART-OPT-007A 紀錄](progress/ART-OPT-007A.md)|
|真實素材|周以辰 `smile` V2|核准，見 [p14b 紀錄](progress/ART-REAL-P14B.md)|
|真實素材|江沐禾 `surprised` V3|核准，見 [p14c 紀錄](progress/ART-REAL-P14C.md)|
|真實素材|唐心妍 `troubled` V4|核准，見 [p14f 紀錄](progress/ART-REAL-P14F.md)|
|真實素材|許知遠 `determined` V1|核准，見 [p14g 紀錄](progress/ART-REAL-P14G.md)|
|008A|四位藝人的表情展示原型|PR #50，已合併，見 [紀錄](progress/ART-OPT-008A.md)|
|009|跨造型共用表情的研究|PR #52，已合併，見 [研究](ART-OPT-009-STUDY.md)|
|真實素材|江沐禾 `happy`、`confident`、`disappointed`、`tired`，都是 V2|自動 PASS，**人工 PENDING**，見 [p14j 紀錄](progress/ART-REAL-P14J.md)|
|007B|局部五官合成工具|暫不啟動，見 [計畫](ART-OPT-007-PLAN.md)|
|正式整合|修改 `CharacterView`、`ArtLibrary` 與美術清單|未核准|
## 九種表情的相容性
### 現況
* 劇本節點都有 `expression`，只接受五種。`Story.EXPRESSIONS` 是唯一的定義，`StoryValidator` 拒絕其他值。
* **存檔不保存表情**，只保存劇情節點的 ID。增加表情不影響存檔，不必提高存檔版本。
* 遊戲中還沒有任何表情圖。`ArtLibrary.figure()` 依序使用指定表情、`neutral`、全身圖。人物資料頁固定要求 `smile`。

|ID|名稱|劇本使用|設計稿|對應|沒有圖時|
|---|---|---:|---|---|---|
|`neutral`|普通|1,237|已核准|相同|基礎立繪|
|`happy`|開心|0|已核准|新增|`neutral`|
|`confident`|自信|0|已核准|新增，不等同 `determined`|`neutral`|
|`tired`|疲憊|0|已核准，低頭|新增|`neutral`|
|`disappointed`|失落|0|已核准，部分低頭|新增，不等同 `troubled`|`neutral`|
|`surprised`|驚訝|69|已核准|相同|`neutral`|
|`troubled`|為難|49|已核准|相同|`neutral`|
|`determined`|堅定|61|已核准|相同|`neutral`|
|`smile`|微笑（既有）|222|已核准|保留既有 ID|`neutral`|
### 做法
* 只增加合法值，不改名、不刪除，也不批次改寫劇本。既有劇本與存檔不需要任何轉換。
* 回退規則寫在資料表，不寫在程式裡。目前每一種都直接回到 `neutral`，等於現在的行為，玩家看到的畫面不變。日後要設定替代關係時只改資料。
* 需要同步的位置：`Story.EXPRESSIONS`、`tools/build_story_script.py` 的中文名稱、`docs/DIALOGUE_SYSTEM.md`、美術清單。劇本真的用到新表情時才改第一項，避免與 P1.3G-1 同時修改 `story.gd`。
## 接下來的工作
### ART-OPT-004B 整批驗收工具
已實作 `tools/art/accept_delivery.py` 與 `tools/art/assess_base.py`，用法見 [DELIVERY_ACCEPTANCE](DELIVERY_ACCEPTANCE.md)。
### 無損強度改為 99
加入第一批正式覆蓋圖時另開變更，同步 `project.godot`、`art_budget.json`、檢查工具、測試與技術文件。要驗證的項目見 ART-OPT-003 的 EXPRESSION_OVERLAY「已決定」。
### 基礎立繪的待辦
唐心妍 V4 與周以辰 V1 已於 2026-12-29 正式核准，見 [BASE_ASSESSMENT](BASE_ASSESSMENT.md)。

1. 周以辰的臉部遮罩可以進入表情試作，眼鏡與瀏海必須保持原樣。
2. 唐心妍的臉部遮罩核准進入試作。第一張 `troubled` 已於 2026-12-31 核准，其餘七種由專案擁有者指定後才開始。
3. 兩位登記到美術清單與遊戲需要另外核准。周以辰 V1 在品質 95 的臉部為 39.28 dB，未達 40 dB，登記時使用品質 0.98（已核准），並把兩位加進立繪壓縮的遊戲測試。
### 正式整合
需要另外核准，內容如下：
* `CharacterView` 以著色器一次畫完立繪與覆蓋圖。換場時遊戲會淡化人物，分兩次畫會使臉變濃。
* `CharacterView.looks_like()` 目前只比較貼圖。改用共用的立繪後，不同表情會被當成相同，必須一併比較覆蓋圖並補上測試。
* `build_official_art.py` 支援批次、服裝與表情，`ART_DIRECTION` 的檔名說明一併更新。
* 遊戲中的身高差異在顯示時處理，資料另外設計，不由立繪的大小表現。
* 唐心妍與周以辰只先登記美術。**加入可簽約的人物會改變存檔必要的名冊，必須提高存檔版本**，在 P1.6 之後的首發階段進行。
## 容量推估
ESTIMATED。立繪 305 KiB，每張覆蓋圖 65 KiB（MEASURED 的模擬圖平均），每套服裝九張，不共用。

|規模|張數，立繪與覆蓋圖|容量|
|---|---:|---:|
|**首發，4 位 × 3 套**|12 與 108|**10.4 MiB**|
|五階段全部交付，4 位 × 5 套，未來 Patch|20 與 180|17 MiB|
|30 位 × 5 套，長期構想|150 與 1,350|130 MiB|
## 尚未驗證
* p14a 已證實整張重畫會退件。局部合成有四張合格，每種做法只有一個例子。眉毛整條上揚、露齒大笑與其他服裝：NOT VERIFIED。
* 不同服裝共用表情、手機畫面與效能。
