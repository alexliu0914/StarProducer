#!/usr/bin/env python3
"""1920×1080 色差最大的位置，放大成比較圖供人審查。ART-OPT-008A。

這個解析度沒有核准的基準，**這裡只畫圖與列數值，不判定通過，也不登記基準。** 畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。
先執行 real_acceptance.py。結果在 docs/images/art-opt-008a/closeup-*.webp。
"""
from __future__ import annotations

import json
import pathlib
import pickle
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import edge_acceptance as edge  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
import real_acceptance as real  # noqa: E402

OUT = real.demo.ROOT / "docs/images/art-opt-008a"
# 差異放大的倍率。中灰代表沒有差異。
GAIN = 12


def place(where: str, layout: list[float], shape: tuple[int, int]) -> tuple[list[int], int, tuple[slice, slice]]:
    """這一段在截圖上的範圍（左、上、右、下），以及跳動發生的兩行。算法與 edge_segments 相同，因此以旋轉座標取得。"""
    area, side, measure = where.split("|")[5], where.split("|")[7], where.split("|")[8]
    ratio, turn, index = layout[2], edge.SIDES.index(side[0]), int(side[1:])
    segment, start = max(6, round(16 * ratio)), study.MARGIN
    column = study.MARGIN - 4 + int(measure.removeprefix("跳動"))
    rows, columns = (np.rot90(grid, turn) for grid in np.mgrid[:shape[0], :shape[1]])
    part = np.s_[start + index * segment:start + (index + 1) * segment, column:column + 2]
    assert area in ("內側", "核准位置")
    return [int(columns[part].min()), int(rows[part].min()), int(columns[part].max()) + 1, int(rows[part].max()) + 1], turn, part


def skin_of(character: str, layout: list[float], shape: tuple[int, int]) -> np.ndarray:
    """正式量測使用的範圍：這個表情沒有改變、而且完全不透明的像素。"""
    person = pickle.loads((edge.WORK / character / "person.pickle").read_bytes())
    calm = overlays.difference(person["base"], person["full"][real.FIGURES[character]["expression"]]) == 0
    return study.quiet_skin(calm & (person["base"][..., 3] == 255), layout, shape)


def jump(change: np.ndarray, skin: np.ndarray, where: str, layout: list[float]) -> float:
    """由截圖重算這個位置的跳動，確認畫的就是量到的地方。"""
    _, turn, part = place(where, layout, change.shape[:2])
    signal = np.rot90(change[..., edge.CHANNELS[where.split("|")[6]]].mean(axis=-1).astype(float), turn)[part]
    usable = np.rot90(skin, turn)[part]
    means = (signal * usable).sum(axis=0) / usable.sum(axis=0)
    return float(means[1] - means[0])


def worst(display: dict, character: str, view: str) -> tuple[str, float]:
    expression = real.FIGURES[character]["expression"]
    key = f"{character}-{edge.qualities(character)[1]}-{view}"
    found = {where: value for where, value in edge.expand(display[key]["anomalies"]).items() if where.split("|")[4] == expression and "跳動" in where and where.split("|")[3] == "匯入檔"}
    return max(found.items(), key=lambda item: abs(item[1])) if found else ("", 0.0)


def enlarged(picture: np.ndarray, box: list[int], scale: int) -> Image.Image:
    x0, y0, x1, y1 = box
    return Image.fromarray(picture[y0:y1, x0:x1].astype(np.uint8)).resize(((x1 - x0) * scale, (y1 - y0) * scale), Image.NEAREST)


def draw(character: str, view: str, where: str, value: float) -> dict:
    expression, quality = real.FIGURES[character]["expression"], edge.qualities(character)[1]
    layout = json.loads((edge.WORK / character / "renders/layout.json").read_text(encoding="utf-8"))[view]
    names = {"原始立繪（無損）": f"{view}-theatre-lossless-real_plain", "只有匯入的立繪": f"{view}-theatre-{quality}-real_plain", "普通": f"{view}-theatre-{quality}-real_new_neutral", "表情": f"{view}-theatre-{quality}-real_new_{expression}"}
    shots = {label: edge.shot(character, name) for label, name in names.items()}
    plain, neutral, shown = shots["只有匯入的立繪"], shots["普通"], shots["表情"]
    skin = skin_of(character, layout, shown.shape[:2])
    again = jump(shown - plain, skin, where, layout)
    if abs(again - value) > 0.001:
        raise SystemExit(f"{where} 重算為 {again}，與量到的 {value} 不同")
    spot, _, _ = place(where, layout, shown.shape[:2])
    centre = [(spot[0] + spot[2]) // 2, (spot[1] + spot[3]) // 2]
    half, scale = 20, 12
    left, top = (min(max(0, middle - half), size - 2 * half) for middle, size in zip(centre, shown.shape[1::-1]))
    near = [left, top, left + 2 * half, top + 2 * half]
    channel = edge.CHANNELS[where.split("|")[6]]
    changes = {f"普通與匯入立繪的差，×{GAIN}": neutral - plain, f"表情與匯入立繪的差，×{GAIN}": shown - plain, f"表情與普通的差，×{GAIN}": shown - neutral}
    maps = {label: np.repeat((128 + GAIN * change[..., channel].mean(axis=-1, keepdims=True)).clip(0, 255), 3, axis=-1) for label, change in changes.items()}
    font = ImageFont.truetype(str(real.demo.FONT), 24)
    cell, caption = 2 * half * scale, 40
    whole = Image.fromarray(shown.astype(np.uint8))
    context = whole.resize((cell, round(whole.height * cell / whole.width)), Image.LANCZOS)
    context = context.crop((0, 0, cell, cell))
    sheet = Image.new("RGB", (4 * (cell + 8), 2 * (cell + caption + 8) + 44), "#10131f")
    pen = ImageDraw.Draw(sheet)
    pen.text((8, 6), f"{edge.NAMES[character]}　1920×1080 {'全身' if 'full' in view else '半身'}　{where.split('|', 5)[5].replace('|', ' ')}　{value:+.3f} 階　紅框是量到的一段", fill="white", font=font)
    cells = [*shots.items(), *maps.items()]
    for index, (label, picture) in enumerate(cells):
        x, y = index % 4 * (cell + 8), 44 + index // 4 * (cell + caption + 8)
        sheet.paste(enlarged(picture, near, scale), (x, y + caption))
        pen.text((x + 6, y + 4), label, fill="white", font=font)
        pen.rectangle([x + (spot[0] - left) * scale - 2, y + caption + (spot[1] - top) * scale - 2, x + (spot[2] - left) * scale + 1, y + caption + (spot[3] - top) * scale + 1], outline="#ff3040", width=2)
    x, y, zoom = 3 * (cell + 8), 44 + cell + caption + 8, cell / whole.width
    sheet.paste(context, (x, y + caption))
    pen.text((x + 6, y + 4), f"位置，實際大小的 {zoom:.1f} 倍", fill="white", font=font)
    pen.rectangle([x + left * zoom, y + caption + top * zoom, x + (left + 2 * half) * zoom, y + caption + (top + 2 * half) * zoom], outline="#ff3040", width=3)
    sheet.save(OUT / f"closeup-{character}-{view}.webp", quality=90, method=6)
    rows = np.s_[spot[1]:spot[3], spot[0]:spot[2]]
    return {"where": where, "value": value, "neutral": round(jump(neutral - plain, skin, where, layout), 3), "switch": int(np.abs(shown - neutral)[rows].max()), "pixels": [spot[2] - spot[0], spot[3] - spot[1]],
            "largest": int(np.abs(shown - plain)[rows].max()), "own_edge": round(jump(shown, skin, where, layout), 2), "lossless_edge": round(jump(shots["原始立繪（無損）"], skin, where, layout), 2), "imported_edge": round(jump(plain, skin, where, layout), 2)}


def main() -> int:
    edge.WORK = real.demo.ROOT / "build/art/real"
    display = json.loads(real.RESULTS.read_text(encoding="utf-8"))["display_without_baseline"]
    for view in real.NEW_VIEWS:
        for character in real.FIGURES:
            where, value = worst(display, character, view)
            if not where:
                print(f"{edge.NAMES[character]} {view} 沒有超過一般門檻的跳動")
                continue
            row = draw(character, view, where, value)
            print(f"{edge.NAMES[character]} {view} {value:+.3f}，普通 {row['neutral']:+.3f}，切換 {row['switch']} 階，{row['pixels'][0]}×{row['pixels'][1]} 像素，單一像素最多 {row['largest']} 階；"
                  f"這條邊本身：原始 {row['lossless_edge']:+}、匯入 {row['imported_edge']:+}、有覆蓋圖 {row['own_edge']:+}　{where}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
