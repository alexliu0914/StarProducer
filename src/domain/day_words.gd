class_name DayWords
extends RefCounted
## 把相隔天數換成口語。全部可以直接接在「說的」「那天」之前。

const NOW: String = "剛才"
## 天數到達這個值時使用的說法，由大到小。
const WORDS: Array[Array] = [[7, "上次"], [3, "前幾天"], [2, "前天"], [1, "昨天"]]


static func ago(days: int) -> String:
	for entry: Array in WORDS:
		if days >= entry[0]:
			return entry[1]
	return NOW


## 代換台詞中的日期：{ago:節點} 為讀到那個節點至今，{last} 為上次拜訪這位新人至今。
static func fill(text: String, session: GameSession, artist_id: String) -> String:
	text = text.replace("{last}", ago(session.days_since_visit(artist_id)))
	for found: RegExMatch in RegEx.create_from_string("\\{ago:([^}]*)\\}").search_all(text):
		text = text.replace(found.get_string(), ago(session.days_since_read(found.get_string(1))))
	return text
