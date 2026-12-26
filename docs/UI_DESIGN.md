# UI 設計
畫面流程見 [SCREEN_FLOW](SCREEN_FLOW.md)，美術規格見 [ART_DIRECTION](ART_DIRECTION.md)。
## 原則
* **場景優先**：背景與人物滿版，介面貼著邊緣。文字直接壓在淡出的暗角上，不另外加底框。
* **一個畫面一個主要動作**：琥珀色按鈕只有一顆，放在右下角拇指容易按到的位置。
* **紙張只用在真的是紙的東西**：彈窗、合約與存檔票根使用暖白紙張，其他畫面不用卡片。
* **資料用讀的，不用表格**：人物資料以姓名、一句話與兩條音量表呈現。
## 視覺元素
|元素|來自|用途|
|---|---|---|
|斜切外形|舞台光束|所有可按的元件、換場的幕|
|月台燈箱|捷運站名牌|目前所在地點、地圖標記名稱|
|票根|演出門票|存檔槽、合約|
|音量表斜格|錄音室|能力值|
## 顏色
數值定義在 `src/ui/design/ui_tokens.gd`。
|名稱|色碼|用途|
|---|---|---|
|墨藍 INK、NIGHT、DUSK|`#10162a`、`#1b2449`、`#3a4684`|底色、暗角、按鈕底|
|暖白 PAPER|`#f6f0e4`|文字、紙張、燈箱|
|琥珀 AMBER|`#f2a93b`|主要動作、選取、資源圖示|
|湖水綠 TEAL|`#4fb7b3`|河岸廣場與江沐禾|
|珊瑚 CORAL|`#ff7d5c`|小劇場與許知遠|
|警告 DANGER|`#d8432f`|刪除、原型印章|
|成功 SUCCESS|`#6cc98f`|預留給週報與徵選結果|
## 字體
|用途|字型|字級|
|---|---|---|
|遊戲名稱|思源宋體 Black|112|
|人名、標題|思源宋體 Black|68、38|
|按鈕、強調|思源黑體 Bold|28～36|
|內文|思源黑體 Regular|26，對話 31|
|說明|思源黑體 Regular|22|

字級以 720 高的畫布計。大字模式整體放大 1.15 倍。
## 主題
`assets/theme.tres` 由 `tools/build_theme.gd` 依 `UiTokens` 產生，不直接修改。測試會檢查兩者一致。
|按鈕樣式|用途|
|---|---|
|`PrimaryButton`|主要動作|
|`Button`|次要動作，半透明加細框。切換按鈕按下後為選取狀態|
|`ChoiceButton`|對話選項與地點行動，左側琥珀色邊|
|`PanelButton`|紙張上的次要動作|
|`DangerButton`|刪除等無法復原的動作|
|`DockButton`、`IconButton`|底部功能與上方圖示|
|`BareButton`|自行繪製外觀，或整個畫面都可點|

每種樣式都有一般、按下、停用與焦點狀態。程式指定的焦點不顯示外框，使用鍵盤或手把移動後才顯示。
## 元件
|元件|內容|
|---|---|
|`SafeFrame`|避開瀏海與圓角的內容框。背景放在框外|
|`TopBar`|返回、地點、週次、資金、設定|
|`ModalHost`|提示、確認與設定視窗。一次只開一個|
|`PlaceSign`、`MapPin`|月台燈箱與地圖標記|
|`StatMeter`|能力值|
|`SaveTicket`、`ContractPaper`|票根與合約，共用 `Ticket` 的外形|
|`Scrim`|由一側淡出的暗角|
|`Curtain`|換場效果|
|`ArtView`、`CharacterView`、`PortraitView`、`IconView`|背景、立繪、頭像、圖示|
## 新增畫面
1. 建立繼承 `GameScreen` 的腳本，在 `_setup` 填入內容。場景必須有名為 `%SafeArea` 的 `SafeFrame`。
2. 在 `Routes` 登記，以 `go_to`、`restart_at` 換頁。
3. 加到 `tests/support/screen_gallery.gd`。

`context` 提供設定、美術、內容資料、`GameService` 與原型資料，畫面不自行建立服務。
## 版面規則
* 基準畫布 1280×720，較寬的螢幕往左右延伸，不縮放內容。
* 觸控範圍至少 96×96 畫布單位，在 S23 Ultra 上約 50dp。
* 人物臉部不可被任何按鈕、文字或紙張遮住。
* 全部規則由 `tests/test_screen_layout.gd` 自動檢查。
