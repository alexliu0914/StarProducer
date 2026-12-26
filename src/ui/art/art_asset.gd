class_name ArtAsset
extends RefCounted
## 一筆美術素材的規格。座標皆為圖片尺寸的比例，因此更換解析度不影響排版。

var id: String
var category: String
## 正式素材與占位圖的路徑。
var file: String
var placeholder: String
## 規格寬高，用來在缺圖時維持相同比例。
var size: Vector2
## 裁切時盡量留在畫面內的點。
var focus: Vector2 = Vector2(0.5, 0.5)
## 人物腳底中點。
var pivot: Vector2 = Vector2(0.5, 1.0)
## 人物臉部範圍，介面不可遮住。
var face: Rect2
