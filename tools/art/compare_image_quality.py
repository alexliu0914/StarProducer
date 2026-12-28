#!/usr/bin/env python3
"""比較兩張圖片的畫質：PSNR、SSIM、暗部誤差與 Alpha 差異。需要 Pillow 與 numpy。

透明圖片分別合成到白色、黑色與指定的遊戲背景再比較，並回報最差的一組。
用法：python3 tools/art/compare_image_quality.py 原圖 比較圖 [--background 背景] [--json 輸出]
"""
from __future__ import annotations

import argparse
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image, UnidentifiedImageError

# 低於這個亮度算暗部。夜景與劇場的漸層都落在這裡。
DARK_LUMA = 48.0


class IncomparableImages(ValueError):
    """尺寸不同，或檔案無法解碼。"""


def load(path: pathlib.Path) -> Image.Image:
    try:
        with Image.open(path) as image:
            image.load()
            return image.convert("RGBA" if image.has_transparency_data else "RGB")
    except (UnidentifiedImageError, OSError, SyntaxError, ValueError) as error:
        raise IncomparableImages(f"{path} 無法解碼：{error}") from error


def luma(pixels: np.ndarray) -> np.ndarray:
    return pixels[..., :3].astype(np.float64) @ np.array([0.299, 0.587, 0.114])


def psnr(first: np.ndarray, second: np.ndarray) -> float:
    """完全相同時為無限大。"""
    error = np.mean((first.astype(np.float64) - second.astype(np.float64)) ** 2)
    return math.inf if error == 0 else float(10 * math.log10(255**2 / error))


def ssim_map(first: np.ndarray, second: np.ndarray) -> np.ndarray:
    """Wang 等人 2004 的定義：11×11、標準差 1.5 的高斯視窗，亮度通道。只取視窗完整落在圖內的部分。"""
    if min(first.shape) < 11:
        raise IncomparableImages("SSIM 至少需要 11×11 像素")
    offsets = np.arange(11) - 5
    kernel = np.exp(-(offsets**2) / (2 * 1.5**2))
    kernel /= kernel.sum()

    def blur(plane: np.ndarray) -> np.ndarray:
        for axis in (0, 1):
            length = plane.shape[axis] - 10
            plane = sum(weight * plane.take(range(step, step + length), axis) for step, weight in enumerate(kernel))
        return plane

    mean_a, mean_b = blur(first), blur(second)
    var_a, var_b = blur(first * first) - mean_a**2, blur(second * second) - mean_b**2
    covariance = blur(first * second) - mean_a * mean_b
    c1, c2 = (0.01 * 255) ** 2, (0.03 * 255) ** 2
    return ((2 * mean_a * mean_b + c1) * (2 * covariance + c2)) / ((mean_a**2 + mean_b**2 + c1) * (var_a + var_b + c2))


def over(image: Image.Image, backdrop: Image.Image) -> np.ndarray:
    """以 Alpha 合成，等於玩家看到的樣子。"""
    base = backdrop.convert("RGBA")
    if base.size != image.size:
        base = base.resize(image.size, Image.LANCZOS)
    base.alpha_composite(image.convert("RGBA"))
    return np.asarray(base.convert("RGB"))


def compare_pixels(first: np.ndarray, second: np.ndarray, visible: np.ndarray | None = None) -> dict:
    """visible 為 False 的像素不計入。透明人物的大片空白會讓平均值虛高。"""
    if visible is None:
        visible = np.ones(first.shape[:2], bool)
    bright, other = luma(first), luma(second)
    quality = ssim_map(bright, other)[visible[5:-5, 5:-5]]
    dark = (bright < DARK_LUMA) & visible
    first, second = first[visible], second[visible]
    difference = np.abs(first.astype(np.int16) - second.astype(np.int16))
    return {
        "psnr": psnr(first, second),
        "ssim": float(quality.mean()) if quality.size else None,
        # 平均值會掩蓋局部的破壞，因此另列最差的 1%。
        "ssim_worst_1pct": float(np.percentile(quality, 1)) if quality.size else None,
        "dark_psnr": psnr(first[dark[visible]], second[dark[visible]]) if dark.any() else None,
        "max_difference": int(difference.max()),
        "changed_share": float((difference.max(axis=-1) > 0).mean()),
    }


def _bounds(visible: np.ndarray) -> tuple[slice, slice]:
    """有內容的範圍，外圍留 5 像素供 SSIM 的視窗使用。內容太靠邊而放不下視窗時，改用整個邊長。"""
    spans = []
    for axis, limit in ((1, visible.shape[0]), (0, visible.shape[1])):
        used = np.flatnonzero(visible.any(axis=axis))
        start, end = max(0, used[0] - 5), min(limit, used[-1] + 6)
        spans.append(slice(start, end) if end - start >= 11 else slice(0, limit))
    return tuple(spans)


def compare_alpha(first: Image.Image, second: Image.Image) -> dict:
    a = np.asarray(first.convert("RGBA"))[..., 3].astype(np.int16)
    b = np.asarray(second.convert("RGBA"))[..., 3].astype(np.int16)
    difference = np.abs(a - b)
    return {"max_difference": int(difference.max()), "changed_pixels": int((difference > 0).sum()),
            "edge_pixels": int(((a > 0) & (a < 255)).sum())}


def compare(first: Image.Image, second: Image.Image, backgrounds: dict[str, Image.Image] | None = None) -> dict:
    """透明圖片的 worst 取各種底色中 PSNR 最低的一組。"""
    if first.size != second.size:
        raise IncomparableImages(f"尺寸不同：{first.size} 與 {second.size}")
    transparent = "A" in first.getbands() or "A" in second.getbands()
    if not transparent:
        surfaces = {"opaque": compare_pixels(np.asarray(first.convert("RGB")), np.asarray(second.convert("RGB")))}
    else:
        backdrops = {"white": Image.new("RGB", first.size, "white"), "black": Image.new("RGB", first.size, "black"),
                     **(backgrounds or {})}
        opacity = [np.asarray(image.convert("RGBA"))[..., 3] > 0 for image in (first, second)]
        visible = opacity[0] | opacity[1]
        if not visible.any():
            visible[:] = True
        surfaces = {name: compare_pixels(*(over(image, back)[area] for image in (first, second)), visible[area])
                    for area in [_bounds(visible)] for name, back in backdrops.items()}
    worst = min(surfaces, key=lambda name: surfaces[name]["psnr"])
    return {"size": list(first.size), "surfaces": surfaces, "worst": worst,
            "alpha": compare_alpha(first, second) if transparent else None}


def finite(value):
    """JSON 沒有無限大。完全相同的 PSNR 寫成字串 inf。"""
    if isinstance(value, dict):
        return {key: finite(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [finite(item) for item in value]
    if isinstance(value, float):
        return "inf" if math.isinf(value) else round(value, 6)
    return value


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="比較兩張圖片的畫質")
    parser.add_argument("reference", type=pathlib.Path)
    parser.add_argument("candidate", type=pathlib.Path)
    parser.add_argument("--background", type=pathlib.Path, action="append", default=[], help="透明圖片另外合成的遊戲背景")
    parser.add_argument("--json", type=pathlib.Path)
    options = parser.parse_args(arguments)
    try:
        scenes = {path.stem: load(path) for path in options.background}
        result = finite(compare(load(options.reference), load(options.candidate), scenes))
    except IncomparableImages as error:
        print(f"無法比較：{error}", file=sys.stderr)
        return 2
    text = json.dumps(result, ensure_ascii=False, indent=1, sort_keys=True)
    if options.json:
        options.json.write_text(text + "\n", encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
