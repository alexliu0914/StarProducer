# StarProducer

## 星途製作人 ｜ Claude Code Cloud
首次雲端開發請貼上 [P0 啟動指令](prompts/CLOUD-P0.md)。只做 P0，驗收後再使用 START.md 開發首月玩法。

目前進度見 [PROGRESS.md](PROGRESS.md)，待辦見 [BACKLOG.md](BACKLOG.md)。
```bash
tools/install_godot.sh   # 安裝固定版本的 Godot 到專案內
tools/verify.sh          # 啟動、資料與測試驗證
```
開發、測試、建置與雲端環境分別見 [DEVELOPMENT](docs/DEVELOPMENT.md)、[TESTING](docs/TESTING.md)、[BUILD](docs/BUILD.md)、[CLOUD_ENVIRONMENT](docs/CLOUD_ENVIRONMENT.md)。以下為原始本機交接說明。

## 星途製作人 ｜ 企劃與開發交接 v0.1
將整個 StarProducer 資料夾解壓到 Windows 本機，以 Claude Code 開啟含 CLAUDE.md 的根目錄，貼上 prompts/START.md 全文。這是新專案規格與驗算資料，遊戲由 Claude 實作。無須先建立遠端倉庫。
閱讀順序為 CLAUDE.md → docs/01-GDD.md → docs/02-Rules.md → docs/03-Architecture.md → docs/04-Roadmap.md。data/opening.json 是首輪規格的機器可讀範例。後續交接用 prompts/REVIEW.md。
