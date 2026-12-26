# 進度
## P1.3E-1 人格與關係系統，2026-12-26，待審查
分支 `claude/p1-3e-relationships`，建立在 P1.3D 之上。分析、計畫、經濟模擬與待確認事項見 [P1.3E-PLAN](docs/P1.3E-PLAN.md)。
### 完成範圍
* 兩位新人的完整人格資料，以及對 30 種做法各自的反應，見 [RELATIONSHIP_SYSTEM](docs/RELATIONSHIP_SYSTEM.md)。程式沒有依名字的分支。
* 六項隱藏關係數值、事件記憶、失望與修復、防止刷分，以及整數計算的合約評價與分成上限。
* 劇情新增七種條件與兩種效果，支援四個選項與玩家自己的台詞。影響關係的選擇以第一次為準。
* 存檔升級到第 3 版。第 1、2 版都能讀取，不必重做試演或重新簽約。
* 兩人各一段新版相遇與再訪的樣章，見 [P1.3E-SAMPLES](docs/P1.3E-SAMPLES.md)。以正式規則檢查過，**還沒有接進遊戲**，等待確認風格。
* 八種分成的經濟模擬，沒有修改任何經濟數值。
### 遊戲內的變化
目前劇情還沒有標示做法，因此玩家看到的內容與 P1.3D 相同，簽約仍為 40%。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、249 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|相同做法、不同人物與不同順序的反應|PASS|`test_relationships.gd`|
|評價公式與全部門檻邊界|PASS|同上，以手算數字固定|
|高、中、低評價與拒絕都走得到，兩人的攻略不通用，對誰都客氣也不划算|PASS|同上|
|中途離開再重來，不能多拿任何效果|PASS|同上，以及 `test_scouting_flow.gd` 的按鈕操作|
|關係數值不出現在任何畫面|PASS|`test_scouting_flow.gd`，只改變數值時各畫面文字完全相同|
|第 1、2、3 版存檔樣本|PASS|`test_save_migration.gd`|
|樣章的 24 條路線、每句台詞都走得到、再訪記得第一次的選擇|PASS|`test_relationships.gd`|
|樣章在大字模式加瀏海下放得下|PASS|`test_screen_layout.gd`|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的 15 個檔案全部抓到，包含權重、門檻、喜好交換、戒心方向、重複刷分與存檔欄位|
|獨立審查|PASS，屬實的問題都已處理|技術、劇情、平衡與規格四個角度，修正後再由新的審查者複查一次|
|劇情風格|待確認|玩家與 ChatGPT|
### 審查後的主要修正
* 中途離開再重來，可以把每條分支的好感都拿一遍。現在會留下記憶的場景重看時，完整重演當時的路線，略過的節點也記在存檔，並以 150 組隨機改寫的劇情驗證。
* 會留下記憶的場景若含有可以反悔的問題，選錯一次就再也無法簽約。驗證器要求這類場景每條路線的結果相同。
* 對誰都說客氣話，九句內就能得到 55%。加入接近頂點的遞減，並讓反應更依個性。
* 小小得罪再道歉反而加分。現在最多補回失去的 80%。
* 樣章依查證結果修改，包含冷淡與親切的台詞接連出現、答非所問、選項與計分不符，以及台灣不自然的用語。
### 限制
* 不建議單獨發布給玩家：目前劇情沒有標示做法，探索不會累積關係，見計畫文件。
### 下一步
確認計畫文件列出的四件事後，開始 P1.3E-2。
## P1.3D 探索自動存檔，2026-12-26，待審查
分支 `claude/p1-3d-explore-autosave`，建立在尚未合併的 P1.3C（`f38274d`）之上。
### 完成範圍
* 新增探索專用的自動存檔槽，與正式自動存檔互不覆蓋。每次遇見、觀察、交談、試演或做出選擇的當下寫入。
* 切到背景、關閉視窗或回標題前，補存還沒寫入的已讀紀錄。
* 簽約並成功寫入正式自動存檔後，才清除屬於這一局的探索存檔。
* 新遊戲分別提醒兩份自動存檔。寫入持續失敗時只提醒一次，不打斷劇情。
* 存讀檔畫面改為五個欄位。存檔格式不變，仍為第 2 版。
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、209 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|探索存檔不影響正式自動存檔與它的備份|PASS|`test_game_service.gd` 比對檔案內容|
|對話途中突然關閉後接續|PASS|`test_scouting_flow.gd`，只留下磁碟上的檔案後重新開啟|
|切到背景與關閉視窗|PASS|同上，以系統通知模擬|
|簽約存檔失敗時保留探索存檔|PASS|注入寫入失敗，再重試|
|程序強制終止|PASS，48 次|`tools/test_save_kill.sh`|
|測試有效性|PASS|`tools/check_mutations.py`，受影響的 7 個檔案全部抓到|
|獨立審查|PASS，7 項問題已修正|刪除後誤報已保存、選擇寫入失敗沒有補存、讀取別局探索時沒有提醒、同一局的探索存檔殘留、換局後不再提醒失敗、一個欄位讀不出來時漏掉另一個的取代提醒、離開時寫入失敗到標題才說明|
|手機切到背景與強制關閉|未驗證|需使用者以 APK 確認|
### 限制
* 兩個自動槽各只有一份，新遊戲會先後取代它們。
### 下一步
等待審查。P1.3E 的分析、計畫與劇情樣章見 [P1.3E-PLAN](docs/P1.3E-PLAN.md)。
## P1.3C 探索、試演與正式簽約，2026-12-26，待審查
分支 `claude/p1-3c-scouting`，由含 P1.3B 的 `main` 建立。
### 完成範圍
* 玩家可以由開始遊戲走到正式簽約：開場、探索、相遇、觀察、交談、試演、比較、簽約、回到工作室、存檔。兩條角色路線都完整。
* 觀察與交談順序不限。可重複拜訪、婉拒後再回來、兩位都試演後再決定。探索不花錢也不過週。
* 逐步揭露：外表、線索、個人資料、主能力，簽約後才全部公開。沒揭露的能力顯示「？」，潛力上限不出現在任何畫面。
* 資料驅動的對話系統，26 個場景、123 個節點，只接受白名單條件與效果。
* 正式簽約由規則層把關，必須先完成試演且只能一次。另一位加入岸線娛樂。成功後自動存檔，失敗時說明原因並可重試。
* 簽約後的工作室顯示藝人、能力、疲勞、資金、週次與對手。兩個地點與兩人的台詞隨身分改變。
* 新增「新人筆記」並排比較兩位新人。
* 存檔升級到第 2 版。第 1 版的五種階段都能讀取，不必重新簽約。
* 移除畫面上的原型標示。每週行程仍標示未開放。

設計見 [SCOUTING_SYSTEM](docs/SCOUTING_SYSTEM.md) 與 [DIALOGUE_SYSTEM](docs/DIALOGUE_SYSTEM.md)。
### 重現指令
```bash
tools/verify.sh
tools/check_mutations.py    # 約數十分鐘，需要 Python 3 與 JDK
tools/capture_all.sh        # 重新產生截圖，需要 Xvfb 與 Pillow
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料與劇情驗證、187 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|兩條完整路線、不同順序、比較、婉拒、返回、略過|PASS|`test_scouting_flow.gd` 以按鈕操作，`test_scouting.gd` 檢查規則|
|未知能力保護|PASS|逐一檢查簽約前各畫面的文字|
|重複試演與重複簽約|PASS|能力、金錢與標記不變，只簽約與存檔一次|
|自動存檔失敗與重試|PASS|注入寫入失敗，再恢復|
|各階段存讀檔|PASS|七個階段存檔、回標題、讀回後完全相同|
|第 1 版存檔升級|PASS|`test_save_migration.gd`，樣本由 P1.3B 的程式寫出|
|所有台詞在大字模式與兩側瀏海下放得下|PASS|`test_screen_layout.gd` 逐句檢查|
|測試有效性|PASS|`tools/check_mutations.py` 改壞 173 處，全部抓到。首次隔離執行時漏掉 6 處：補上 5 處測試，移除 1 處多餘的檢查，並重跑受影響的檔案|
|手機上的完整遊玩|PASS（使用者回報）|使用者於 2026-12-26 以 `f38274d` 的 APK 實機驗證通過|
### 新舊測試對照
P1.3B 的 144 項中，139 項保留。以下 5 項只描述原型行為，由正式流程取代：
|移除|取代|
|---|---|
|`test_plays_from_title_to_contract_for_both_artists`|`test_full_game_from_title_to_signed_studio`，並真正簽約與存檔|
|`test_skipping_dialogue_keeps_the_final_choice`|`test_skipping_reaches_the_same_result` 等 3 項|
|`test_signed_game_cannot_sign_again`|`test_signing_twice_is_impossible`、`test_places_and_people_change_after_signing`|
|`test_restarting_clears_prototype_progress`|`test_starting_over_forgets_the_previous_exploration`|
|`test_story_only_refers_to_existing_content`|`test_world_and_story_only_refer_to_existing_content`|

其他測試改為先完成試演再簽約，斷言不變。存檔欄位的測試加入第 2 版的欄位。
### 畫面
`docs/images/p1-3c/`，由遊戲實際渲染：[探索與揭露](docs/images/p1-3c/overview-scouting.jpg)、[試演與簽約](docs/images/p1-3c/overview-signing.jpg)、[20:9](docs/images/p1-3c/overview-2400x1080.jpg)。單張在 `1280x720/` 與 `2400x1080/`。
### 工具修正
變異檢查平行執行時共用同一個 `user://`，測試會互相刪除存檔，可能把干擾誤判成抓到改動。現在各自使用獨立目錄。先前階段的結果可能因此偏樂觀，這次已連同舊項目全部重跑。
### 限制
* 探索途中不會自動存檔，由 P1.3D 補上。
* 十張表情尚未交付，劇情已指定表情，畫面一律顯示原圖的神情。
* 簽約成功劇情只播放一次。播放途中關閉遊戲，重開後不會補播，簽約不受影響。
* 沒有聲音，試演以文字演出。
### 下一步
等待獨立審查。之後的順序見 [BACKLOG.md](BACKLOG.md)。
## P1.3B 第一輪正式美術整合，2026-12-26，審查通過，已合併
分支 `claude/p1-3b-art-integration`，PR #6，合併提交 `d1b8e5b`。
### 完成範圍
* 使用者核准的七張原圖全部進入遊戲：五張場景、江沐禾與許知遠的全身立繪。原圖保存在 `art_sources/p13b/`，校驗碼由測試檢查。
* 背景逐像素保留，依螢幕比例只裁上下，不拉伸。人物清理 Alpha 並平移到規格畫布，不縮放。
* 地圖圖釘、站位、人物大小、半身構圖與裁切焦點，全部依正式圖重新校準。
* 腳下改為淡出的影子。直接壓在場景上的亮色文字加上描邊，地圖上緣加深。
* 移除不再使用的占位背景、人物、表情與頭像。「占位美術」字樣改為「畫面原型」。
* 存檔票根的頭像在正式頭像交付前，由全身立繪裁出臉部。
### 素材處理
|素材|原圖|遊戲使用|打包後|
|---|---|---|---|
|標題、經紀公司、城市地圖、河岸廣場、小劇場|1672×941 PNG|1672×941 無損 WebP，像素相同|569～1062 KB，品質 0.95，PSNR 34.6～41.9 dB|
|江沐禾、許知遠|1024×1536 PNG，含 Alpha|1136×1704 無損 WebP，原生像素|1054、782 KB，無損|

不放大到 2048×3072 或 3200×1440 的理由見 [ART_DIRECTION](docs/ART_DIRECTION.md)。
### 重現指令
```bash
tools/verify.sh
python3 tools/art/build_official_art.py   # 由原圖重新產生素材，需要 Pillow 與 numpy
tools/capture_all.sh                      # 重新產生截圖，需要 Xvfb 與 Pillow
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、144 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`|
|原圖未改動，背景逐像素相同，人物可見像素相同|PASS|`test_art_assets.gd`|
|日後交付表情的流程|PASS|在獨立副本照文件加入試驗表情，測試通過。直接放入未處理的原圖會被擋下。試驗圖沒有提交|
|去背、頭頂、腳底與臉部定位|PASS|`test_art_assets.gd`，並在白、黑、灰、深藍、酒紅與兩個場景上實際檢查|
|五種解析度、大字模式、兩側瀏海|PASS|`test_screen_layout.gd`，新增頭頂與雙腳檢查|
|換場沒有白閃或空白|PASS|逐格檢查三次換場的畫面亮度|
|離開畫面後釋放大型圖片|PASS|`test_screen_flow.gd`，每個畫面只保留自己的背景與人物|
|原圖不打包|PASS|列出 APK 內容，沒有 `art_sources` 與已移除的占位圖|
|Debug APK|PASS（雲端本機）|55.15 MB，P1.3A 為 53.29 MB，增加 1.86 MB|
|測試有效性|PASS|`tools/check_mutations.py` 新增 5 處改動，全部抓到|
|實機操作與畫面|PASS（使用者回報）|使用者於 2026-12-26 以 `9026e1e` 的 APK 實機驗證通過，沒有量測數據|
### 貼圖記憶體
`tools/measure_art.gd` 在雲端以 1600×720 軟體繪圖量測，含字型，供前後比較，不代表手機。
|畫面|P1.3A|P1.3B|
|---|---|---|
|標題|36.7 MB|21.8 MB|
|城市地圖|37.2 MB|22.5 MB|
|河岸廣場與江沐禾|101.4 MB|32.5 MB|
|資料卡|104.8 MB|38.3 MB|
|存檔（兩張頭像取自全身立繪）|51.7 MB|48.5 MB|

換頁時間多在 80～135 毫秒，與 P1.3A 相同或更短，發生在幕遮住畫面時。
### 畫面
`docs/images/p1-3b/`，由遊戲實際渲染：`1280x720/`、`2400x1080/`、`3088x1440/` 各 13 個主要畫面。
* 總覽：[16:9](docs/images/p1-3b/overview-1280x720.jpg)、[20:9](docs/images/p1-3b/overview-2400x1080.jpg)、[S23 Ultra](docs/images/p1-3b/overview-3088x1440.jpg)
* 檢查：[前後比較](docs/images/p1-3b/before-after.jpg)、[去背](docs/images/p1-3b/cutout-check.jpg)、[臉部與細節](docs/images/p1-3b/character-details.jpg)、[地標定位](docs/images/p1-3b/landmarks.jpg)
### 限制
* 十張表情與兩張頭像尚未交付。對話中的表情指定不變，畫面一律顯示原圖的神情。
* S23 Ultra 上背景放大約 1.85 倍、半身約 1.9 倍，近看比原生解析度柔和。
* 20:9 看不到圖片上下約 20%：地圖上緣的演唱會場館被裁掉，其餘重點都保留。
* 打包後的背景為有損壓縮，肉眼難以分辨。
## P1.3A UI 架構、美術規格與畫面原型，2026-12-26，審查通過，已合併
分支 `claude/p1-3a-ui-prototype`，PR #5，合併提交 `d891571`。
### 完成範圍
* 設計系統：顏色、字級、按鈕樣式與共用元件，主題由規格產生。
* 十個可互動畫面，由標題操作到簽約確認。換場效果、彈窗與 Android 返回鍵共用同一套處理。
* 存檔、讀檔與刪除畫面，使用 P1.2 的 `GameService`。新遊戲會取代自動存檔時先告知玩家。
* 美術載入：正式素材、占位圖、程式繪製三層備援。放入正式素材不需要改程式。
* 37 項美術需求清單，表情可獨立更換，服裝可擴充。
* 原創占位圖，不是正式美術定案。

設計見 [UI_DESIGN](docs/UI_DESIGN.md)、[SCREEN_FLOW](docs/SCREEN_FLOW.md)、[ART_DIRECTION](docs/ART_DIRECTION.md) 與 [ASSET_MANIFEST](docs/ASSET_MANIFEST.md)。
### 審查後的修正
* ISSUE-003：恢復的存檔原本一律標示為備份，並說明「可能比你記得的早」。但中斷的存檔通常是最新進度。現在票根與確認視窗依實際來源顯示「從備份恢復」或「中斷存檔恢復」。
* 換場期間完全不接受鍵盤與手把。原本連按確認鍵會操作到幕後的新畫面，可能跳過劇情或覆蓋存檔。
### 原型範圍
開場、地點、對話與人物介紹使用原型文字。簽約只有畫面，不呼叫簽約指令，也不存檔。每個畫面上方都標示「畫面原型・占位美術」，P1.3B 起改為「畫面原型」。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/capture_all.sh       # 重新產生截圖，需要 Xvfb
tools/check_mutations.py   # 需要 Python 3 與 JDK
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、137 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`。P1.2 以前的 92 項全部保留，只把標題畫面測試改用獨立的存檔目錄|
|由標題操作到簽約確認，兩位新人|PASS|`test_screen_flow.gd`，並確認遊戲狀態與存檔檔案都沒有改變|
|五種解析度、大字模式、兩側瀏海|PASS|`test_screen_layout.gd`，18 個畫面狀態，檢查觸控大小、重疊、截斷、臉部與背景比例|
|沒有任何圖片，或只交付部分正式圖|PASS|`test_screen_flow.gd`、`test_art_assets.gd`|
|只用鍵盤或手把操作、連按確認鍵|PASS|`test_screen_flow.gd`|
|恢復來源的票根、確認、取消與讀取|PASS|`test_saves_screen.gd`，使用真實的損壞與中斷檔案配置|
|匯出後的檔案能開啟所有畫面|PASS|雲端匯出後逐一開啟，37 項素材都能載入|
|Debug APK 建置、固定金鑰簽章、無網路權限|PASS（雲端本機）|53 MB，使用 Ubuntu 的 apksigner|
|測試有效性|PASS|`tools/check_mutations.py` 新增 30 處 UI 改動，全部抓到|
|實機的觸控、返回鍵、瀏海、螢幕翻轉、流暢度、飛航模式、存讀檔、背景恢復、覆蓋安裝|PASS（使用者回報）|使用者於 2026-12-26 以 P1.3A 的 APK（`5993992`）實機確認全部正常，沒有量測數據|
|由 `5993992` 更新到 `1b11890`，覆蓋安裝與存檔保留|PASS（使用者回報）|使用者於 2026-12-26 實機確認|
|恢復來源提示與換場期間的按鍵攔截在實機的表現|未驗證|難以在手機上觸發，由自動測試涵蓋|
### 畫面
`docs/images/p1-3a/`，全部由遊戲實際渲染，使用軟體繪圖。
* [16:9 總覽](docs/images/p1-3a/overview-16x9.png)、[20:9 總覽](docs/images/p1-3a/overview-20x9.png)
* `16x9/`、`20x9/` 為每個畫面的單張截圖，`s23-ultra-large-text/` 為 3088×1440、大字模式與模擬前鏡頭。
### 限制
* 人物資料直接顯示能力，尚未做試演揭露的流程。
* 沒有聲音，也沒有人物動態。
* 截圖使用軟體繪圖，顏色與手機可能略有差異。
## P1.2 存檔、讀檔與自動備份，2026-12-26，審查通過，已合併
分支 `claude/p1-2-save-system`，PR #4，合併提交 `0c9d54a`。
### 完成範圍
* 三個手動槽、一個自動槽，各保留一份備份。版本化 JSON，含校驗碼。
* 安全替換：寫入暫存檔、重讀驗證、不覆蓋任何既有檔案的改名順序，失敗時還原。
* 讀檔：由帳本逐筆核對現金、能力、疲勞與負債週數，全部正確才替換目前遊戲。正式檔損壞時改用備份並明確回報，只是暫時讀不到時不退回舊進度。
* 較新格式、內容版本不同與無法升級的存檔，不覆寫也不改用舊進度。
* 版本遷移架構，目前只有第 1 版，沒有正式的舊版。
* 簽約、結算、關閉週報與結束後自動存檔。
* `GameService` 提供畫面需要的完整介面，本階段不含存讀檔畫面。

設計見 [SAVE_SYSTEM](docs/SAVE_SYSTEM.md) 與 [SAVE_FORMAT](docs/SAVE_FORMAT.md)。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/test_save_kill.sh
tools/check_mutations.py   # 需要 Python 3 與 JDK
.toolchain/godot-4.7.2-stable/godot --headless --path . --script res://tools/bench_saves.gd
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、92 項測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`，P1.1 的 56 項全部保留|
|Windows 上執行同一組測試|PASS（headless）|CI 的 `windows` 工作，Windows Server 2025|
|四週連續遊玩與每步重新啟動讀檔，結果一致|PASS|`test_game_service.gd`，兩條路線|
|13 種檔案配置，每一步各失敗或中斷一次|PASS|`test_save_store.gd`|
|程序強制終止 48 次，已確認的進度都在|PASS（僅 Linux）|`tools/test_save_kill.sh`|
|磁碟空間不足時保留原存檔與備份|PASS（僅 Linux）|以 400 KB 的暫存磁碟手動測試|
|測試有效性|PASS|`tools/check_mutations.py` 改壞 88 處，全部抓到|
|Android 實機的存讀檔與背景恢復|PASS（使用者回報）|P1.3A 時實機確認|
|斷電後的恢復|未驗證|無法在雲端重現|
### 長期存檔
雲端 Linux 主機的中位數，不是手機數據。每週六份打工、兩堂課。
|週數|檔案大小|存檔|讀檔|內容一致|
|---|---|---|---|---|
|4|19 KB|4.4 ms|2.6 ms|是|
|52|254 KB|51.8 ms|31.7 ms|是|
|520|2561 KB|569.9 ms|363.6 ms|是|
|1560|7716 KB|1751.1 ms|1089.1 ms|是|
### 畫面
沒有新增畫面。標題的讀檔按鈕仍停用，P1.3 接上。
### 限制
* 斷電時最近一次存檔可能遺失，會改用備份。Godot 沒有強制寫入儲存裝置的函式，因此不保證斷電安全。
* 存檔在主執行緒執行，多年存檔在手機上可能明顯停頓。
* 只有一個自動槽，新遊戲會取代前一局的自動存檔。
## P1.1 遊戲核心、養成公式、時間系統，2026-12-26，審查通過，已合併
分支 `claude/admiring-euler-k3xkfc`，PR #3，合併提交 `943da28`。
### 完成範圍
* `GameSession` 指令：新遊戲、簽約、排程、預覽、執行、週報、前進下一週。拒絕錯誤階段、重複提交、舊週計畫與超額打工。
* 週結算：分帳、課程、疲勞、強制休息、能力上限、租金、救援期與破產，每筆附來源、金額、前後值與原因。
* 首月規則數值移入 `data/opening.json`，含排練加分、合演加分與事件觸發條件。
* 驗證器新增規則、事件與效果白名單檢查。休息必須免費、不受限制且能恢復疲勞。
* Android 建置可使用固定測試金鑰，替換前先驗證金鑰可用。
* 週報內容為副本，修改週報不影響帳本。帳本依週分頁。
### 首次審查後的修正
* ISSUE-001：週報直接引用帳本紀錄，改動週報會改到正式帳本。改為提供副本。
* ISSUE-002：只要 Base64 能解碼就覆蓋既有金鑰。改為全部檢查通過才替換。
* 第 4 週首次負債與四種休息的處理寫入正式規格並補上測試，原本的程式已符合。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/check_mutations.py   # 需要 Python 3 與 JDK
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|啟動、資料驗證、56 項規則與介面測試、18 項金鑰測試|PASS|雲端 `tools/verify.sh`，GitHub CI 結果見 PR 的檢查|
|兩條路線四週，每週淨增 1000，主能力 +24|PASS|`test_week_rules.gd`|
|全休息 28000、每週六份打工 76000|PASS|同上|
|疲勞 49/50/79/80、能力封頂、缺錢、負債與救援|PASS|同上|
|重複提交、舊週計畫、預覽不改狀態|PASS|`test_game_session.gd`|
|規則測試有效性|PASS|`tools/check_mutations.py` 故意改壞 36 處，全部抓到，含首次審查的 17 處|
|修改週報或預覽不影響帳本|PASS|`test_game_session.gd`，修正前失敗|
|無效金鑰不破壞既有金鑰|PASS|`tools/test_debug_keystore.sh`，修正前有 8 種無效金鑰會覆蓋既有金鑰，無效 Base64 會留下暫存檔|
|1560 週歷史下預覽一週|約 0.5 ms，修正前 5.2 ms|雲端 headless 中位數，非手機數據|
|固定金鑰的兩次 APK 建置憑證相同|PASS（雲端本機）|以 Ubuntu 的 apksigner 驗證，未設定時憑證不同|
|Actions 使用固定金鑰、實機覆蓋安裝|PASS|P1.3A 時由 [Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51901832096) 以固定金鑰建置，覆蓋安裝由使用者實機確認|
### 畫面
沒有新增畫面。標題的「開始遊戲」仍顯示開發中，介面從 P1.3 開始接上。
### 限制
* 徵選與合演的資料已就緒，但尚未執行，因此還不能驗證 398 分、446 分與 100000 元的完整樣例。目前驗證到不含徵選的 64000 元。
* 固定金鑰需先由專案擁有者設定 GitHub Secret，步驟見 [BUILD](docs/BUILD.md)。
## P0 雲端開發基礎，2026-12-25，審查通過，已合併
分支 `claude/project-thread-5etnha`，PR #2，合併提交 `8197359`。
### 完成範圍
* Godot 4.7.2 標準版專案，Compatibility Renderer，1280×720 橫向，離線繁中字型。
* 原創標題畫面：版本、開始遊戲（顯示開發中）、停用的讀檔、設定、離開。返回鍵先關面板。
* `data/opening.json` 驗證器，檢查型別、範圍、唯一 ID、外鍵與未知欄位。
* 可存檔的固定種子亂數、無畫面測試入口、CI 與兩個手動建置流程。
### 重現指令
```bash
tools/install_godot.sh
tools/verify.sh
tools/build_windows.sh
ANDROID_HOME=<SDK 路徑> tools/build_android.sh
```
### 驗收結果
|項目|狀態|證據|
|---|---|---|
|headless 啟動|PASS|雲端與 [CI](https://github.com/alexliu0914/StarProducer/actions/runs/51819182904)|
|資料驗證，錯誤資料回傳非零|PASS|同上|
|固定種子與介面測試，23 項|PASS|同上|
|測試失敗時回傳非零|PASS|同上，以刻意失敗的樣本確認|
|16:9 與 20:9 畫面|PASS（桌面繪圖）|`docs/images/`，按鈕邊界另有自動測試|
|Windows 測試版建置|PASS|[Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51819182962)|
|Windows 啟動|PASS（僅 headless）|同上，Windows Server 2025 主機|
|Debug APK 建置、簽章、無網路權限|PASS|[Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51819183070)|
|手動觸發建置|PASS|P1.3A 時以 workflow_dispatch 完成，見 [Actions](https://github.com/alexliu0914/StarProducer/actions/runs/51901832096)|
|Windows 實機畫面、全螢幕|未驗證|沒有 Windows 桌面環境|
|Android 實機啟動、觸控、返回鍵、安全區、飛航模式|PASS（使用者回報）|P1.3A 時實機確認|
### 畫面
`docs/images/` 內有標題、開發中提示、設定與大字模式。以 Xvfb 軟體繪圖擷取，非手機截圖。
### 限制
* 雲端容器連不到 `dl.google.com`，本機 APK 以 Ubuntu 的 apksigner 驗證過腳本。官方 build-tools 36.1.0 的結果來自 Actions。
* 首月規則、存檔與探索流程都屬 P1，目前沒有可玩內容。
