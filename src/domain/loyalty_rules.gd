class_name LoyaltyRules
extends RefCounted
## 忠誠度的純規則。目前只在正式簽約時結算一次，之後由存檔保存，不會重新計算。
## 只讀取合約評價得到的上限，不會反過來影響評價，因此兩者不會互相循環。

const MAXIMUM: int = 100


## 簽約當下的忠誠度。公司實際拿的比對方願意接受的上限少越多，忠誠度越高。
static func at_signing(people: People, ceiling: int, share: int) -> int:
	for concession: People.Concession in people.concessions:
		if ceiling - share >= concession.gap:
			return clampi(people.loyalty_initial + concession.bonus, 0, MAXIMUM)
	return people.loyalty_initial
