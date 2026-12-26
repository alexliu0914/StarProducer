class_name Contract
extends RefCounted
## 已簽下的合約。簽約後不可修改，日後重新議約時換成另一份，歷史帳本不受影響。

## 第 3 版以前的存檔與原始規則使用的公司分成。
const ORIGINAL_SHARE: int = 40

## 公司分成的百分比。
var company_share: int
## 準備期第幾天簽約。
var signed_day: int
## 簽約前玩家親口答應過的事，為做法 ID。只是劇情約定，目前沒有任何數值效果。
var promises: Array[String] = []


func artist_share() -> int:
	return 100 - company_share
