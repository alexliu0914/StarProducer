#!/usr/bin/env python3
"""比較兩個專案目錄實際匯入的貼圖：容量、畫質、透明度，並產生前後對照圖。需要 Pillow 與 numpy。

兩個目錄都要先由 Godot 匯入過。像素取自匯入檔，也就是玩家看到的內容，再與無損的原始檔比較。
用法：python3 tools/art/experiments/release_compare.py 基準專案 目前專案 輸出目錄 [--shots 之前截圖 之後截圖]
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import pathlib
import re
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from asset_formats import ctex_payloads  # noqa: E402
from compare_image_quality import compare, compare_alpha, compare_pixels, finite, load, over  # noqa: E402
from compression import IMAGES  # noqa: E402
from compression_sheets import HEAT_GAIN, PHONE, SPOTS, crop, heat, sheet  # noqa: E402

EDGES = {"mu": (930, 290), "yuan": (680, 215)}
# 截圖中人物臉部的位置，以畫面比例表示。
SHOT_SPOTS = {"07-dialogue-mu": ("對話　江沐禾", 0.72, 0.33), "07b-dialogue-yuan": ("對話　許知遠", 0.72, 0.33)}


def imported(project: pathlib.Path, source: pathlib.Path) -> tuple[Image.Image, int]:
    sidecar = (project / f"{source}.import").read_text(encoding="utf-8")
    path = project / re.search(r'^path="res://([^"]+)"', sidecar, re.M)[1]
    data = path.read_bytes()
    with Image.open(io.BytesIO(ctex_payloads(data)[0])) as image:
        return image.convert("RGBA" if image.has_transparency_data else "RGB"), len(data)


def measure(base: pathlib.Path, head: pathlib.Path) -> dict:
    faces = {asset["id"].split("_")[1]: (asset["face"], asset["size"]) for asset in
             json.loads((head / "data/art_manifest.json").read_text(encoding="utf-8"))["assets"] if asset["category"] == "character_body"}
    result = {}
    for path in sorted((head / "assets/art").rglob("*.webp")):
        source = path.relative_to(head)
        original = load(path)
        scene = {"riverside": load(head / "assets/art/backgrounds/riverside.webp"), "theatre": load(head / "assets/art/backgrounds/theatre.webp")}
        entry = {"source_unchanged": hashlib.sha256(path.read_bytes()).digest() == hashlib.sha256((base / source).read_bytes()).digest()}
        for name, project in (("before", base), ("after", head)):
            image, size = imported(project, source)
            quality = compare(original, image.convert(original.mode), scene if original.mode == "RGBA" else None)
            worst = quality["surfaces"][quality["worst"]]
            entry[name] = {"bytes": size, "psnr": worst["psnr"], "ssim": worst["ssim"], "dark_psnr": worst["dark_psnr"], "alpha": quality["alpha"]}
            if original.mode == "RGBA":
                (x, y, w, h), (width, height) = faces[source.parts[3]]
                area = np.s_[int(y * height):int((y + h) * height), int(x * width):int((x + w) * width)]
                first, second = (over(item, scene["riverside"])[area] for item in (original, image))
                face = compare_pixels(first, second)
                entry[name]["face"] = {"psnr": face["psnr"], "ssim": face["ssim"], "max_difference": face["max_difference"]}
        if original.mode == "RGBA":
            entry["alpha_before_after"] = compare_alpha(imported(base, source)[0], imported(head, source)[0])
        result[source.as_posix()] = entry
    return finite(result)


def sheets(base: pathlib.Path, head: pathlib.Path, output: pathlib.Path, shots: list[pathlib.Path] | None) -> None:
    for key in EDGES:
        name, file, scene, _ = IMAGES[key]
        source = pathlib.Path("assets/art") / file
        images = [load(head / source), imported(base, source)[0], imported(head, source)[0]]
        titles = [f"{name}　{title}" for title in ("原始檔", "套用前", "套用後")]
        back = load(head / f"assets/art/backgrounds/{scene}.webp")
        pixels = [over(image, back) for image in images]
        rows = []
        for spot, center in SPOTS[key].items():
            rows += [(f"{spot}\n手機尺寸", [crop(item, center, PHONE["character"], True) for item in pixels]),
                     (f"{spot}\n200%", [crop(item, center, 2, False) for item in pixels]),
                     (f"{spot}\n400%", [crop(item, center, 4, False) for item in pixels]),
                     (f"{spot}\n差異熱圖\n（{HEAT_GAIN} 倍）", [crop(heat(pixels[0], item), center, 2, False) for item in pixels])]
        for label, backdrop in {"白色": Image.new("RGB", (8, 8), "white"), "黑色": Image.new("RGB", (8, 8), "black")}.items():
            rows.append((f"透明邊緣\n{label} 400%", [crop(over(image, backdrop), EDGES[key], 4, False) for image in images]))
        sheet(rows, titles, output / f"release-{key}.jpg")
    if not shots:
        return
    rows = []
    for shot, (label, x, y) in SHOT_SPOTS.items():
        pair = [np.asarray(load(folder / f"{shot}.png").convert("RGB")) for folder in shots]
        center = (round(pair[0].shape[1] * x), round(pair[0].shape[0] * y))
        rows += [(f"{label}\n縮小一半", [crop(item, center, 0.5, True) for item in pair] + [crop(heat(*pair), center, 0.5, True)]),
                 (f"{label}\n原始像素", [crop(item, center, 1, False) for item in pair] + [crop(heat(*pair), center, 1, False)])]
    sheet(rows, ["套用前", "套用後", f"差異（{HEAT_GAIN} 倍）"], output / "release-game.jpg")


def main() -> None:
    parser = argparse.ArgumentParser(description="比較兩個專案匯入後的美術")
    parser.add_argument("base", type=pathlib.Path)
    parser.add_argument("head", type=pathlib.Path)
    parser.add_argument("output", type=pathlib.Path)
    parser.add_argument("--shots", type=pathlib.Path, nargs=2)
    options = parser.parse_args()
    options.output = options.output.resolve()
    options.output.mkdir(parents=True, exist_ok=True)
    result = measure(options.base, options.head)
    (options.output / "release-results.json").write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for source, entry in result.items():
        before, after = entry["before"], entry["after"]
        print(f"{source} {before['bytes']:,} → {after['bytes']:,}，PSNR {before['psnr']} → {after['psnr']}，SSIM {before['ssim']} → {after['ssim']}，"
              f"臉部 {after.get('face')}，透明度變動 {entry.get('alpha_before_after')}")
    sheets(options.base, options.head, options.output, options.shots)


if __name__ == "__main__":
    main()
