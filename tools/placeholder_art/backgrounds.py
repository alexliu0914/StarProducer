"""場景占位圖。3200×1440，左右各 320 像素在 16:9 畫面會被裁掉。"""
import math
import random

from svg import Svg, person, skyline, wave

W, H = 3200, 1440
INK, NIGHT, DUSK = "#0c1122", "#161e3a", "#2f3d70"
WARM, AMBER, CORAL, TEAL = "#f6f0e4", "#f2a93b", "#ff7d5c", "#4fb7b3"


def night_sky(svg: Svg, horizon: str, rng: random.Random, bottom=H) -> None:
    svg.rect(0, 0, W, bottom, svg.linear(0, 0, 0, bottom, (0, "#0b1022", 1), (0.55, "#1c2750", 1), (1, horizon, 1)))
    for _ in range(90):
        svg.circle(rng.uniform(0, W), rng.uniform(0, bottom * 0.5), rng.uniform(1.2, 3.4), WARM, rng.uniform(0.25, 0.9))


def beam(svg: Svg, x: float, y: float, angle: float, spread: float, length: float, color: str, strength: float) -> None:
    a, b = math.radians(angle - spread), math.radians(angle + spread)
    end = (x + math.cos(math.radians(angle)) * length, y + math.sin(math.radians(angle)) * length)
    svg.poly([(x, y), (x + math.cos(a) * length, y + math.sin(a) * length), (x + math.cos(b) * length, y + math.sin(b) * length)],
             svg.linear(x, y, end[0], end[1], (0, color, strength), (1, color, 0)))


def train(svg: Svg, x: float, y: float, cars: int, scale=1.0) -> None:
    length, height = 330 * scale, 92 * scale
    for car in range(cars):
        left = x + car * (length + 8 * scale)
        svg.rect(left, y - height, length, height, svg.linear(0, y - height, 0, y, (0, "#dfe3ea", 1), (1, "#8f9ab8", 1)), rx=int(12 * scale))
        svg.rect(left, y - height * 0.24, length, 9 * scale, AMBER)
        for window in range(6):
            svg.rect(left + (20 + window * 51) * scale, y - height * 0.8, 40 * scale, 38 * scale, "#ffdf9e", rx=int(5 * scale))
    svg.glow(x + cars * length * 0.5, y - height * 0.5, cars * length * 0.62, "#ffd68a", 0.20)


def title() -> Svg:
    svg, rng = Svg(W, H), random.Random(11)
    night_sky(svg, "#5a4f86", rng)
    svg.soft_ellipse(1750, 1090, 1800, 640, "#ff9f7a", 0.6)
    for x, angle, spread, color in [(1500, -112, 5, AMBER), (1660, -74, 4, WARM), (1960, -98, 3.5, CORAL), (2060, -58, 5, AMBER)]:
        beam(svg, x, 1000, angle, spread, 1500, color, 0.42)
    skyline(svg, rng, 1130, 130, 420, (90, 210), "#2c3566", "#ffd68a", 0.10, 0.5)
    skyline(svg, rng, 1230, 60, 270, (120, 260), "#1b2449", "#ffc766", 0.13, 0.75, end=1240)
    skyline(svg, rng, 1230, 60, 200, (120, 260), "#1b2449", "#ffc766", 0.13, 0.75, start=2260)
    # 舞台所在的圓頂館，光束由此射出
    svg.glow(1780, 960, 620, AMBER, 0.4)
    svg.path("M1330,1190 L1330,1070 Q1780,700 2230,1070 L2230,1190 Z", svg.linear(0, 840, 0, 1190, (0, "#5a639f", 1), (1, "#262f5b", 1)))
    for rib in (-0.62, -0.32, 0, 0.32, 0.62):
        svg.path(f"M1780,884 Q{1780 + rib * 420:.0f},930 {1780 + rib * 640:.0f},1070", stroke="#7a84c4", width=5, opacity=0.7)
    svg.rect(1330, 1066, 900, 12, "#ffd68a")
    for index in range(12):
        svg.rect(1368 + index * 73, 1092, 34, 60, "#ffdf9e", rx=6)
    # 高架鐵道與末班車
    svg.rect(0, 1186, W, 30, "#11182f")
    svg.rect(0, 1180, W, 7, "#5b6697")
    for pillar in range(60, W, 330):
        svg.poly([(pillar, 1216), (pillar + 96, 1216), (pillar + 70, 1440), (pillar + 26, 1440)], "#11182f")
    train(svg, 930, 1180, 4)
    svg.glow(2298, 1136, 170, "#fff3cf", 0.9)
    skyline(svg, rng, 1450, 60, 200, (190, 340), "#0f1630", "#ffc766", 0.10, 0.8, end=2250)
    # 前景：唱片行屋頂，兩個人影
    svg.poly([(2130, 1440), (2170, 1262), (3200, 1262), (3200, 1440)], INK)
    svg.rect(2160, 1250, 1040, 16, "#39457a")
    svg.circle(2990, 1120, 118, "#0c1122")
    for radius, color in [(118, CORAL), (92, "#262f5b"), (66, "#262f5b")]:
        svg.path(f"M{2990 - radius},1120 a{radius},{radius} 0 1,0 {radius * 2},0 a{radius},{radius} 0 1,0 {-radius * 2},0", stroke=color, width=8 if radius == 118 else 4)
    svg.circle(2990, 1120, 34, CORAL)
    svg.glow(2990, 1120, 300, CORAL, 0.35)
    svg.rect(2980, 1236, 20, 30, INK)
    for x, height in [(2330, 250), (2460, 282)]:
        person(svg, x, 1256, height, INK)
    svg.path("M2292,1150 L2372,1086", stroke=INK, width=16)
    svg.ellipse(2306, 1142, 34, 26, INK)
    return svg


def office() -> Svg:
    svg, rng = Svg(W, H), random.Random(23)
    svg.rect(0, 0, W, H, svg.linear(0, 0, W, 0, (0, "#1a2145", 1), (0.55, "#2a2f58", 1), (1, "#4a3a52", 1)))
    # 大窗與窗外夜景
    window = (980, 130, 1240, 780)
    x, y, w, h = window
    outside = Svg(W, H)
    svg.rect(x, y, w, h, svg.linear(0, y, 0, y + h, (0, "#101836", 1), (0.7, "#3a4684", 1), (1, "#7d5f8c", 1)))
    for _ in range(26):
        svg.circle(rng.uniform(x + 10, x + w - 10), rng.uniform(y + 10, y + 300), rng.uniform(1.5, 3), WARM, 0.7)
    skyline(svg, rng, y + h - 120, 80, 330, (80, 150), "#28315f", "#ffd68a", 0.14, 0.7, start=x, end=x + w - 150)
    svg.rect(x, y + h - 124, w, 14, "#141b38")
    train(svg, x + 280, y + h - 124, 2, 0.7)
    skyline(svg, rng, y + h, 40, 100, (120, 200), "#141b38", "#ffc766", 0.12, 0.8, start=x, end=x + w - 200)
    for bar in [x - 22, x + w / 2 - 11, x + w]:
        svg.rect(bar, y - 22, 22, h + 44, "#12172f")
    for bar in [y - 22, y + h]:
        svg.rect(x - 22, bar, w + 44, 22, "#12172f")
    svg.rect(x - 60, y + h + 22, w + 120, 26, "#4b4470")
    # 牆面海報
    for px, py, pw, ph, color, accent in [(470, 210, 300, 420, "#c4533f", WARM), (640, 480, 230, 320, "#2f7f80", "#ffd68a")]:
        svg.rect(px + 10, py + 14, pw, ph, INK, 0.45)
        svg.rect(px, py, pw, ph, color)
        svg.circle(px + pw * 0.5, py + ph * 0.42, pw * 0.27, accent)
        svg.circle(px + pw * 0.5, py + ph * 0.42, pw * 0.07, color)
        svg.rect(px + pw * 0.14, py + ph * 0.78, pw * 0.72, 16, accent)
        svg.rect(px + pw * 0.14, py + ph * 0.86, pw * 0.46, 10, accent, 0.7)
    # 地板
    svg.rect(0, 1060, W, 380, svg.linear(0, 1060, 0, H, (0, "#352a44", 1), (1, "#17142a", 1)))
    for board in range(-6, 22):
        svg.path(f"M{1600 + (board - 8) * 170},1060 L{1600 + (board - 8) * 420},1440", stroke="#12101f", width=4, opacity=0.5)
    svg.poly([(1040, 1060), (2160, 1060), (2520, 1440), (900, 1440)], svg.linear(0, 1060, 0, 1440, (0, "#8b8fd0", 0.24), (1, "#8b8fd0", 0)))
    # 左側唱片架
    svg.rect(0, 420, 400, 860, "#231b30")
    svg.rect(400, 420, 26, 860, "#120e1c")
    for shelf in range(4):
        top = 450 + shelf * 206
        svg.rect(20, top, 360, 176, "#120e1c")
        sx = 28
        while sx < 366:
            width = rng.choice([8, 10, 12, 14])
            tall = rng.uniform(128, 164)
            svg.rect(sx, top + 176 - tall, width - 2, tall, rng.choice(["#c4533f", "#e0a04a", "#2f7f80", "#6a70ab", "#d9cdb8", "#8c4a63", "#3b4579"]), 0.92)
            sx += width
    # 右側書桌與檯燈
    svg.glow(2690, 720, 900, "#ffb95e", 0.62)
    svg.poly([(2190, 1000), (3200, 1000), (3200, 1062), (2150, 1062)], svg.linear(2150, 0, 3200, 0, (0, "#7a4d3c", 1), (0.5, "#b0714a", 1), (1, "#5c3a36", 1)))
    svg.rect(2210, 1062, 990, 378, "#2b1c25")
    svg.rect(2260, 1100, 380, 120, "#3a2730")
    svg.rect(2410, 1150, 80, 12, "#c78f55")
    svg.path("M2820,1000 L2820,820 L2700,690", stroke="#14182e", width=20)
    svg.path("M2560,720 L2700,610 L2800,740 Z", "#d9852b")
    svg.ellipse(2676, 732, 122, 20, "#fff0c4")
    svg.rect(2760, 984, 120, 18, "#14182e", rx=8)
    svg.poly([(2400, 990), (2620, 990), (2590, 958), (2380, 958)], WARM)
    svg.poly([(2420, 976), (2560, 976), (2552, 968), (2414, 968)], "#a89f90")
    svg.rect(2960, 900, 92, 100, "#c4533f", rx=10)
    svg.path("M3052,922 q46,24 0,56", stroke="#c4533f", width=14)
    # 沙發剪影
    svg.path("M560,1300 q-20,-190 90,-190 l520,0 q110,0 90,190 l0,60 l-700,0 Z", "#1c2a4e")
    svg.path("M600,1240 l620,0 l0,60 l-620,0 Z", "#2a3d6b")
    svg.path("M1016,1200 L1076,930", stroke="#6b432e", width=24)
    svg.path("M1074,938 L1086,884", stroke="#3a2730", width=40)
    svg.ellipse(1006, 1210, 82, 96, "#b0713f")
    svg.circle(1006, 1200, 24, "#2b1c25")
    return svg


def city_map() -> Svg:
    svg, rng = Svg(W, H), random.Random(37)
    svg.rect(0, 0, W, H, svg.linear(0, 0, W, H, (0, "#141c3a", 1), (0.6, "#1c2750", 1), (1, "#26264f", 1)))

    def river_y(x: float) -> float:
        return 830 + 200 * math.sin((x - 300) / 640) - (x - 1600) * 0.11

    def river_half(x: float) -> float:
        return 120 + 0.055 * max(0, 1500 - x)

    # 街廓：以河道為界，沿河旋轉
    for column in range(-2, 38):
        for row in range(-3, 21):
            cx = column * 96 + (row % 2) * 30 + rng.uniform(-8, 8)
            cy = row * 82 + column * 9 + rng.uniform(-6, 6)
            distance = abs(cy - river_y(cx))
            landmark = min(math.hypot(cx - 1010, cy - 870), math.hypot(cx - 2120, cy - 590), math.hypot(cx - 1600, cy - 640))
            if distance < river_half(cx) + 44 or landmark < 130:
                continue
            w, h = rng.uniform(50, 80), rng.uniform(40, 62)
            lift = rng.uniform(8, 46) * (1.4 if 900 < cx < 2500 else 0.8)
            side = "#101731"
            top = rng.choice(["#2b3767", "#313e72", "#26315d", "#38457c"])
            skew = 18
            svg.poly([(cx - w / 2, cy + h / 2), (cx + w / 2, cy + h / 2), (cx + w / 2, cy + h / 2 - lift), (cx - w / 2, cy + h / 2 - lift)], side)
            svg.poly([(cx - w / 2, cy + h / 2 - lift), (cx + w / 2, cy + h / 2 - lift), (cx + w / 2 + skew, cy - h / 2 - lift), (cx - w / 2 + skew, cy - h / 2 - lift)], top)
            for light in range(int(w / 16)):
                if rng.random() < 0.38 and lift > 16:
                    svg.rect(cx - w / 2 + 6 + light * 15, cy + h / 2 - lift + 5, 7, 8, "#ffcf7d", rng.uniform(0.5, 1))
    # 河面與倒影
    top_edge = [(x, river_y(x) - river_half(x)) for x in range(-40, W + 80, 40)]
    low_edge = [(x, river_y(x) + river_half(x)) for x in range(-40, W + 80, 40)]
    svg.poly(top_edge + low_edge[::-1], svg.linear(0, 0, W, 0, (0, "#2a6f83", 1), (0.5, "#234f78", 1), (1, "#1c3966", 1)))
    svg.path("M" + " L".join(f"{x},{y:.0f}" for x, y in top_edge), stroke="#7fd0cf", width=5, opacity=0.6)
    svg.path("M" + " L".join(f"{x},{y:.0f}" for x, y in low_edge), stroke="#7fd0cf", width=5, opacity=0.35)
    for _ in range(90):
        x = rng.uniform(0, W)
        y = river_y(x) + rng.uniform(-0.8, 0.8) * river_half(x)
        length = rng.uniform(24, 90)
        svg.path(f"M{x:.0f},{y:.0f} l{length:.0f},{length * 0.02:.0f}", stroke="#bfeee6", width=4, opacity=rng.uniform(0.12, 0.42))
    # 橋
    for bx in (1180, 2380):
        y0, y1 = river_y(bx) - river_half(bx) - 30, river_y(bx) + river_half(bx) + 30
        svg.poly([(bx - 26, y0), (bx + 26, y0), (bx + 6, y1), (bx - 46, y1)], "#4a578f")
        svg.path(f"M{bx - 26},{y0:.0f} L{bx - 46},{y1:.0f} M{bx + 26},{y0:.0f} L{bx + 6},{y1:.0f}", stroke="#ffd68a", width=4, opacity=0.8)
    # 鐵道
    rail = "M-20,330 C500,250 900,470 1400,420 S2300,190 3240,330"
    svg.path(rail, stroke="#0b1022", width=26)
    svg.path(rail, stroke=AMBER, width=9)
    for x, y in [(520, 312), (1400, 420), (2240, 285), (2820, 278)]:
        svg.circle(x, y, 22, "#0b1022")
        svg.circle(x, y, 13, WARM)
    # 三個地標的光暈
    svg.glow(1010, 880, 330, "#6fe0d2", 0.6)
    svg.ellipse(1010, 896, 140, 62, "#1d5c69")
    svg.ellipse(1010, 884, 140, 62, "#3fa39f")
    svg.ellipse(1010, 884, 96, 40, "#a6efdf", 0.7)
    svg.glow(2120, 560, 330, CORAL, 0.6)
    svg.poly([(2010, 640), (2230, 640), (2230, 520), (2120, 450), (2010, 520)], "#a83f3a")
    svg.poly([(2010, 520), (2120, 450), (2230, 520)], "#d8604a")
    svg.rect(2090, 570, 60, 70, "#ffe0a0")
    svg.glow(1600, 640, 280, AMBER, 0.5)
    svg.rect(1520, 560, 160, 130, "#6b4a4a")
    svg.poly([(1520, 560), (1680, 560), (1704, 528), (1544, 528)], "#94625a")
    svg.rect(1548, 590, 44, 44, "#ffd68a")
    svg.rect(1610, 590, 44, 44, "#ffd68a")
    # 邊緣暗角，讓貼邊的介面看得清楚
    svg.rect(0, 0, W, H, svg.radial(1600, 720, 1900, (0, INK, 0), (0.62, INK, 0.05), (1, INK, 0.75)))
    return svg


def riverside() -> Svg:
    svg, rng = Svg(W, H), random.Random(41)
    night_sky(svg, "#7a6a9e", rng, 860)
    svg.soft_ellipse(1900, 840, 1700, 560, "#ffa887", 0.6)
    skyline(svg, rng, 850, 70, 330, (80, 190), "#37427a", "#ffe0a0", 0.16, 0.65)
    # 對岸摩天輪
    cx, cy, radius = 760, 610, 210
    for spoke in range(12):
        angle = spoke * math.pi / 6
        svg.path(f"M{cx},{cy} L{cx + radius * math.cos(angle):.0f},{cy + radius * math.sin(angle):.0f}", stroke="#59659f", width=6)
        svg.circle(cx + radius * math.cos(angle), cy + radius * math.sin(angle), 15, [CORAL, AMBER, "#7fe0d4"][spoke % 3])
    svg.path(f"M{cx - radius},{cy} a{radius},{radius} 0 1,0 {radius * 2},0 a{radius},{radius} 0 1,0 {-radius * 2},0", stroke="#7d89c4", width=9)
    svg.poly([(cx - 14, cy), (cx + 14, cy), (cx + 90, 852), (cx - 90, 852)], "#59659f", 0.8)
    skyline(svg, rng, 862, 24, 120, (120, 260), "#242e5b", "#ffd68a", 0.20, 0.8)
    # 河面
    svg.rect(0, 858, W, 260, svg.linear(0, 858, 0, 1118, (0, "#6c6a9c", 1), (0.35, "#2f5a83", 1), (1, "#17355c", 1)))
    for _ in range(170):
        y = 866 + 240 * rng.random() ** 1.5
        length = 20 + (y - 858) * rng.uniform(0.25, 0.8)
        svg.path(f"M{rng.uniform(0, W):.0f},{y:.0f} l{length:.0f},0", stroke=rng.choice(["#ffd9a0", "#ffb18a", "#a9e8de", "#cdd6ff"]), width=4, opacity=rng.uniform(0.15, 0.6))
    # 廣場地面與光圈
    svg.path("M0,1112 Q1600,1062 3200,1112 L3200,1440 L0,1440 Z", svg.linear(0, 1080, 0, 1440, (0, "#4b4a72", 1), (1, "#191b38", 1)))
    for ring in range(5):
        svg.path(f"M{-200 + ring * 60},{1170 + ring * 66} Q1600,{1104 + ring * 72} {3400 - ring * 60},{1170 + ring * 66}", stroke="#12152c", width=5, opacity=0.55)
    svg.soft_ellipse(2000, 1270, 760, 150, "#ffd68a", 0.95)
    # 欄杆
    svg.rect(0, 1010, W, 12, "#1a2043")
    for post in range(30, W, 150):
        svg.rect(post, 1010, 12, 96, "#1a2043")
    svg.rect(0, 1056, W, 7, "#1a2043")
    # 路燈與串燈
    for x in (420, 2860):
        svg.rect(x - 8, 430, 16, 700, "#12172f")
        svg.path(f"M{x},440 q0,-50 {70 if x < 1000 else -70},-50", stroke="#12172f", width=14)
        lamp = x + (80 if x < 1000 else -80)
        svg.ellipse(lamp, 396, 40, 18, "#fff0c4")
        svg.glow(lamp, 410, 360, "#ffd68a", 0.5)
    for index, (x0, y0, x1, y1) in enumerate([(420, 400, 1640, 250), (1640, 250, 2860, 400)]):
        sag = 230
        svg.path(f"M{x0},{y0} Q{(x0 + x1) / 2},{(y0 + y1) / 2 + sag} {x1},{y1}", stroke="#12172f", width=5)
        for step in range(1, 12):
            t = step / 12
            x = (1 - t) ** 2 * x0 + 2 * t * (1 - t) * (x0 + x1) / 2 + t * t * x1
            y = (1 - t) ** 2 * y0 + 2 * t * (1 - t) * ((y0 + y1) / 2 + sag) + t * t * y1
            color = ["#ffd68a", "#ffb18a", "#fff0c4"][step % 3]
            svg.glow(x, y + 14, 62, color, 0.55)
            svg.circle(x, y + 14, 11, color)
    svg.rect(1634, 150, 12, 110, "#12172f")
    # 音箱與麥克風架，避開人物站位
    svg.rect(2420, 1070, 190, 230, "#14182e", rx=12)
    svg.circle(2515, 1200, 66, "#2b3563")
    svg.circle(2515, 1200, 26, "#14182e")
    svg.circle(2515, 1104, 22, "#2b3563")
    svg.path("M1700,1290 L1700,860 M1640,1296 L1760,1296 M1700,870 L1770,842", stroke="#14182e", width=13)
    svg.ellipse(1782, 836, 26, 18, "#3a4576")
    # 前景聽眾，落在會被對話框蓋住的左下方
    for index in range(9):
        person(svg, 120 + index * 145 + rng.uniform(-20, 20), 1500, rng.uniform(330, 430), "#0b0f22", arm=index in (2, 6))
    return svg


def theatre() -> Svg:
    svg, rng = Svg(W, H), random.Random(53)
    svg.rect(0, 0, W, H, svg.linear(0, 0, 0, H, (0, "#160d1c", 1), (0.6, "#3a1a2c", 1), (1, "#160d1c", 1)))
    # 磚牆
    for row in range(17):
        for column in range(24):
            x = 480 + column * 98 + (row % 2) * 49
            if x > 2720:
                continue
            svg.rect(x, 120 + row * 52, 92, 46, rng.choice(["#4a2536", "#54293a", "#432031", "#5c3040"]))
    svg.soft_ellipse(2000, 640, 1000, 760, "#ffc08a", 0.6)
    # 舞台木地板
    svg.poly([(380, 1010), (2820, 1010), (3200, 1330), (0, 1330)], svg.linear(0, 1010, 0, 1330, (0, "#6b4034", 1), (1, "#a4643f", 1)))
    for board in range(-13, 14):
        svg.path(f"M{1600 + board * 94},1010 L{1600 + board * 128},1330", stroke="#3c211f", width=5, opacity=0.7)
    svg.rect(0, 1326, W, 114, "#1c0f1a")
    svg.rect(0, 1326, W, 10, "#d99a55", 0.8)
    # 布景：門框與梯子
    svg.rect(900, 520, 300, 500, "#25131f")
    svg.rect(930, 550, 240, 470, "#7a4a3d")
    svg.rect(960, 580, 80, 180, "#5c352f")
    svg.rect(1060, 580, 80, 180, "#5c352f")
    svg.circle(1146, 800, 11, AMBER)
    svg.path("M2480,1040 L2560,420 M2680,1040 L2600,420", stroke="#2a1722", width=18)
    for step in range(7):
        svg.path(f"M{2493 + step * 11},{950 - step * 82} L{2667 - step * 11},{950 - step * 82}", stroke="#2a1722", width=13)
    # 聚光燈
    svg.rect(0, 70, W, 26, "#0c0711")
    for x, target, color, strength in [(1500, 2000, "#fff0c4", 0.55), (2500, 2020, "#ffcf8f", 0.42), (820, 1850, CORAL, 0.16)]:
        svg.poly([(x - 26, 150), (x + 26, 150), (target + 330, 1220), (target - 330, 1220)],
                 svg.linear(x, 150, target, 1220, (0, color, strength), (1, color, strength * 0.12)))
        svg.path(f"M{x - 46},92 l92,0 l-14,72 l-64,0 Z", "#0c0711")
        svg.ellipse(x, 166, 34, 11, "#fff6dc")
    svg.soft_ellipse(2000, 1190, 620, 120, "#fff0c4", 1)
    # 幕布
    for side in (0, 1):
        for fold in range(7):
            left = fold * 82
            sway = 60 * math.sin(fold * 0.9)
            points = [(left, 0), (left + 86, 0), (left + 92 - sway * 0.3, 1330), (left - 4 - sway * 0.3, 1330)]
            if side:
                points = [(W - x, y) for x, y in points]
            shade = svg.linear(points[0][0], 0, points[1][0], 0, (0, "#7c1f2c", 1), (0.45, "#c43c3c", 1), (1, "#5c1525", 1))
            svg.poly(points, shade)
    scallop = "M0,0 L3200,0 L3200,150 " + " ".join(f"q-100,{110} -200,0" for _ in range(16)) + " Z"
    svg.path(scallop, svg.linear(0, 0, 0, 230, (0, "#5c1525", 1), (1, "#c43c3c", 1)))
    svg.path("M3200,150 " + " ".join("q-100,110 -200,0" for _ in range(16)), stroke="#f0b45a", width=9)
    # 觀眾席椅背
    for seat in range(17):
        x = -60 + seat * 200
        svg.path(f"M{x},1460 l0,-120 q0,-46 46,-46 l84,0 q46,0 46,46 l0,120 Z", "#12080f")
        svg.path(f"M{x + 14},1350 q4,-38 40,-40 l68,0 q36,2 40,40", stroke="#6b2434", width=6, opacity=0.9)
    return svg


ALL = {"title": title, "office": office, "city_map": city_map, "riverside": riverside, "theatre": theatre}
