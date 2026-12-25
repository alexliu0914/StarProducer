請用繁體中文工作。先讀 CLAUDE.md、README.md、docs、data 和 prompts/START.md，後者只供了解後續需求。這次只做 P0，不做 P1。先查 git status 與分支，保留既有變更，在獨立開發分支工作。允許 commit 並 push 開發分支，不改 main、不合併、不發布。

1. 盤點雲端 CPU、RAM、磁碟、作業系統、網路限制、Git、Godot、Java、Android SDK。選用並固定實測的 Godot 4.x 穩定標準版，型別化 GDScript，Compatibility Renderer，1280×720 橫向，繁中離線字型。遊戲邏輯與介面分離，JSON 驅動。
2. 建立能啟動的原創標題畫面、版本、開始遊戲入口（顯示開發中）、停用讀檔、設定及離開。完全離線。
3. 建立 headless 啟動、資料驗證與固定種子測試，失敗回傳非零。建立 GitHub Actions 的 ci.yml 自動測試，build-android.yml 和 build-windows.yml 手動建置 Debug APK 和 Windows 測試版並保存 Artifacts。固定工具版本、快取、最小權限，不提交私鑰。
4. 建立或更新 CLAUDE.md、PROGRESS.md、BACKLOG.md 及 docs/ 下的 DEVELOPMENT.md、CLOUD_ENVIRONMENT.md、TESTING.md、BUILD.md。
5. 實跑可執行的驗證。缺少工具時完成其餘工作，可用 Actions 補驗。回報環境、版本、目錄、指令、實測結果、建置狀態、阻礙、風險、commit SHA 與 P1 建議。未驗證不得標 PASS。完成後停下待審查。
