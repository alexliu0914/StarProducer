class_name RevenueShare
extends RefCounted
## 所有可分帳收入共用的唯一計算點：行程預覽、週結算、合約試算，以及日後的徵選與活動。
## 只用整數。公司無條件捨去到整數元，餘數歸藝人，因此兩者相加一定等於總收入。


## 公司實得。company_share 為百分比。
static func company_part(gross: int, company_share: int) -> int:
	@warning_ignore("integer_division")
	return gross * company_share / 100


static func artist_part(gross: int, company_share: int) -> int:
	return gross - company_part(gross, company_share)
