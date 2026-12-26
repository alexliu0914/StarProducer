#!/usr/bin/env python3
"""由 art_sources/p13b/ 的核准原圖產生 assets/art/ 的遊戲素材。需要 Pillow 與 numpy，遊戲與 CI 不需要。

原圖只讀取，不修改。背景的每個像素都與原圖相同，人物只清理 Alpha 並平移到規格的畫布，不縮放。
用法：python3 tools/art/build_official_art.py
"""
import hashlib
import pathlib

import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art_sources/p13b"
OUTPUT = ROOT / "assets/art"

# 人物畫布，2:3。以原生像素容納全身，並讓頭頂約在 7%、腳底在 96.35%。
CANVAS = (1136, 1704)
FOOT = (0.5, 0.9635)
# 原圖中鞋底的中點與最低點。
FOOT_IN_SOURCE = {"mu": (453, 1529), "yuan": (447, 1525)}
# 原圖主體的 Alpha 約為 253，空白處散布 1 到 9 的雜訊。
ALPHA_FLOOR = 10
ALPHA_CEILING = 245
# 離主體超過這個距離的殘留一律清除，髮絲不受影響。
REACH = 41


def verify_sources() -> None:
    for line in (SOURCE / "SHA256SUMS").read_text().splitlines():
        digest, name = line.split()
        if hashlib.sha256((SOURCE / name).read_bytes()).hexdigest() != digest:
            raise SystemExit(f"{name} 與核准的原圖不符")


def save(image: Image.Image, path: pathlib.Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "WEBP", lossless=True, quality=100, method=6)
    print(f"{path.relative_to(ROOT)} {image.width}×{image.height} {path.stat().st_size / 1024:.0f} KB")


def clean_alpha(image: Image.Image) -> Image.Image:
    alpha = image.getchannel("A")
    near_body = alpha.point(lambda value: 255 if value >= 128 else 0).filter(ImageFilter.MaxFilter(REACH))
    levels = np.asarray(alpha, dtype=np.float64)
    levels = (levels - ALPHA_FLOOR) * 255.0 / (ALPHA_CEILING - ALPHA_FLOOR)
    levels[np.asarray(near_body) == 0] = 0
    result = image.copy()
    result.putalpha(Image.fromarray(levels.clip(0, 255).round().astype(np.uint8)))
    return result


def main() -> None:
    verify_sources()
    for source in sorted((SOURCE / "backgrounds").glob("*.png")):
        save(Image.open(source).convert("RGB"), OUTPUT / "backgrounds" / f"{source.stem}.webp")
    for character, foot in FOOT_IN_SOURCE.items():
        offset = tuple(round(size * ratio) - at for size, ratio, at in zip(CANVAS, FOOT, foot))
        print(f"{character} 平移 {offset}")
        # reference 為全身圖。日後的 face_smile 等表情使用相同畫布與平移，才會對齊。
        for source in sorted((SOURCE / "characters" / character).glob("*.png")):
            canvas = Image.new("RGBA", CANVAS)
            canvas.paste(clean_alpha(Image.open(source)), offset)
            name = "body" if source.stem == "reference" else source.stem
            save(canvas, OUTPUT / "characters" / character / f"default/{name}.webp")


if __name__ == "__main__":
    main()
