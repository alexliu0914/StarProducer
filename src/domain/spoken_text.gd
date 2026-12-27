class_name SpokenText
extends RefCounted
## 把劇情文字中的日期與分成換成口語。其餘的代換文字由呼叫端處理。

## 公司分成換成「幾成」的說法。
const SHARES: Dictionary[int, String] = {
	15: "一成五", 20: "兩成", 25: "兩成五", 30: "三成", 35: "三成五", 40: "四成", 45: "四成五", 50: "五成",
	55: "五成五", 60: "六成", 65: "六成五", 70: "七成", 75: "七成五",
	80: "八成", 85: "八成五",
}
## 分成的代換文字：公司目前的分成、對方目前的分成、玩家剛才要求的公司分成。
const OFFER: String = "offer"
const THEIRS: String = "theirs"
const ASKED: String = "asked"


static func fill(text: String, session: GameSession, artist_id: String) -> String:
	var talks: ContractTalks = session.state.candidates[artist_id].talks
	var reply: ContractTalks.Move = talks.last_reply()
	return DayWords.fill(text, session) \
		.replace("{%s}" % OFFER, share(talks.offer())) \
		.replace("{%s}" % THEIRS, share(100 - talks.offer())) \
		.replace("{%s}" % ASKED, share(reply.asked if reply else 0))


static func share(percent: int) -> String:
	return SHARES.get(percent, "%d%%" % percent)
