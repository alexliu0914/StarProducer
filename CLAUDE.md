# 星途製作人開發約定
使用繁體中文溝通，程式識別字用英文。每次先讀 PROGRESS.md、docs/P1-DELIVERY-PLAN.md 與 git status，再讀與這次工作有關的規格，保留既有修改。PROGRESS.md 索引中列為工具產生的大型文件與 docs/progress/ 的歷史紀錄不必每次閱讀。若無版本庫可在此專案初始化本機 Git。未獲指示不推送、不發布、不改全機設定。
Godot 4.x 標準版、型別化 GDScript、橫向 Android 優先，Windows 可玩。記錄實測引擎小版本。禁止執行期網路、廣告、分析、登入、遠端字型與 AI 服務。僅用原創或授權素材，記錄來源。未有美術時以自製剪影和字卡完成操作流程。
先寫可重現的規則測試，再做介面。禁止 UI 自行算錢或抽籤。規則變更同步更新文件、範例與測試。內容用資料表，避免按角色名字寫分支。每階段都要可啟動。驗收缺項標示未驗證，不可降低門檻換取通過。
每次更新 PROGRESS.md，列完成範圍、重現指令、測試結果、畫面位置、限制與下一步。PROGRESS.md 只保留目前狀態與最近一次更新，控制在 150 行以內，較早的紀錄原樣移到 docs/progress/。忽略 .godot/、匯出成品、簽章、金鑰和個人存檔。規格有歧義時記錄可逆假設，重大玩法改動另提案。
## 執行與驗證
實測引擎為 Godot 4.7.2.stable.official.ed1daf0bf，版本固定在 tools/versions.env。改動後執行 tools/verify.sh，全部通過才可提交。建置用 tools/build_android.sh 與 tools/build_windows.sh。細節見 docs/DEVELOPMENT.md、docs/TESTING.md、docs/BUILD.md。
規則放 src/domain，讀寫與驗證放 src/services，畫面放 src/ui 與 scenes。亂數一律使用 SeededRng。
