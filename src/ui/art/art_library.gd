class_name ArtLibrary
extends RefCounted
## 依素材 ID 提供圖片。順序為正式素材、占位圖，兩者都沒有時回傳 null，由畫面自行繪製底色。
##
## 正式素材只要放到清單指定的路徑就會生效，不需要改程式或場景。副檔名可為 webp 或 png。

const MANIFEST_PATH: String = "res://data/art_manifest.json"
const OFFICIAL_ROOT: String = "res://assets/art"
const PLACEHOLDER_ROOT: String = "res://assets/placeholder"
const DEFAULT_OUTFIT: String = "default"
const DEFAULT_EXPRESSION: String = "neutral"
## 正式素材與規格的寬高比容許誤差。
const RATIO_TOLERANCE: float = 0.01

var assets: Dictionary[String, ArtAsset] = {}

var _official_root: String
var _placeholder_root: String


func _init(official_root: String = OFFICIAL_ROOT, placeholder_root: String = PLACEHOLDER_ROOT) -> void:
	_official_root = official_root
	_placeholder_root = placeholder_root
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not manifest is Dictionary:
		push_error("美術清單無法讀取")
		return
	for record: Dictionary in manifest["assets"]:
		var asset: ArtAsset = _read_asset(record)
		assets[asset.id] = asset


## 找不到任何圖片時回傳 null。
func texture(id: String) -> Texture2D:
	var asset: ArtAsset = assets.get(id)
	if asset == null:
		push_warning("美術清單沒有 %s" % id)
		return null
	var official: Texture2D = _load(_official_path(asset))
	return official if official else _load(asset.placeholder)


func has_official(id: String) -> bool:
	return assets.has(id) and ResourceLoader.exists(_official_path(assets[id]))


static func body_id(character_id: String, outfit: String) -> String:
	return "char_%s_%s_body" % [character_id, outfit]


static func face_id(character_id: String, outfit: String, expression: String) -> String:
	return "char_%s_%s_face_%s" % [character_id, outfit, expression]


static func portrait_id(character_id: String) -> String:
	return "portrait_%s" % character_id


## 由下往上疊放的圖層 ID。沒有該服裝時用預設服裝，沒有該表情時用平靜表情。
## 全身圖已是正式素材時，只採用同樣已交付的表情，避免占位圖的五官蓋在正式立繪上。
func character_layers(character_id: String, outfit: String, expression: String) -> Array[String]:
	var worn: String = outfit if assets.has(body_id(character_id, outfit)) else DEFAULT_OUTFIT
	var layers: Array[String] = [body_id(character_id, worn)]
	var needs_official: bool = has_official(layers[0])
	for wanted: String in [expression, DEFAULT_EXPRESSION]:
		var face: String = face_id(character_id, worn, wanted)
		if assets.has(face) and (has_official(face) or not needs_official):
			layers.append(face)
			break
	return layers


## 清單指定的檔名優先，其次是同名的 png。
func _official_path(asset: ArtAsset) -> String:
	var png: String = asset.file.get_basename() + ".png"
	return png if not ResourceLoader.exists(asset.file) and ResourceLoader.exists(png) else asset.file


func _load(path: String) -> Texture2D:
	return load(path) as Texture2D if path and ResourceLoader.exists(path) else null


func _read_asset(record: Dictionary) -> ArtAsset:
	var asset: ArtAsset = ArtAsset.new()
	asset.id = record["id"]
	asset.category = record["category"]
	asset.file = _official_root.path_join(record["file"])
	# 日後新增的服裝可以只有正式素材。
	if record.has("placeholder"):
		asset.placeholder = _placeholder_root.path_join(record["placeholder"])
	asset.size = Vector2(record["size"][0], record["size"][1])
	if record.has("focus"):
		asset.focus = Vector2(record["focus"][0], record["focus"][1])
	if record.has("pivot"):
		asset.pivot = Vector2(record["pivot"][0], record["pivot"][1])
	if record.has("face"):
		var face: Array = record["face"]
		asset.face = Rect2(face[0], face[1], face[2], face[3])
	return asset
