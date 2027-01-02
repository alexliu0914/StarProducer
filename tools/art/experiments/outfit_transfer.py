#!/usr/bin/env python3
"""方案 C：頭部不完全相同時，把核准的眉、眼、嘴轉移過去。ART-OPT-009，只供研究。

先對核准的 default 與 determined 套用同一個已知的變化，代表「重畫過的頭」與它的正確答案，再只用重畫過的頭與核准素材重建，與正確答案比較。
最後套用在造型稿上真正重畫過的 growth3 頭部，這一項沒有正確答案，只能用看的。
用法：python3 tools/art/experiments/outfit_transfer.py 美術分支解出的目錄（先執行 outfit_study.py），約一分鐘
"""
from __future__ import annotations

import concurrent.futures
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import outfit_measure as measure  # noqa: E402
import outfit_study as study  # noqa: E402
import overlays  # noqa: E402

WORK = measure.WORK
# 頭部附近，原圖座標：左、上、右、下。
NEAR = (350, 0, 670, 320)
FINE = 3


def crop(pixels: np.ndarray, shift: tuple[int, int] = (0, 0)) -> np.ndarray:
    return pixels[NEAR[1] + shift[1]:NEAR[3] + shift[1], NEAR[0] + shift[0]:NEAR[2] + shift[0]]


def warp(pixels: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """由 (x, y) 取樣。先以 Lanczos 放大三倍，避免雙線性內插變糊。"""
    height, width = pixels.shape[:2]
    result = []
    for index in range(pixels.shape[2]):
        large = np.asarray(Image.fromarray(pixels[..., index].astype(np.float32)).resize((width * FINE, height * FINE), Image.LANCZOS)).astype(np.float64)
        result.append(measure.sample(large, (x + 0.5) * FINE - 0.5, (y + 0.5) * FINE - 0.5))
    return np.stack(result, axis=-1)


def similarity(shape: tuple[int, int], centre: np.ndarray, values: tuple) -> tuple[np.ndarray, np.ndarray]:
    """輸出像素各自對應到哪一個來源位置。values 為倍率、角度與位移。"""
    scale, angle, dx, dy = values
    y, x = np.mgrid[:shape[0], :shape[1]].astype(np.float64)
    turn = np.radians(-angle)
    px, py = (x - centre[0] - dx) / scale, (y - centre[1] - dy) / scale
    return centre[0] + np.cos(turn) * px - np.sin(turn) * py, centre[1] + np.sin(turn) * px + np.cos(turn) * py


def redrawn(shape: tuple[int, int], amount: float) -> tuple[np.ndarray, np.ndarray]:
    """平滑的隨機位移，代表五官各自重畫時的差異。amount 為平均位移的像素。"""
    random = np.random.default_rng(3)
    fields = []
    for _ in range(2):
        rough = Image.fromarray(random.normal(0, 1, (shape[0] // 32 + 2, shape[1] // 32 + 2)).astype(np.float32))
        fields.append(np.asarray(rough.resize((shape[1], shape[0]), Image.BICUBIC)).astype(np.float64))
    return tuple(field * amount / np.hypot(*fields).mean() for field in fields)


def changed_area(neutral: np.ndarray, approved: np.ndarray, face: np.ndarray) -> np.ndarray:
    """表情改變的像素，補上小洞並往外 3 像素。圖片是 uint8，要先轉型，否則相減會溢位。"""
    changed = (np.abs(approved.astype(int) - neutral.astype(int)).max(axis=-1) > 2) & face
    return np.asarray(Image.fromarray(changed).convert("L").filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(7))) > 0


def transfer(neutral: np.ndarray, approved: np.ndarray, base: np.ndarray, face: np.ndarray, local: bool) -> tuple[np.ndarray, dict]:
    """只用核准素材與新的基礎立繪，重建新造型的表情。local 為真時，每個五官另外各自對位。"""
    points, centre = measure.grid(face), measure.grid(face).mean(axis=0)
    grey, goal = measure.luma(base), measure.luma(neutral)
    values, correlation = measure.fit(goal, grey, points, (1.0, 0.0, *centre))
    whole = (values[0], values[1], values[2] - centre[0], values[3] - centre[1])
    changed = changed_area(neutral, approved, face)
    result = base.astype(np.float64).copy()
    for top, bottom, left, right in ((0, 156, 0, 142), (0, 156, 142, 320), (156, 320, 0, 320)):
        part = np.zeros(face.shape, bool)
        part[top:bottom, left:right] = True
        part &= changed
        if not part.any():
            continue
        place = whole
        if local:
            around = measure.grid(part)
            x, y = measure.move(around.mean(axis=0)[None], values, centre)
            found, score = measure.fit(goal, grey, around, (values[0], values[1], x[0], y[0]), (False, False, True, True))
            if score > 0.8:
                place = (whole[0], whole[1], whole[2] + found[2] - x[0], whole[3] + found[3] - y[0])
        x, y = similarity(face.shape, centre, place)
        pasted = warp(approved.astype(np.float64), x, y)
        soft = np.asarray(Image.fromarray((part * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float64)[..., None]
        weight = warp(soft, x, y).clip(0, 255) / 255
        ring = (weight[..., 0] > 0.02) & (weight[..., 0] < 0.5)
        # 以周圍的皮膚對齊顏色，每個色版一個位移。
        pasted += np.median((base - pasted)[ring], axis=0)
        result = result * (1 - weight) + pasted * weight
    return result.round().clip(0, 255), {"scale": round(float(whole[0]), 4), "angle": round(float(whole[1]), 3), "dx": round(float(whole[2]), 3), "dy": round(float(whole[3]), 3), "correlation": round(correlation, 4)}


def detail(pixels: np.ndarray, where: np.ndarray) -> float:
    grey = measure.luma(pixels)
    return float((grey - measure.blurred(grey, 1.0))[where].std())


CASES = {
    "完全相同": {}, "平移 0.25 像素": {"move": (1, 0, 0.25, 0)}, "平移 0.5 像素": {"move": (1, 0, 0.5, 0.5)}, "平移 1 像素": {"move": (1, 0, 1, 0)}, "旋轉 1.57°（造型稿的差異）": {"move": (1, -1.57, 0, 0)},
    "放大 1%": {"move": (1.01, 0, 0, 0)}, "五官各自重畫，平均 0.5 像素": {"local": 0.5}, "五官各自重畫，平均 1 像素": {"local": 1.0}, "額頭亮 10 階，往下漸弱": {"light": 10},
    "旋轉、重畫 0.5 像素與光影一起": {"move": (1.005, -1.57, 0.4, -0.3), "local": 0.5, "light": 10}}


def one_case(task: tuple[str, pathlib.Path]) -> tuple[str, dict]:
    label, archive = task
    case = CASES[label]
    old, canvas = study.pictures("yuan", archive)
    neutral, approved, face = (crop(pixels, old.body.offset) for pixels in (old.canvas[..., :3], canvas[..., :3], old.face))
    centre = measure.grid(face).mean(axis=0)
    x, y = similarity(face.shape, centre, case.get("move", (1, 0, 0, 0)))
    if "local" in case:
        dx, dy = redrawn(face.shape, case["local"])
        x, y = x + dx, y + dy
    light = ((centre[1] - np.arange(face.shape[0])) / 60).clip(0, 1)[:, None, None] * case.get("light", 0)
    base, truth = ((warp(pixels.astype(np.float64), x, y) + light if case else pixels).round().clip(0, 255) if case else pixels.astype(np.float64) for pixels in (neutral, approved))
    moved_face = warp(face[..., None].astype(np.float64), x, y)[..., 0] > 0.5
    rows = {}
    where = (np.abs(truth - base).max(axis=-1) > overlays.CHANGED) & moved_face
    for name, local in (("整張臉對位", False), ("五官各自對位", True)):
        made, found = transfer(neutral, approved, base, face, local)
        error = np.abs(made - truth).max(axis=-1)
        rows[name] = {"estimate": found, "max": int(error[moved_face].max()), "p99": round(float(np.percentile(error[where], 99)), 1), "mean": round(float(error[where].mean()), 2), "wrong": int((error[moved_face] > overlays.CHANGED).sum()),
                      "detail": round(detail(made, where) / detail(truth, where), 3)}
        Image.fromarray(np.concatenate([base, truth, made], axis=1).astype(np.uint8)).save(WORK / f"transfer-{list(CASES).index(label)}-{int(local)}.png")
    return label, rows


def on_the_sheet(archive: pathlib.Path) -> dict:
    """造型稿上重畫過的 growth3 頭部。解析度只有正式立繪的一半，只能看出方向。"""
    old, canvas = study.pictures("yuan", archive)
    neutral, approved, face = (crop(pixels, old.body.offset) for pixels in (old.canvas[..., :3], canvas[..., :3], old.face))
    sheet = np.asarray(Image.open(WORK / "growth3-sheet.png").convert("RGBA"))
    # 造型稿的頭已經平移到 SHIFT 的位置，這裡移回 default 的座標。
    top = sheet[NEAR[1]:NEAR[3], NEAR[0] + study.SHIFT[0]:NEAR[2] + study.SHIFT[0]]
    backdrop = np.array(measure.BACKDROP, dtype=np.float64)
    weight = top[..., 3:] / 255.0
    base = top[..., :3] * weight + backdrop * (1 - weight)
    made, found = transfer(neutral, approved, base, face, True)
    Image.fromarray(np.concatenate([base, made], axis=1).round().astype(np.uint8)).save(WORK / "transfer-sheet.png")
    return found


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        sheet = pool.submit(on_the_sheet, archive)
        report = {"cases": dict(pool.map(one_case, [(label, archive) for label in CASES])), "sheet": sheet.result()}
    (WORK / "transfer.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for label, rows in report["cases"].items():
        for name, row in rows.items():
            print(f"{label}｜{name}｜最大 {row['max']} 階，五官 99% {row['p99']}，平均 {row['mean']}，超過 12 階 {row['wrong']} 像素，細節 {row['detail']:.0%}｜估計 {row['estimate']}")
    print("造型稿", report["sheet"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
