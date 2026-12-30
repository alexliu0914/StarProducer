#!/usr/bin/env python3
"""把壓縮實驗的結果拼成畫質比較圖。先執行 compression.py。需要 Pillow 與 numpy。

輸出到 docs/images/art-opt/。欄為原圖與各方案，列為手機顯示尺寸、200%、400% 與差異熱圖。
比較圖以品質 90、不縮減色度的 JPEG 儲存。放大後的像素很大，JPEG 不會掩蓋要檢查的差異。
用法：python3 tools/art/experiments/compression_sheets.py
"""
from __future__ import annotations

import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from compression import IMAGES, ROOT, WORK  # noqa: E402
from compare_image_quality import load, over  # noqa: E402

OUT = ROOT / "docs/images/art-opt"
FONT = ImageFont.truetype(str(ROOT / "assets/fonts/NotoSansTC-Bold.otf"), 20)
INK, PAPER = (16, 22, 42), (246, 240, 228)
# 原圖等於 B。人物與背景的現行設定分別是 B 與 C。
COLUMNS = {"原圖": None, "品質 95": "C", "品質 90": "D", "品質 85": "E", "品質 80": "F"}
TILE = 320
# S23 Ultra 的原始解析度下，背景與對話半身約放大到 1.85 與 1.9 倍。
PHONE = {"background": 3088 / 1672, "character": 1.9}
# 每張圖兩個檢查位置的中心點。
SPOTS = {
    "mu": {"臉部與髮絲": (625, 245), "手指與背帶": (690, 440)}, "yuan": {"臉部與髮絲": (625, 250), "手指與劇本": (455, 910)},
    "title": {"場館燈光與鐵軌": (1080, 400), "夜空漸層與雲": (900, 90)}, "riverside": {"串燈與細線": (560, 120), "霓虹倒影": (300, 760)},
    "office": {"雨窗與檯燈": (1340, 400), "暗部沙發": (200, 800)}, "theatre": {"光束與磚牆": (1180, 330), "暗部燈架": (640, 70)},
}
HEAT_GAIN = 12
# 暗部在一般螢幕上看不出差異，另外以原圖的亮度範圍拉開對比。
DARK = {"夜空漸層與雲", "暗部沙發", "暗部燈架"}


def crop(pixels: np.ndarray, center: tuple[int, int], scale: float, smooth: bool) -> Image.Image:
    side = TILE / scale
    left = min(max(center[0] - side / 2, 0), pixels.shape[1] - side)
    top = min(max(center[1] - side / 2, 0), pixels.shape[0] - side)
    method = Image.BILINEAR if smooth else Image.NEAREST
    return Image.fromarray(pixels).resize((TILE, TILE), method, box=(left, top, left + side, top + side))


def stretch(reference: np.ndarray, pixels: np.ndarray, center: tuple[int, int]) -> np.ndarray:
    half = TILE // 8
    area = reference[max(0, center[1] - half):center[1] + half, max(0, center[0] - half):center[0] + half]
    low, high = np.percentile(area, (1, 99))
    return np.clip((pixels.astype(float) - low) * 255 / max(high - low, 1), 0, 255).astype(np.uint8)


def heat(reference: np.ndarray, pixels: np.ndarray) -> np.ndarray:
    """黑色為相同，依序變藍、紅、黃、白。最大通道差乘上 HEAT_GAIN。"""
    level = np.clip(np.abs(reference.astype(int) - pixels.astype(int)).max(axis=-1) * HEAT_GAIN, 0, 255) / 255
    stops = np.array([[0, 0, 0], [30, 40, 160], [210, 40, 60], [250, 210, 60], [255, 255, 255]], float)
    return np.stack([np.interp(level, np.linspace(0, 1, 5), stops[:, channel]) for channel in range(3)], axis=-1).astype(np.uint8)


def sheet(rows: list[tuple[str, list[Image.Image]]], titles: list[str], path: pathlib.Path) -> None:
    label, gap, head = 180, 6, 40
    result = Image.new("RGB", (label + (TILE + gap) * len(titles), head + (TILE + gap) * len(rows)), INK)
    draw = ImageDraw.Draw(result)
    for column, title in enumerate(titles):
        draw.text((label + (TILE + gap) * column + 6, 6), title, font=FONT, fill=PAPER)
    for row, (caption, tiles) in enumerate(rows):
        top = head + (TILE + gap) * row
        draw.multiline_text((10, top + 10), caption, font=FONT, fill=PAPER, spacing=8)
        for column, tile in enumerate(tiles):
            result.paste(tile, (label + (TILE + gap) * column, top))
    path.parent.mkdir(parents=True, exist_ok=True)
    result.save(path, quality=90, subsampling=0)
    shown = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
    print(f"{shown} {result.width}×{result.height} {path.stat().st_size / 1024:.0f} KiB")


def versions(image: str, backdrop: Image.Image) -> list[np.ndarray]:
    files = [ROOT / "assets/art" / IMAGES[image][1] if code is None else WORK / "pixels" / code / f"{image}.png" for code in COLUMNS.values()]
    return [over(load(file), backdrop) for file in files]


def main() -> None:
    for image, (name, _, scene, _) in IMAGES.items():
        backdrop = load(ROOT / f"assets/art/backgrounds/{scene}.webp") if scene else Image.new("RGB", (1672, 941))
        pixels = versions(image, backdrop)
        phone = PHONE["character" if scene else "background"]
        rows = []
        for spot, center in SPOTS[image].items():
            rows += [(f"{spot}\n手機尺寸\n（{phone:.2f} 倍）", [crop(item, center, phone, True) for item in pixels]),
                     (f"{spot}\n200%", [crop(item, center, 2, False) for item in pixels]),
                     (f"{spot}\n400%", [crop(item, center, 4, False) for item in pixels]),
                     *([(f"{spot}\n400%\n對比拉開", [crop(stretch(pixels[0], item, center), center, 4, False) for item in pixels])] if spot in DARK else []),
                     (f"{spot}\n差異熱圖\n（{HEAT_GAIN} 倍）", [crop(heat(pixels[0], item), center, 2, False) for item in pixels])]
        sheet(rows, [f"{name}　{title}" for title in COLUMNS], OUT / f"compare-{image}.jpg")
    for image, center in (("mu", (930, 290)), ("yuan", (680, 215))):
        rows = []
        for label, backdrop in {"白色": Image.new("RGB", (8, 8), "white"), "黑色": Image.new("RGB", (8, 8), "black"),
                                "遊戲背景": load(ROOT / f"assets/art/backgrounds/{IMAGES[image][2]}.webp")}.items():
            rows.append((f"透明邊緣\n{label}\n400%", [crop(item, center, 4, False) for item in versions(image, backdrop)]))
        sheet(rows, [f"{IMAGES[image][0]}　{title}" for title in COLUMNS], OUT / f"alpha-{image}.jpg")


if __name__ == "__main__":
    main()
