#!/usr/bin/env python3
"""把截圖與素材拼成審查用的圖：總覽、前後比較、去背、臉部放大與地標定位。需要 Pillow。

P1.3B 的美術檢查圖，輸出到 docs/images/p1-3b/，並使用該目錄中當時的截圖。日後交付新的人物素材時可再次執行。「之前」的畫面取自 docs/images/p1-3a/。
"""
import json
import pathlib

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/images/p1-3b"
BEFORE = ROOT / "docs/images/p1-3a/16x9"
FONT = ImageFont.truetype(str(ROOT / "assets/fonts/NotoSansTC-Bold.otf"), 30)
INK, PAPER = (16, 22, 42), (246, 240, 228)
GAP, CAPTION = 20, 52
SCREENS = {
    "01-title": "01 標題畫面", "02-prologue": "02 開場劇情", "03-office": "03 經紀公司", "04-city-map": "04 城市探索地圖",
    "05-riverside": "05 河岸廣場", "06-theatre": "06 小劇場", "07-dialogue-mu": "07 江沐禾對話", "07b-dialogue-yuan": "08 許知遠對話",
    "08-profile-mu": "09 江沐禾資料卡", "08b-profile-yuan": "10 許知遠資料卡", "09-contract-mu": "11 江沐禾簽約",
    "09b-contract-yuan": "12 許知遠簽約", "10-saves": "13 存讀檔",
}
PEOPLE = {"mu": "江沐禾", "yuan": "許知遠"}


def sheet(tiles, columns, path):
    """tiles 為 (標題, 圖片)，同一列以最高的圖片對齊。"""
    rows = [tiles[index:index + columns] for index in range(0, len(tiles), columns)]
    width = max(sum(image.width + GAP for _, image in row) for row in rows) + GAP
    height = sum(max(image.height for _, image in row) + CAPTION + GAP for row in rows) + GAP
    result = Image.new("RGB", (width, height), INK)
    draw = ImageDraw.Draw(result)
    top = GAP
    for row in rows:
        left = GAP
        for caption, image in row:
            draw.text((left, top + 4), caption, font=FONT, fill=PAPER)
            result.paste(image, (left, top + CAPTION))
            left += image.width + GAP
        top += max(image.height for _, image in row) + CAPTION + GAP
    result.save(OUT / path, quality=90)
    print(OUT / path, result.size)


def fit(image, width):
    return image.convert("RGB").resize((width, round(image.height * width / image.width)), Image.LANCZOS)


def over(image, color):
    back = Image.new("RGBA", image.size, color + (255,))
    back.alpha_composite(image)
    return back.convert("RGB")


def body(character):
    return Image.open(ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA")


def overviews():
    for size in ["1280x720", "2400x1080", "3088x1440"]:
        sheet([(name, fit(Image.open(OUT / size / f"{key}.jpg"), 900)) for key, name in SCREENS.items()], 3, f"overview-{size}.jpg")


def before_after():
    # P1.3A 沒有許知遠的平常對話與簽約畫面，改用當時相同版面的截圖。
    old = {"07-dialogue-mu": "07-dialogue", "07b-dialogue-yuan": "07b-dialogue-choices", "09-contract-mu": "09-contract"}
    tiles = []
    for key, name in SCREENS.items():
        before = BEFORE / f"{old.get(key, key)}.png"
        if before.exists():
            tiles.append((f"{name}　之前", fit(Image.open(before), 900)))
            tiles.append((f"{name}　之後", fit(Image.open(OUT / "1280x720" / f"{key}.jpg"), 900)))
    sheet(tiles, 2, "before-after.jpg")


def cutouts():
    colors = {"白底": (255, 255, 255), "黑底": (0, 0, 0), "灰底": (128, 128, 128)}
    tiles = []
    for character, name in PEOPLE.items():
        for label, color in colors.items():
            tiles.append((f"{name}　{label}", fit(over(body(character), color), 500)))
        for place, label in [("riverside", "河岸廣場"), ("theatre", "小劇場")]:
            image = body(character)
            back = Image.open(ROOT / f"assets/art/backgrounds/{place}.webp").convert("RGBA")
            back = back.resize((round(back.width * image.height / back.height), image.height), Image.LANCZOS)
            left = round(back.width * 0.615) - image.width // 2
            back = back.crop((left, 0, left + image.width, image.height))
            back.alpha_composite(image)
            tiles.append((f"{name}　{label}", fit(back, 500)))
    sheet(tiles, 5, "cutout-check.jpg")


def details():
    # 畫布上的位置，依序為頭髮與臉、手與道具、鞋子。
    areas = {
        "mu": [("臉部與頭髮", (475, 105, 775, 405)), ("琴頭", (870, 235, 1000, 365)), ("手與筆記本", (375, 820, 555, 1000)), ("鞋子", (430, 1450, 710, 1660))],
        "yuan": [("臉部與頭髮", (500, 110, 740, 350)), ("外套與手", (670, 600, 890, 820)), ("劇本與鉛筆", (365, 770, 545, 1050)), ("鞋子", (440, 1460, 700, 1660))],
    }
    tiles = []
    for character, name in PEOPLE.items():
        for label, area in areas[character]:
            for back, color in {"白": (255, 255, 255), "墨藍": (20, 40, 90), "酒紅": (120, 20, 25)}.items():
                tile = over(body(character).crop(area), color)
                scale = 640 / tile.height
                tiles.append((f"{name}　{label}（{back}）", tile.resize((round(tile.width * scale), 640), Image.LANCZOS)))
    sheet(tiles, 3, "character-details.jpg")


def landmarks():
    story = json.loads((ROOT / "data/world.json").read_text())
    places = [story["studio"]] + story["locations"]
    source = Image.open(ROOT / "assets/art/backgrounds/city_map.webp").convert("RGB")
    marked = source.copy()
    draw = ImageDraw.Draw(marked)
    crops = []
    for place in places:
        x, y = place["map_position"][0] * source.width, place["map_position"][1] * source.height
        for color, width in [((0, 0, 0), 7), ((255, 255, 255), 3)]:
            draw.line((x - 22, y, x + 22, y), fill=color, width=width)
            draw.line((x, y - 22, x, y + 22), fill=color, width=width)
        draw.text((x + 26, y - 18), place["name"], font=FONT, fill=PAPER, stroke_width=4, stroke_fill=INK)
        crops.append((place["name"], (round(x) - 190, round(y) - 190, round(x) + 190, round(y) + 110)))
    tiles = [(f"{name}　入口位置", marked.crop(area).resize((760, 600), Image.LANCZOS)) for name, area in crops]
    tiles += [("原圖上的三個定位點", fit(marked, 1540)), ("遊戲畫面 1280×720", fit(Image.open(OUT / "1280x720/04-city-map.jpg"), 1540))]
    tiles += [("遊戲畫面 2400×1080", fit(Image.open(OUT / "2400x1080/04-city-map.jpg"), 1540))]
    first, rest = tiles[:3], tiles[3:]
    sheet(first, 3, "landmarks-closeup.jpg")
    sheet(rest, 1, "landmarks.jpg")


if __name__ == "__main__":
    overviews()
    before_after()
    cutouts()
    details()
    landmarks()
