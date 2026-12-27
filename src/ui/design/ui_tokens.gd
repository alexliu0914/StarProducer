class_name UiTokens
extends RefCounted
## 介面的顏色、字級與尺寸。主題檔由 tools/build_theme.gd 依此產生，畫面不可自行寫死數值。

const INK: Color = Color("#10162a")
const NIGHT: Color = Color("#1b2449")
const DUSK: Color = Color("#3a4684")
const PAPER: Color = Color("#f6f0e4")
const PAPER_SHADE: Color = Color("#dfd1b9")
const AMBER: Color = Color("#f2a93b")
const AMBER_LIGHT: Color = Color("#ffc76b")
## 輔色：河岸與小劇場各自的氣氛。
const TEAL: Color = Color("#4fb7b3")
const CORAL: Color = Color("#ff7d5c")
const DANGER: Color = Color("#d8432f")
const SUCCESS: Color = Color("#6cc98f")
## 天賦稀有度。一定同時搭配文字與菱形數量，不只靠顏色分辨。
const RARE: Color = Color("#6aa8ff")
const EPIC: Color = Color("#bd93ff")
const FOCUS: Color = Color("#8ec5ff")
const MUTED: Color = Color("#b9c1dc")

const ACCENTS: Dictionary[String, Color] = {"amber": AMBER, "teal": TEAL, "coral": CORAL}

const SIZE_CAPTION: int = 22
const SIZE_BODY: int = 26
const SIZE_EMPHASIS: int = 28
const SIZE_HEADING: int = 38
const SIZE_DISPLAY: int = 68
const SIZE_HERO: int = 112

## 720 高畫布上的最小觸控尺寸，在 S23 Ultra 約為 50dp。
const TOUCH: float = 96.0
## 內容到螢幕邊緣的距離，左右與上下。
const EDGE_X: int = 40
const EDGE_Y: int = 24
const LARGE_TEXT_SCALE: float = 1.15
## 場景上亮色文字的描邊寬度。
const TEXT_OUTLINE: int = 6
## 斜切角度，取自舞台光束。所有可按的元件共用。
const SKEW: float = 0.16


static func money(amount: int) -> String:
	var digits: String = str(absi(amount))
	var grouped: String = ""
	while digits.length() > 3:
		grouped = "," + digits.right(3) + grouped
		digits = digits.left(-3)
	return "%s%s%s" % ["-" if amount < 0 else "", digits, grouped]
