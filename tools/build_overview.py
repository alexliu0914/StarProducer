#!/usr/bin/env python3
"""把 capture_screens 的截圖拼成附標題的總覽。需要 Pillow。標題取自 tests/support/screen_gallery.gd。

用法：python3 tools/build_overview.py 截圖目錄 輸出檔案 [畫面名稱開頭...]
"""
import pathlib
import re
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[1]
FONT = ImageFont.truetype(str(ROOT / "assets/fonts/NotoSansTC-Bold.otf"), 28)
COLUMNS, WIDTH, GAP, CAPTION = 3, 860, 20, 48


def main() -> None:
    folder, output, *wanted = sys.argv[1:]
    titles = dict(re.findall(r'^\t"([\w-]+)": "(.+)",$', (ROOT / "tests/support/screen_gallery.gd").read_text(), re.MULTILINE))
    shots = [(name, pathlib.Path(folder) / f"{name}.jpg") for name in titles if not wanted or name.startswith(tuple(wanted))]
    tiles = []
    for name, path in shots:
        if path.exists():
            image = Image.open(path).convert("RGB")
            tiles.append((f"{name.split('-')[0]}　{titles[name]}", image.resize((WIDTH, round(image.height * WIDTH / image.width)), Image.LANCZOS)))
    row = tiles[0][1].height + CAPTION + GAP
    sheet = Image.new("RGB", (COLUMNS * (WIDTH + GAP) + GAP, -(-len(tiles) // COLUMNS) * row + GAP), (16, 22, 42))
    draw = ImageDraw.Draw(sheet)
    for index, (title, image) in enumerate(tiles):
        left, top = GAP + index % COLUMNS * (WIDTH + GAP), GAP + index // COLUMNS * row
        draw.text((left, top + 4), title, font=FONT, fill=(246, 240, 228))
        sheet.paste(image, (left, top + CAPTION))
    sheet.save(output, quality=88)
    print(output, sheet.size)


if __name__ == "__main__":
    main()
