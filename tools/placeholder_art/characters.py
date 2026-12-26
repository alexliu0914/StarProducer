"""人物占位圖。2048×3072 全身，人物腳底中點為 (1024, 2960)。

body 不含五官，表情畫在同尺寸的獨立圖層，與正式素材的規格相同。
主光由畫面右上方的暖色光源照入，陰影面在左側。
"""
import re

from svg import Svg

W, H = 2048, 3072


def head(svg: Svg, skin: str, shade: str, jaw: float) -> None:
    """臉與脖子。臉部中心約為 (1024, 470)。"""
    svg.path("M944,560 L936,742 Q1024,800 1112,742 L1104,560 Z", skin)
    svg.path("M944,590 Q1010,690 1106,640 L1108,700 Q1000,742 940,668 Z", shade)
    svg.path(f"M866,430 Q858,560 {1024 - jaw},640 Q1024,690 {1024 + jaw},640 Q1190,560 1182,430 Q1180,262 1024,258 Q868,262 866,430 Z", skin)
    svg.path(f"M866,430 Q858,560 {1024 - jaw},640 Q1000,672 1016,674 Q900,590 908,420 Q912,330 960,276 Q868,300 866,430 Z", shade, 0.75)
    svg.path("M1030,500 q14,30 -8,40", stroke=shade, width=7)
    for x in (930, 1118):
        svg.ellipse(x, 548, 38, 20, "#f08a78", 0.22)


def mu() -> Svg:
    svg = Svg(W, H)
    skin, shade = "#f3cdb2", "#d79f8b"
    hair, hair_dark, hair_light = "#4a2f3c", "#31202c", "#8a5550"
    jacket, jacket_dark, jacket_light = "#d98a3a", "#a45f2c", "#f3b45f"
    jeans, jeans_dark, jeans_light = "#3d5b86", "#2a4168", "#5d80b0"
    # 背後的吉他
    svg.path("M1262,1560 L1500,560", stroke="#4a2f2a", width=54)
    svg.path("M1486,610 L1534,404 L1580,416 L1534,622 Z", "#33211f")
    for peg in range(3):
        svg.circle(1504 + peg * 13, 580 - peg * 58, 13, "#d9cdb8")
        svg.circle(1572 + peg * 12, 592 - peg * 58, 13, "#d9cdb8")
    svg.path("M1180,1330 Q1410,1240 1450,1450 Q1440,1560 1500,1650 Q1560,1960 1240,1960 Q1060,1940 1090,1700 Z", "#b0713f")
    svg.path("M1410,1290 Q1450,1350 1450,1450 Q1440,1560 1500,1650 Q1550,1880 1380,1940 Q1480,1800 1420,1650 Q1370,1540 1410,1290 Z", "#dda064")
    # 後髮
    svg.path("M812,470 Q800,220 1024,208 Q1250,220 1240,470 Q1240,660 1296,800 Q1220,868 1140,820 L904,820 Q820,868 752,800 Q812,660 812,470 Z", hair_dark)
    # 褲子與鞋
    svg.path("M810,1480 L1238,1480 Q1290,2060 1262,2800 L1046,2800 Q1052,2200 1024,1800 Q996,2200 1002,2800 L786,2800 Q758,2060 810,1480 Z", jeans)
    svg.path("M810,1480 L912,1480 Q880,2100 884,2800 L786,2800 Q758,2060 810,1480 Z M1024,1800 Q1060,2200 1046,2800 L1112,2800 Q1112,2150 1060,1700 Z", jeans_dark)
    svg.path("M1238,1560 Q1268,2100 1246,2780", stroke=jeans_light, width=12)
    for x, side in ((894, -1), (1154, 1)):
        svg.path(f"M{x - 104},2790 L{x + 104},2790 L{x + 112 + 24 * side},2930 Q{x},2972 {x - 112 + 24 * side},2930 Z", "#efe6d8")
        svg.path(f"M{x - 112 + 24 * side},2918 L{x + 112 + 24 * side},2918 L{x + 112 + 24 * side},2948 L{x - 112 + 24 * side},2948 Z", "#c4533f")
    # 上衣
    svg.path("M850,740 L1198,740 L1230,1540 L818,1540 Z", "#f6f0e4")
    svg.path("M850,740 L990,800 L960,1540 L818,1540 Z", "#cfc6bd")
    head(svg, skin, shade, 74)
    svg.path("M930,738 Q1024,806 1118,738 L1136,790 Q1024,880 912,790 Z", "#f6f0e4")
    # 外套
    left = "M912,742 Q760,770 712,860 Q640,1130 654,1400 Q668,1520 760,1560 L900,1600 Q950,1200 934,900 Z"
    right = "M1136,742 Q1288,770 1336,860 Q1408,1130 1394,1400 Q1380,1520 1288,1560 L1148,1600 Q1098,1200 1114,900 Z"
    svg.path(left, jacket)
    svg.path(right, jacket)
    svg.path("M712,860 Q640,1130 654,1400 Q668,1520 760,1560 L800,1572 Q742,1300 790,980 Z", jacket_dark)
    svg.path("M1148,1600 Q1098,1200 1114,900 L1136,742 L1180,752 Q1170,1100 1210,1584 Z", jacket_dark, 0.75)
    svg.path("M1336,870 Q1404,1130 1390,1398", stroke=jacket_light, width=14)
    svg.path("M912,742 L872,770 L916,930 L978,858 Z M1136,742 L1176,770 L1132,930 L1070,858 Z", jacket_light)
    svg.path("M738,1420 L886,1470 M1310,1420 L1162,1470", stroke=jacket_dark, width=12)
    svg.path("M800,900 Q850,1180 836,1420", stroke=jacket_dark, width=8, opacity=0.6)
    # 背帶
    svg.path("M880,782 Q1010,1110 1200,1450", stroke="#33211f", width=34)
    svg.path("M880,782 Q1010,1110 1200,1450", stroke="#c4533f", width=12)
    # 前髮
    svg.path("M1024,206 Q824,212 818,470 Q816,640 784,760 Q856,742 880,640 Q900,500 902,420 Q960,392 1010,300 Q1060,388 1150,414 Q1152,520 1170,640 Q1190,742 1266,766 Q1230,640 1232,470 Q1226,212 1024,206 Z", hair)
    svg.path("M1040,232 Q1182,250 1204,460 Q1206,600 1230,716", stroke=hair_light, width=16)
    svg.path("M1010,300 Q960,392 902,420 M1024,212 Q936,246 902,420", stroke=hair_dark, width=8, opacity=0.8)
    svg.circle(1196, 520, 12, "#ffd68a")
    return svg


def yuan() -> Svg:
    svg = Svg(W, H)
    skin, shade = "#ecc3a4", "#c98f79"
    hair, hair_dark, hair_light = "#2a2a3a", "#1a1a28", "#6a6f96"
    coat, coat_dark, coat_light = "#35427a", "#222b57", "#6777bd"
    pants, pants_dark = "#4a4252", "#322b3b"
    # 褲子與鞋
    svg.path("M806,1500 L1242,1500 Q1262,2100 1232,2830 L1066,2830 Q1066,2200 1024,1820 Q982,2200 982,2830 L816,2830 Q786,2100 806,1500 Z", pants)
    svg.path("M806,1500 L900,1500 Q880,2150 896,2830 L816,2830 Q786,2100 806,1500 Z M1024,1820 Q1070,2200 1066,2830 L1120,2830 Q1120,2200 1060,1720 Z", pants_dark)
    for x, side in ((898, -1), (1150, 1)):
        svg.path(f"M{x - 88},2820 L{x + 88},2820 L{x + 104 + 34 * side},2938 Q{x + 20 * side},2976 {x - 104 + 34 * side},2938 Z", "#241a22")
        svg.path(f"M{x - 104 + 34 * side},2940 L{x + 104 + 34 * side},2940", stroke="#7a4d3c", width=14)
    # 大衣後片
    svg.path("M706,1300 Q664,1900 640,2280 L930,2320 L960,1400 Z M1342,1300 Q1384,1900 1408,2280 L1118,2320 L1088,1400 Z", coat_dark)
    # 高領上衣
    svg.path("M830,800 L1218,800 L1236,1580 L812,1580 Z", "#7c2f38")
    svg.path("M830,800 L950,800 L930,1580 L812,1580 Z", "#561f2b")
    svg.rect(812, 1510, 424, 44, "#241a22")
    svg.rect(992, 1506, 64, 52, "#d9a55c", rx=8)
    head(svg, skin, shade, 92)
    svg.path("M916,690 Q1024,760 1132,690 L1146,820 Q1024,884 902,820 Z", "#93404a")
    svg.path("M916,690 Q960,726 1000,734 L980,860 Q930,846 902,820 Z", "#6b2834")
    # 大衣
    svg.path("M906,762 Q740,790 672,890 Q616,1180 640,1480 Q654,1560 700,1600 L668,2280 L934,2330 Q962,1700 930,960 Z", coat)
    svg.path("M1142,762 Q1308,790 1376,890 Q1432,1180 1408,1480 Q1394,1560 1348,1600 L1380,2280 L1114,2330 Q1086,1700 1118,960 Z", coat)
    svg.path("M672,890 Q616,1180 640,1480 Q654,1560 700,1600 L668,2280 L760,2298 Q760,1500 760,1000 Z", coat_dark)
    svg.path("M1142,762 L1118,960 Q1086,1700 1114,2330 L1180,2318 Q1150,1700 1196,980 Z", coat_dark, 0.8)
    svg.path("M1376,900 Q1428,1180 1404,1476 M1350,1620 L1378,2270", stroke=coat_light, width=14)
    svg.path("M906,762 L842,800 L884,1080 L962,900 Z M1142,762 L1206,800 L1164,1080 L1086,900 Z", coat_light, 0.85)
    svg.path("M716,1560 L880,1600", stroke=coat_dark, width=12)
    # 右手拿著捲起的劇本
    svg.path("M1330,1010 Q1398,1240 1330,1360 Q1240,1440 1120,1372 L1140,1262 Q1220,1290 1236,1200 Q1240,1100 1262,1010 Z", coat)
    svg.path("M1330,1010 Q1398,1240 1330,1360 Q1290,1400 1236,1404", stroke=coat_light, width=12)
    svg.path("M982,1452 L1180,1130 L1244,1168 L1050,1494 Z", "#f6f0e4")
    svg.path("M982,1452 L1180,1130 L1202,1143 L1006,1466 Z", "#cfc6bd")
    svg.path("M1056,1386 L1120,1424", stroke="#c4533f", width=14)
    svg.path("M1146,1254 Q1072,1238 1060,1296 Q1050,1360 1112,1382 Q1160,1386 1172,1330 Z", skin)
    svg.path("M1072,1290 L1132,1310 M1066,1322 L1126,1342", stroke=shade, width=8)
    # 頭髮
    svg.path("M846,452 Q808,300 902,226 Q1000,150 1120,196 Q1240,238 1212,444 Q1204,500 1184,520 Q1184,430 1156,382 Q1080,396 1010,340 Q968,398 888,404 Q872,440 868,520 Q850,500 846,452 Z", hair)
    svg.path("M902,226 Q880,190 930,176 Q1010,140 1080,180 Q1160,160 1196,232 Q1100,200 1010,216 Q950,226 902,226 Z", hair)
    svg.path("M1120,212 Q1204,262 1194,410", stroke=hair_light, width=15)
    svg.path("M1010,340 Q1000,268 1060,232 M888,404 Q900,320 960,276", stroke=hair_dark, width=9)
    return svg


# 每種表情：眉毛內外端高度差、眼睛開合、嘴形
EXPRESSIONS = {
    "neutral": {"brow": 0, "tilt": 0, "eye": 1.0, "mouth": "M984,606 Q1024,614 1064,606"},
    "smile": {"brow": -6, "tilt": -4, "eye": 0.0, "mouth": "M970,594 Q1024,648 1078,594 Q1024,612 970,594 Z"},
    "surprised": {"brow": -30, "tilt": -6, "eye": 1.22, "mouth": "M1002,612 q22,-26 44,0 q-22,34 -44,0 Z"},
    "troubled": {"brow": -4, "tilt": -20, "eye": 0.8, "mouth": "M988,616 Q1010,600 1026,612 Q1044,622 1060,608"},
    "determined": {"brow": 10, "tilt": 16, "eye": 0.92, "mouth": "M984,602 Q1030,622 1070,596"},
}


def face(expression: str, brow_color: str, iris: str, thick: float) -> Svg:
    svg = Svg(W, H)
    data = EXPRESSIONS[expression]
    for side in (-1, 1):
        cx = 1024 + side * 78
        inner, outer = cx - side * 40, cx + side * 46
        y = 402 + data["brow"]
        svg.path(f"M{inner},{y + data['tilt'] * 0.6:.0f} Q{cx},{y - 16} {outer},{y - data['tilt'] * 0.4 + 6:.0f}", stroke=brow_color, width=thick)
        if data["eye"] == 0:
            svg.path(f"M{cx - 38},474 Q{cx},440 {cx + 38},474", stroke="#2b1c25", width=12)
            continue
        height = 34 * data["eye"]
        svg.ellipse(cx, 466, 34, height, "#fffaf2")
        svg.ellipse(cx, 468, 22, height * 0.92, iris)
        svg.ellipse(cx, 470, 11, height * 0.5, "#1a1220")
        svg.circle(cx + 9, 466 - height * 0.36, 8, "#ffffff")
        svg.path(f"M{cx - side * 38},{468 - height * 0.6:.0f} Q{cx},{462 - height * 1.28:.0f} {cx + side * 44},{470 - height * 0.42:.0f}", stroke="#2b1c25", width=12)
    mouth = data["mouth"]
    if mouth.endswith("Z"):
        svg.path(mouth, "#8c3b3f", stroke="#7a3036", width=5)
    else:
        svg.path(mouth, stroke="#7a3036", width=9)
    return svg


PEOPLE = {
    "mu": {"body": mu, "brow": "#4a2f3c", "iris": "#8a5a34", "thick": 13},
    "yuan": {"body": yuan, "brow": "#2a2a3a", "iris": "#4c5f8c", "thick": 19},
}


def portrait(name: str, backdrop: str, edge: str) -> Svg:
    """1024×1024 頭像，臉部中心在畫面中央略上方。"""
    person = PEOPLE[name]
    svg = Svg(1024, 1024)
    svg.rect(0, 0, 1024, 1024, svg.linear(0, 0, 1024, 1024, (0, backdrop, 1), (1, edge, 1)))
    svg.glow(820, 190, 620, "#ffd68a", 0.45)
    scale = 1.32
    svg.add(f'<g transform="translate({512 - 1024 * scale:.0f},{440 - 470 * scale:.0f}) scale({scale})">')
    for layer in (person["body"](), face("neutral", person["brow"], person["iris"], person["thick"])):
        # 併入另一份 SVG 時重新編號漸層，避免名稱相撞。
        offset = len(svg.defs)
        rename = lambda text: re.sub(r"\bg(\d+)\b", lambda found: f"g{int(found[1]) + offset}", text)
        svg.defs += [rename(item) for item in layer.defs]
        svg.items += [rename(item) for item in layer.items]
    svg.add("</g>")
    return svg
