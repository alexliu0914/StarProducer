#!/usr/bin/env python3
"""產生 docs/drafts/radar 的雷達圖線框，只供 P1.3F-2 審查，不是遊戲畫面。需要 Pillow。"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SCALE = 2
NAMES = ["歌藝", "演技", "舞藝", "魅力", "口才", "創作"]
GRADES = [("F", 0), ("E", 100), ("D", 200), ("C", 300), ("B", 400), ("A", 550), ("S", 700), ("SS", 850), ("SSS", 950)]
INK, PAPER, TEAL, CORAL, AMBER = (16, 22, 42), (246, 240, 228), (79, 183, 179), (255, 125, 92), (242, 169, 59)
# 種子 9 的江沐禾與種子 5 的許知遠，見 docs/ABILITY_SIMULATION.md。
MU, YUAN = [317, 149, 168, 316, 235, 324], [219, 329, 160, 322, 278, 209]


def font(size, bold=True):
    return ImageFont.truetype(str(ROOT / f"assets/fonts/NotoSansTC-{'Bold' if bold else 'Regular'}.otf"), size * SCALE)


def grade(value):
    return [name for name, start in GRADES if value >= start][-1]


def main():
    size = (1280 * SCALE, 900 * SCALE)
    image = Image.new("RGB", size, INK)
    draw = ImageDraw.Draw(image, "RGBA")

    def text(x, y, words, size=22, color=PAPER, anchor="mm", bold=True):
        draw.text((x * SCALE, y * SCALE), words, font=font(size, bold), fill=color, anchor=anchor)

    def point(center, radius, index):
        angle = math.radians(-90 + 60 * index)
        return ((center[0] + radius * math.cos(angle)) * SCALE, (center[1] + radius * math.sin(angle)) * SCALE)

    def dashed(start, end, color, width):
        length = math.dist(start, end)
        for step in range(0, int(length), 14):
            a, b = step / length, min((step + 7) / length, 1)
            draw.line([tuple(start[i] + (end[i] - start[i]) * t for i in (0, 1)) for t in (a, b)], fill=color, width=width)

    def chart(center, radius, limit, series, title, labels, known=range(6)):
        text(center[0], center[1] - radius - 88, title, 24, AMBER)
        for ring in range(1, 6):
            draw.polygon([point(center, radius * ring / 5, i) for i in range(6)], outline=(*PAPER, 120 if ring == 5 else 50), width=SCALE)
        for index in range(6):
            if index in known:
                draw.line([point(center, 0, index), point(center, radius, index)], fill=(*PAPER, 60), width=SCALE)
            else:
                dashed(point(center, 0, index), point(center, radius, index), (*PAPER, 60), SCALE)
        text(center[0] + 6, center[1] - radius + 12, str(limit), 13, (*PAPER, 170), "lm", False)
        for values, color, style in series:
            points = [point(center, radius * value / limit, i) for i, value in enumerate(values)]
            if len(known) == 6 and style != "dashed":
                draw.polygon(points, fill=(*color, 70))
            for index in range(6):
                after = (index + 1) % 6
                if index in known and after in known:
                    if style == "dashed":
                        dashed(points[index], points[after], (*color, 230), 2 * SCALE)
                    else:
                        draw.line([points[index], points[after]], fill=color, width=3 * SCALE)
            for index in known:
                x, y = points[index]
                draw.ellipse([x - 5 * SCALE, y - 5 * SCALE, x + 5 * SCALE, y + 5 * SCALE], fill=color)
        for index in range(6):
            x, y = (value / SCALE for value in point(center, radius + 40, index))
            text(x, y - 11, NAMES[index], 18)
            text(x, y + 13, labels[index], 16, PAPER, "mm", False)

    full = lambda values: [f"{value}　{grade(value)}" for value in values]
    chart((230, 235), 110, 500, [(MU, TEAL, "")], "已簽約：六項全部公開", full(MU))
    chart((640, 235), 110, 500, [(MU, TEAL, "")], "試演後：只知道歌藝", [f"{MU[0]}　{grade(MU[0])}"] + ["？"] * 5, [0])
    chart((1050, 235), 110, 1000, [(MU, TEAL, "")], "對照：同樣的能力以 1000 為外圈", full(MU))
    chart((330, 675), 105, 500, [(MU, TEAL, ""), (YUAN, CORAL, "dashed")], "比較兩位：相同刻度、不同線型", [f"{a}／{b}" for a, b in zip(MU, YUAN)])
    grown = [MU[0] + 24] + MU[1:5] + [MU[5] + 12]
    chart((850, 675), 105, 500, [(grown, TEAL, ""), (MU, PAPER, "dashed")], "本週與上週", [f"{b}　+{b - a}" if b > a else str(b) for a, b in zip(MU, grown)])
    out = ROOT / "docs/drafts/radar/radar-wireframe.png"
    image.save(out, optimize=True)


if __name__ == "__main__":
    main()
