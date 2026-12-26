extends SceneTree
## 由 data/art_manifest.json 產生 docs/ASSET_MANIFEST.md，避免清單與文件不一致。
## 用法：godot --headless --path . --script res://tools/build_asset_doc.gd [-- --check]
## --check 只比對，內容不同時回傳非零。

const OUTPUT: String = "res://docs/ASSET_MANIFEST.md"

## 每一類的標題、透明背景、實際顯示尺寸、Anchor 與 Pivot、格式、Godot 匯入設定。
const CATEGORIES: Dictionary[String, Dictionary] = {
	"background": {
		"title": "場景背景",
		"alpha": "否",
		"display": "滿版。16:9 顯示中央 2560×1440，20:9 顯示全部。S23 Ultra 為 3088×1440",
		"anchor": "填滿畫面，等比例放大後依焦點裁切，不拉伸",
		"format": "WebP，品質 90 以上，不透明",
		"import": "Compress Mode：Lossless。Mipmaps：開啟",
	},
	"character_body": {
		"title": "人物全身立繪",
		"alpha": "是",
		"display": "地點畫面全身約 500 高，對話與資料卡臉部約 180～195 高（以 720 高的畫布計）。S23 Ultra 上全身圖放大到約 2700 像素高",
		"anchor": "Pivot 為雙腳底部中點。對話與資料卡改以臉部中心定位",
		"format": "WebP 無損，含透明背景。也接受同名的 .png",
		"import": "Compress Mode：Lossless。Mipmaps：開啟。Fix Alpha Border：開啟",
	},
	"character_face": {
		"title": "人物表情圖層",
		"alpha": "是",
		"display": "與全身立繪相同，直接疊在上方",
		"anchor": "與全身立繪相同，不另外定位",
		"format": "WebP 無損，含透明背景。也接受同名的 .png",
		"import": "Compress Mode：Lossless。Mipmaps：開啟。Fix Alpha Border：開啟",
	},
	"portrait": {
		"title": "角色頭像",
		"alpha": "否",
		"display": "存檔票根 88×88（畫布），S23 Ultra 約 176 像素。日後藝人列表可能放大到 200",
		"anchor": "置中，圓形遮罩",
		"format": "WebP，品質 90 以上，不透明",
		"import": "Compress Mode：Lossless。Mipmaps：開啟",
	},
	"icon": {
		"title": "介面圖示",
		"alpha": "是",
		"display": "34～52（畫布），S23 Ultra 約 68～104 像素",
		"anchor": "置中",
		"format": "SVG，單色白線",
		"import": "SVG Scale：1。Mipmaps：開啟",
	},
}
const INTRO: String = """# 美術素材需求清單
此文件由 `tools/build_asset_doc.gd` 依 `data/art_manifest.json` 產生，請勿直接修改。風格與構圖說明見 [ART_DIRECTION](ART_DIRECTION.md)。
## 交付方式
1. 依下表的檔名放到 `assets/art/` 底下。例如標題背景為 `assets/art/backgrounds/title.webp`。
2. 不需要修改任何程式或場景。遊戲優先使用正式素材，沒有的項目繼續顯示占位圖。
3. 執行 `tools/verify.sh`，會檢查寬高比是否符合規格。

* 解析度可以高於或低於建議值，但**寬高比必須相同**，且不低於最低解析度。
* 所有比例座標以圖片左上角為 (0, 0)、右下角為 (1, 1)。
* 副檔名可用 `.webp` 或 `.png`，檔名其餘部分必須與下表完全相同。檔名不在清單內時，`tools/verify.sh` 會失敗。
* 圖片中不可有文字、商標、簽名或浮水印。文字全部由程式顯示。
* 匯入設定已寫入專案預設，放入檔案後會自動套用，表中列出供核對。
"""


func _initialize() -> void:
	var assets: Array = JSON.parse_string(FileAccess.get_file_as_string(ArtLibrary.MANIFEST_PATH))["assets"]
	var text: String = INTRO + _summary(assets)
	for category: String in CATEGORIES:
		text += _section(category, assets.filter(func(asset: Dictionary) -> bool: return asset["category"] == category))
	if "--check" in OS.get_cmdline_user_args():
		var same: bool = FileAccess.get_file_as_string(OUTPUT) == text
		print("美術需求文件%s" % ("與清單一致" if same else "已過期，請執行 tools/build_asset_doc.gd"))
		quit(0 if same else 1)
		return
	var file: FileAccess = FileAccess.open(OUTPUT, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	quit(0)


func _summary(assets: Array) -> String:
	var text: String = "## 總覽\n|類別|數量|建議解析度|寬高比|透明背景|\n|---|---|---|---|---|\n"
	for category: String in CATEGORIES:
		var members: Array = assets.filter(func(asset: Dictionary) -> bool: return asset["category"] == category)
		text += "|%s|%d|%s|%s|%s|\n" % [CATEGORIES[category]["title"], members.size(), _size(members[0]["size"]), _ratio(members[0]["size"]), CATEGORIES[category]["alpha"]]
	return text + "|合計|%d||||\n" % assets.size()


func _section(category: String, assets: Array) -> String:
	var shared: Dictionary = CATEGORIES[category]
	var first: Dictionary = assets[0]
	var text: String = "## %s\n" % shared["title"]
	text += "|共同規格|內容|\n|---|---|\n"
	text += "|建議原始解析度|%s，最低 %s|\n" % [_size(first["size"]), _size(first["min_size"])]
	text += "|寬高比|%s|\n|透明背景|%s|\n|實際顯示尺寸|%s|\n|Anchor 與 Pivot|%s|\n" % [_ratio(first["size"]), shared["alpha"], shared["display"], shared["anchor"]]
	if first.has("pivot"):
		text += "|Pivot 座標|%s|\n" % _point(first["pivot"])
	if first.has("face"):
		text += "|臉部範圍|%s，由額頭到下巴|\n" % _rect(first["face"])
	text += "|裁切安全區|%s，重要內容放在這個範圍內|\n" % _rect(first["safe_area"])
	text += "|建議圖片格式|%s|\n|Godot 匯入設定|%s|\n\n" % [shared["format"], shared["import"]]
	if category == "icon":
		text += "|Asset ID|檔案|用途|需求|\n|---|---|---|---|\n"
		for asset: Dictionary in assets:
			text += "|`%s`|`assets/art/%s`|%s|%s|\n" % [asset["id"], asset["file"], asset["usage"], asset["priority"]]
		return text + "\n%s。\n" % first["note"]
	for asset: Dictionary in assets:
		text += "### `%s`\n" % asset["id"]
		text += "|項目|內容|\n|---|---|\n"
		text += "|檔案名稱|`%s`|\n|目錄位置|`assets/art/%s/`|\n" % [(asset["file"] as String).get_file(), (asset["file"] as String).get_base_dir()]
		text += "|用途|%s|\n|需求|%s|\n" % [asset["usage"], asset["priority"]]
		if asset.has("focus"):
			text += "|裁切焦點|%s|\n" % _point(asset["focus"])
		text += "|人物視線方向|%s|\n|人物站立位置|%s|\n" % [asset["gaze"], asset["stance"]]
		text += "|表情需求|%s|\n" % _expressions(asset)
		text += "|UI 遮擋區域|%s|\n|說明|%s|\n\n" % [asset["ui_occlusion"], asset["note"]]
	return text


func _expressions(asset: Dictionary) -> String:
	match asset["category"]:
		"character_body":
			return "平靜或留空，由表情圖層提供"
		"character_face":
			return (asset["usage"] as String).get_slice("：", 1)
		"portrait":
			return "平靜或淺笑"
	return "無"


func _size(size: Array) -> String:
	return "%d×%d" % [size[0], size[1]]


func _ratio(size: Array) -> String:
	var width: int = int(size[0])
	var height: int = int(size[1])
	var divisor: int = width
	var rest: int = height
	while rest != 0:
		var next: int = divisor % rest
		divisor = rest
		rest = next
	@warning_ignore("integer_division")
	return "%d:%d" % [width / divisor, height / divisor]


func _point(point: Array) -> String:
	return "(%s, %s)" % [point[0], point[1]]


func _rect(rect: Array) -> String:
	return "左上 (%s, %s) 到右下 (%s, %s)" % [rect[0], rect[1], snappedf(rect[0] + rect[2], 0.001), snappedf(rect[1] + rect[3], 0.001)]
